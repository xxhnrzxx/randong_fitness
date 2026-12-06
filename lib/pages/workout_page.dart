import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../models.dart';
import '../sound.dart';
import '../store.dart';
import '../widgets/common.dart';
import 'plan_detail_page.dart';

enum _Kind { prepare, work, rest }

class _Phase {
  const _Phase(this.kind, this.step, this.seconds);

  final _Kind kind;

  /// work：当前动作；prepare / rest：即将开始的动作
  final int step;

  /// null 表示计次动作（无倒计时）
  final int? seconds;
}

/// 跟练页面
class WorkoutPage extends StatefulWidget {
  const WorkoutPage({super.key, required this.plan});

  final WorkoutPlan plan;

  @override
  State<WorkoutPage> createState() => _WorkoutPageState();
}

class _WorkoutPageState extends State<WorkoutPage> with SingleTickerProviderStateMixin {
  static const _prepareSeconds = 5;

  late final List<_Phase> _phases;
  late final AnimationController _pulse;
  Timer? _timer;

  int _index = 0;
  int _remaining = 0;
  int _phaseElapsed = 0;
  int _elapsed = 0;
  bool _paused = false;
  bool _finished = false;
  final Set<int> _completed = {};
  WorkoutRecord? _result;

  WorkoutPlan get plan => widget.plan;
  _Phase get _phase => _phases[_index];
  PlanStep get _step => plan.steps[_phase.step];
  Exercise get _exercise => kExerciseById[_step.exerciseId]!;
  Color get _accent => plan.colors.first;

  @override
  void initState() {
    super.initState();
    _phases = [
      const _Phase(_Kind.prepare, 0, _prepareSeconds),
      for (var i = 0; i < plan.steps.length; i++) ...[
        _Phase(_Kind.work, i, plan.steps[i].seconds),
        if (i < plan.steps.length - 1) _Phase(_Kind.rest, i + 1, plan.restSeconds),
      ],
    ];
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _enter(0);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    CoachAudio.stop();
    super.dispose();
  }

  void _enter(int i) {
    _index = i;
    _remaining = _phases[i].seconds ?? 0;
    _phaseElapsed = 0;
    if (_phases[i].kind == _Kind.work && !_paused) {
      _pulse.repeat(reverse: true);
    } else {
      _pulse.stop();
    }
    _announce(_phases[i]);
  }

  /// 进入新阶段时的提示音 + 语音
  void _announce(_Phase p) {
    final step = plan.steps[p.step];
    final name = kExerciseById[step.exerciseId]!.name;
    final amount = step.isTimed ? speakSeconds(step.seconds!) : '${step.reps} 次，做完点完成';
    switch (p.kind) {
      case _Kind.prepare:
        CoachAudio.say('准备开始。第一个动作，$name');
      case _Kind.work:
        CoachAudio.cue(Sfx.go, '开始，$name，$amount');
      case _Kind.rest:
        CoachAudio.cue(Sfx.done, '休息 ${speakSeconds(p.seconds ?? 0)}。下一个，$name');
    }
  }

  void _tick() {
    if (_paused || _finished) return;
    setState(() {
      _elapsed++;
      _phaseElapsed++;
      if (_phase.seconds == null) return; // 计次动作：等待用户点击完成
      _remaining--;
      if (_remaining > 0 && _remaining <= 3) {
        CoachAudio.play(Sfx.tick);
        HapticFeedback.selectionClick();
      } else if (_remaining == 10 && _phase.kind == _Kind.work && _phase.seconds! >= 30) {
        CoachAudio.say('还有 10 秒，坚持住');
      }
      if (_remaining <= 0) _next();
    });
  }

  /// [skipped]：用户手动跳过。计时动作做满一半才算完成，计次动作跳过不算完成。
  void _next({bool skipped = false}) {
    if (_finished) return; // 防止连点导致重复结算
    if (_phase.kind == _Kind.work) {
      final s = _phase.seconds;
      if (!skipped || (s != null && _phaseElapsed * 2 >= s)) _completed.add(_phase.step);
    }
    HapticFeedback.mediumImpact();
    if (_index >= _phases.length - 1) {
      _finish();
    } else {
      _enter(_index + 1);
    }
  }

  void _prev() {
    for (var j = _index - 1; j >= 0; j--) {
      if (_phases[j].kind == _Kind.work) {
        _completed.remove(_phases[j].step);
        _enter(j);
        return;
      }
    }
    _enter(_index); // 已是第一个动作：重新开始
  }

  void _togglePause() {
    setState(() {
      _paused = !_paused;
      if (_paused) {
        _pulse.stop();
        CoachAudio.stop();
      } else if (_phase.kind == _Kind.work) {
        _pulse.repeat(reverse: true);
      }
    });
  }

  /// [force]：用户在退出弹窗中选择“保存并结束”
  void _finish({bool force = false}) {
    if (_finished) return;
    _finished = true;
    _timer?.cancel();
    _pulse.stop();
    if (!force && _completed.isEmpty) {
      // 全部跳过：不记录
      CoachAudio.stop();
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('未完成任何动作，本次不做记录')));
      Navigator.of(context).pop();
      return;
    }
    final store = StoreScope.read(context);
    final record = WorkoutRecord(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      date: DateTime.now(),
      title: plan.name,
      kind: plan.id,
      durationSeconds: _elapsed,
      kcal: calcKcal(met: plan.met, weightKg: store.weightForCalc, seconds: _elapsed),
      exercises: _completed.length,
    );
    store.addRecord(record);
    CoachAudio.cue(Sfx.finish, '训练完成，太棒了！');
    setState(() => _result = record);
  }

  Future<void> _confirmQuit() async {
    final wasPaused = _paused;
    if (!wasPaused) _togglePause();
    final canSave = _elapsed >= 60;
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('结束训练？'),
        content: Text(
          canSave
              ? '已训练 ${formatDuration(_elapsed)}，完成 ${_completed.length}/${plan.steps.length} 个动作。'
              : '训练不足 1 分钟，退出后不会保存记录。',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'quit'), child: const Text('放弃')),
          if (canSave) TextButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('保存并结束')),
          FilledButton(onPressed: () => Navigator.pop(context, 'continue'), child: const Text('继续训练')),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'quit':
        Navigator.of(context).pop();
      case 'save':
        setState(() => _finish(force: true));
      default:
        if (!wasPaused) _togglePause();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _finished,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: _result != null ? _buildDone(context, _result!) : _buildPlayer(context),
    );
  }

  // ———————————————— 训练中 ————————————————

  Widget _buildPlayer(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final isWork = _phase.kind == _Kind.work;
    final timed = _phase.seconds != null;

    // 准备 / 休息：彩色背景，白色文字
    final fg = isWork ? cs.onSurface : Colors.white;
    final sub = isWork ? cs.onSurfaceVariant : Colors.white.withValues(alpha: 0.85);
    final ringColor = isWork ? _accent : Colors.white;
    final trackColor = isWork ? cs.surfaceContainerHighest : Colors.white.withValues(alpha: 0.25);

    final label = switch (_phase.kind) {
      _Kind.prepare => '准备开始',
      _Kind.work => '第 ${_phase.step + 1} / ${plan.steps.length} 个动作',
      _Kind.rest => '休息一下 · 下一个',
    };

    return AnnotatedRegion(
      value: isWork && Theme.of(context).brightness == Brightness.light
          ? SystemUiOverlayStyle.dark
          : SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: isWork ? cs.surface : null,
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 350),
          decoration: BoxDecoration(gradient: isWork ? null : plan.gradient),
          child: SafeArea(
            child: Column(
              children: [
                // 顶部：关闭 + 进度
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        icon: Icon(Icons.close, color: fg),
                        tooltip: '结束训练',
                        onPressed: _confirmQuit,
                      ),
                      Expanded(child: _progressBar(isWork ? _accent : Colors.white, trackColor)),
                      const SizedBox(width: 12),
                      Text(
                        formatDuration(_elapsed),
                        style: tt.titleSmall?.copyWith(color: fg, fontFeatures: const [FontFeature.tabularFigures()]),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                Text(label, style: tt.titleSmall?.copyWith(color: sub, letterSpacing: 1)),
                const SizedBox(height: 6),
                GestureDetector(
                  onTap: Feedback.wrapForTap(() => showExerciseSheet(context, _exercise, _accent), context),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _exercise.name,
                        style: tt.headlineMedium?.copyWith(color: fg, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(width: 6),
                      Icon(Icons.info_outline, size: 20, color: sub),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _phase.kind == _Kind.work ? _exercise.target : '${_exercise.target} · ${_step.amountLabel}',
                  style: tt.bodyMedium?.copyWith(color: sub),
                ),
                const SizedBox(height: 28),
                // 圆环
                ProgressRing(
                  key: ValueKey(_index),
                  size: 250,
                  stroke: 14,
                  color: ringColor,
                  trackColor: trackColor,
                  progress: timed ? 1 - _remaining / _phase.seconds! : 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      ScaleTransition(
                        scale: Tween(
                          begin: 0.9,
                          end: 1.1,
                        ).animate(CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
                        child: Icon(_exercise.icon, size: 44, color: isWork ? _accent : Colors.white),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        timed ? '$_remaining' : '× ${_step.reps}',
                        style: TextStyle(
                          fontSize: 72,
                          height: 1.05,
                          fontWeight: FontWeight.w800,
                          color: fg,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      Text(
                        timed ? '秒' : '已用时 ${formatDuration(_phaseElapsed)}',
                        style: tt.bodyMedium?.copyWith(color: sub),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                if (isWork)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 36),
                    child: Text(
                      _exercise.tips.take(2).join('；'),
                      textAlign: TextAlign.center,
                      style: tt.bodyMedium?.copyWith(color: sub, height: 1.5),
                    ),
                  )
                else
                  Wrap(
                    spacing: 12,
                    children: [
                      if (_phase.kind == _Kind.rest)
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.white,
                            side: const BorderSide(color: Colors.white70),
                          ),
                          onPressed: () => setState(() => _remaining += 10),
                          child: const Text('+10 秒'),
                        ),
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(64, 40),
                          backgroundColor: Colors.white,
                          foregroundColor: _accent,
                        ),
                        onPressed: () => setState(_next),
                        child: Text(_phase.kind == _Kind.rest ? '跳过休息' : '立即开始'),
                      ),
                    ],
                  ),
                const Spacer(),
                // 底部控制
                Padding(
                  padding: const EdgeInsets.fromLTRB(32, 0, 32, 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _roundButton(Icons.skip_previous_rounded, '上一个', fg, () => setState(_prev)),
                      _mainButton(isWork, timed),
                      _roundButton(Icons.skip_next_rounded, '下一个', fg, () => setState(() => _next(skipped: true))),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _progressBar(Color active, Color track) {
    final n = plan.steps.length;
    final current = _phase.kind == _Kind.work ? _phase.step : -1;
    return Row(
      children: List.generate(n, (i) {
        final done = _completed.contains(i);
        return Expanded(
          child: Container(
            height: 5,
            margin: const EdgeInsets.symmetric(horizontal: 1.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: done ? active : (i == current ? active.withValues(alpha: 0.5) : track),
            ),
          ),
        );
      }),
    );
  }

  Widget _roundButton(IconData icon, String tip, Color color, VoidCallback onTap) {
    return IconButton(
      tooltip: tip,
      iconSize: 34,
      style: IconButton.styleFrom(
        fixedSize: const Size(60, 60),
        backgroundColor: color.withValues(alpha: 0.1),
        foregroundColor: color,
      ),
      onPressed: onTap,
      icon: Icon(icon),
    );
  }

  Widget _mainButton(bool isWork, bool timed) {
    // 计次动作：显示“完成”按钮
    if (isWork && !timed) {
      return SizedBox(
        width: 140,
        height: 72,
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: _accent,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
          ),
          onPressed: () => setState(_next),
          icon: const Icon(Icons.check_rounded, size: 28),
          label: const Text('完成', style: TextStyle(fontSize: 18)),
        ),
      );
    }
    final bg = isWork ? _accent : Colors.white;
    final fg = isWork ? Colors.white : _accent;
    return SizedBox(
      width: 84,
      height: 84,
      child: IconButton(
        tooltip: _paused ? '继续' : '暂停',
        style: IconButton.styleFrom(backgroundColor: bg, foregroundColor: fg),
        iconSize: 44,
        onPressed: _togglePause,
        icon: Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
      ),
    );
  }

  // ———————————————— 完成 ————————————————

  Widget _buildDone(BuildContext context, WorkoutRecord r) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final store = StoreScope.of(context);
    final all = r.exercises == plan.steps.length;

    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              const Spacer(),
              TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    gradient: plan.gradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: _accent.withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 12)),
                    ],
                  ),
                  child: const Icon(Icons.emoji_events_rounded, color: Colors.white, size: 60),
                ),
              ),
              const SizedBox(height: 28),
              Text(all ? '训练完成！' : '训练已保存', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text(
                store.streak > 1 ? '${plan.name} · 已连续打卡 ${store.streak} 天' : plan.name,
                style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 20),
                decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
                child: Row(
                  children: [
                    _doneStat(context, formatDuration(r.durationSeconds), '用时'),
                    _doneStat(context, '${r.kcal}', '千卡'),
                    _doneStat(context, '${r.exercises}/${plan.steps.length}', '动作'),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              Text(
                all ? '坚持就是最好的进步，明天见！' : '每一次开始都算数，下次争取全部完成！',
                style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
              const Spacer(flex: 2),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _accent, foregroundColor: Colors.white),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('完成'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _doneStat(BuildContext context, String value, String label) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(value, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}
