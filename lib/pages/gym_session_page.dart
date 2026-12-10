import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../sound.dart';
import '../store.dart';
import '../widgets/motivation.dart';
import '../widgets/pose_view.dart';
import 'exercise_detail_page.dart';
import 'session_summary_page.dart';

/// 健身房训练进行中：逐组记录 + 组间休息计时
class GymSessionPage extends StatefulWidget {
  const GymSessionPage({super.key, required this.session, this.draft});

  final WorkoutSession session;

  /// 从今日页恢复卡进来时带入的存档；null = 新开一场
  final SessionDraft? draft;

  @override
  State<GymSessionPage> createState() => _GymSessionPageState();
}

class _GymSessionPageState extends State<GymSessionPage> {
  late final DateTime _start;
  late List<PlanSlot> _slots;
  late List<Suggestion> _sugs;
  late List<ExerciseLog> _logs;
  int _cur = 0;
  Timer? _ticker;
  DateTime? _restEnd;
  int _restTotal = 0;

  /// 上一次检查时休息剩余的秒数，用来只在跨过 10/3/2/1 秒时提示一次
  int? _lastLeft;
  bool _saved = false;
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    final store = StoreScope.read(context);
    // 存档的 slots/logs 必须成对且非空，对不上就当新开一场（不崩）
    final d = widget.draft;
    final draft = (d != null && d.slots.isNotEmpty && d.slots.length == d.logs.length) ? d : null;
    _start = draft?.start ?? DateTime.now();
    if (draft != null) {
      _slots = [...draft.slots];
      _sugs = _slots.map(store.suggestionFor).toList();
      // 深拷贝一遍，避免页面里的改动直接串到 store 里那份存档对象上
      _logs = [for (final l in draft.logs) ExerciseLog.fromJson(l.toJson())];
      _cur = draft.cur.clamp(0, _slots.length - 1);
      final restEnd = draft.restEnd;
      if (restEnd != null && restEnd.isAfter(DateTime.now())) {
        _restEnd = restEnd;
        _restTotal = draft.restTotal;
      }
      // 休息在离开期间已经结束的就不恢复了（restEnd 已过期，自然丢弃）
    } else {
      _slots = [...widget.session.slots];
      _sugs = _slots.map(store.suggestionFor).toList();
      _logs = [for (var i = 0; i < _slots.length; i++) _newLog(_slots[i], _sugs[i])];
    }
    _ticker = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    WakelockPlus.enable().catchError((_) {});
    if (draft != null) {
      CoachAudio.say('欢迎回来，继续训练。当前动作，${_describe(_cur)}');
    } else {
      CoachAudio.say('开始训练，${widget.session.name}。第一个动作，${_describe(0)}');
    }
  }

  /// 每次改动后把整场训练存档，App 被杀 / 被划掉也能从今日页恢复。
  /// 注意：dispose 里绝不能调——正常完成是先清存档再跳页，
  /// dispose 里再存会把已清的存档“复活”。
  void _persist() {
    StoreScope.read(context).saveSessionDraft(
      SessionDraft(
        start: _start,
        session: widget.session,
        slots: _slots,
        logs: _logs,
        cur: _cur,
        restEnd: _restEnd,
        restTotal: _restTotal,
      ),
    );
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _scroll.dispose();
    CoachAudio.stop();
    WakelockPlus.disable().catchError((_) {});
    super.dispose();
  }

  ExerciseLog _newLog(PlanSlot s, Suggestion g) => ExerciseLog(
    exerciseId: s.exerciseId,
    sets: List.generate(s.sets, (_) => SetLog(kg: g.kg, reps: g.reps)),
    repsLow: s.repsLow,
    repsHigh: s.repsHigh,
  );

  void _tick() {
    if (!mounted) return;
    final end = _restEnd;
    if (end != null) {
      final ms = end.difference(DateTime.now()).inMilliseconds;
      if (ms <= 0) {
        _endRest();
        HapticFeedback.vibrate();
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('休息结束，开始下一组！💪'), duration: Duration(seconds: 2)));
      } else {
        final left = (ms / 1000).ceil();
        final prev = _lastLeft ?? 1 << 30;
        if (prev > 10 && left <= 10 && left > 3 && _restTotal >= 30) CoachAudio.say('还有 10 秒');
        if (left <= 3 && left < prev) CoachAudio.play(Sfx.tick);
        _lastLeft = left;
      }
    }
    setState(() {});
  }

  /// 休息结束（时间到或点了跳过）：提示音 + 播报下一组
  void _endRest() {
    _restEnd = null;
    _lastLeft = null;
    CoachAudio.cue(Sfx.go, _nextSetSpeech());
    _persist(); // 把已结束的休息从存档里清掉
  }

  String _speakReps(PlanSlot s) => s.repsLow == s.repsHigh ? '${s.repsLow}' : '${s.repsLow} 到 ${s.repsHigh}';

  /// 动作介绍：名字、组数、次数、建议重量
  String _describe(int i) {
    final s = _slots[i], ex = s.exercise, g = _sugs[i];
    final amount = ex.timed ? '每组 ${_speakReps(s)} 秒' : '每组 ${_speakReps(s)} 次';
    final kg = ex.isBodyweight ? '' : '，建议 ${speakKg(g.kg)} 公斤';
    return '${ex.name}，${s.sets} 组，$amount$kg';
  }

  String _setSpeech(GymExercise ex, SetLog s) => ex.timed
      ? '坚持 ${speakSeconds(s.reps)}'
      : ex.isBodyweight
      ? '${s.reps} 次'
      : '${speakKg(s.kg)} 公斤，${s.reps} 次';

  /// 下一个没做完的动作（从当前往后找）
  int? _nextIncomplete() {
    for (var k = 1; k < _slots.length; k++) {
      final j = (_cur + k) % _slots.length;
      if (!_complete(j)) return j;
    }
    return null;
  }

  String _nextSetSpeech() {
    final sets = _logs[_cur].sets;
    final idx = sets.indexWhere((s) => !s.done);
    if (idx >= 0) return '开始第 ${idx + 1} 组，${_setSpeech(_slots[_cur].exercise, sets[idx])}';
    final n = _nextIncomplete();
    if (n == null) return '全部做完了，点结束保存训练';
    return '下一个动作，${_slots[n].exercise.name}';
  }

  bool _complete(int i) => _logs[i].sets.isNotEmpty && _logs[i].sets.every((s) => s.done);

  int get _doneSets => _logs.fold(0, (s, l) => s + l.doneSets.length);

  void _select(int i) {
    if (i == _cur) return;
    setState(() => _cur = i);
    _persist();
    if (_scroll.hasClients) _scroll.jumpTo(0);
    // 休息中切换动作时，休息结束会播报下一组，这里不抢话
    if (_restEnd == null) CoachAudio.say(_describe(i));
  }

  void _toggleSet(int i) {
    final log = _logs[_cur];
    final set = log.sets[i];
    setState(() => set.done = !set.done);
    if (!set.done) {
      _persist();
      return;
    }
    HapticFeedback.mediumImpact();
    final ex = _slots[_cur].exercise;
    final allDone = List.generate(_slots.length, _complete).every((d) => d);
    if (allDone) {
      _restEnd = null;
      CoachAudio.cue(Sfx.done, '全部做完了！点右上角结束，保存训练');
      _persist();
      return;
    }
    _restTotal = _slots[_cur].restSeconds;
    _restEnd = DateTime.now().add(Duration(seconds: _restTotal));
    _lastLeft = null;
    _persist(); // 连休息的结束时间一起存，杀掉 App 回来休息接着倒数
    final rest = '休息 ${speakSeconds(_restTotal)}';
    if (_complete(_cur)) {
      final n = _nextIncomplete();
      CoachAudio.cue(Sfx.done, '${ex.name}完成。$rest${n == null ? '' : '，下一个，${_slots[n].exercise.name}'}');
    } else {
      CoachAudio.cue(Sfx.done, '第 ${log.doneSets.length} 组完成，$rest');
    }
  }

  /// 修改重量时，后面还没做的组一起改
  void _setKg(int i, double kg) {
    final sets = _logs[_cur].sets;
    setState(() {
      sets[i].kg = kg;
      for (var j = i + 1; j < sets.length; j++) {
        if (!sets[j].done) sets[j].kg = kg;
      }
    });
    _persist();
  }

  void _addSet() {
    final sets = _logs[_cur].sets;
    final last = sets.isNotEmpty ? sets.last : SetLog(kg: _sugs[_cur].kg, reps: _sugs[_cur].reps);
    setState(() => sets.add(SetLog(kg: last.kg, reps: last.reps)));
    _persist();
  }

  void _removeSet() {
    final sets = _logs[_cur].sets;
    if (sets.length <= 1 || sets.last.done) return;
    setState(() => sets.removeLast());
    _persist();
  }

  Future<void> _swap() async {
    final ex = _slots[_cur].exercise;
    final alts = alternativesFor(ex);
    final picked = await showModalBottomSheet<GymExercise>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final tt = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
                  child: Text('换一个动作', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text(
                    '器械被占用？换成同样练${ex.primary.first.label}的动作',
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                for (final a in alts)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                    leading: ExerciseThumb(exercise: a, size: 52),
                    title: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${a.equip.label} · ${a.primary.map((m) => m.label).join('、')}'),
                    onTap: () => Navigator.pop(context, a),
                  ),
                if (alts.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('这个动作暂时没有可替换的动作')),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    final store = StoreScope.read(context);
    setState(() {
      _slots[_cur] = swapSlot(_slots[_cur], picked);
      _sugs[_cur] = store.suggestionFor(_slots[_cur]);
      _logs[_cur] = _newLog(_slots[_cur], _sugs[_cur]);
    });
    _persist();
  }

  Future<void> _finish() async {
    if (_doneSets == 0) {
      final quit = await _confirm('还没有完成任何一组', '现在结束不会保存记录。', '放弃训练', '继续练');
      if (quit == true && mounted) {
        _saved = true;
        StoreScope.read(context).clearSessionDraft(); // 明确放弃：清存档
        Navigator.of(context).pop();
      }
      return;
    }
    final left = [
      for (var i = 0; i < _logs.length; i++)
        if (!_complete(i)) i,
    ].length;
    if (left > 0) {
      final ok = await _confirm('还有 $left 个动作没做完', '确定现在结束吗？已完成的组会保存。', '结束并保存', '继续练');
      if (ok != true) return;
    }
    _save();
  }

  void _save() {
    if (_saved || !mounted) return;
    _saved = true;
    CoachAudio.cue(Sfx.finish, '训练完成，太棒了！');
    final store = StoreScope.read(context);
    final xpBefore = store.totalXp;
    final achBefore = {
      for (final a in kAchievements)
        if (a.unlocked(store.records)) a.id,
    };
    final record = store.saveGymSession(
      session: widget.session,
      logs: _logs,
      durationSeconds: DateTime.now().difference(_start).inSeconds,
      start: _start,
    );
    store.clearSessionDraft(); // 已落盘成正式记录，存档使命完成
    final newAch = kAchievements.where((a) => !achBefore.contains(a.id) && a.unlocked(store.records)).toList();
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) =>
            SessionSummaryPage(record: record, xpBefore: xpBefore, xpAfter: store.totalXp, newAchievements: newAch),
      ),
    );
  }

  Future<bool?> _confirm(String title, String content, String yes, String no) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: () => Navigator.pop(context, false),
          child: Text(no),
        ),
      ],
    ),
  );

  Future<void> _onBack() async {
    if (_doneSets == 0) {
      _saved = true;
      Navigator.of(context).pop();
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('退出训练？'),
        content: Text('已经完成 $_doneSets 组。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'quit'), child: const Text('不保存')),
          TextButton(onPressed: () => Navigator.pop(context, 'save'), child: const Text('保存并结束')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context),
            child: const Text('继续练'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'quit') {
      _saved = true;
      StoreScope.read(context).clearSessionDraft(); // 明确选了不保存：清存档
      Navigator.of(context).pop();
    } else if (choice == 'save') {
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final elapsed = DateTime.now().difference(_start).inSeconds;

    return PopScope(
      canPop: _saved,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.session.name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              Text(
                '${formatDuration(elapsed)} · 已完成 $_doneSets 组',
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          actions: [
            _muteButton(context),
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 38)),
                onPressed: _finish,
                child: const Text('结束'),
              ),
            ),
          ],
        ),
        body: Column(
          children: [
            _strip(context),
            Expanded(
              child: ListView(
                controller: _scroll,
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: _current(context),
              ),
            ),
            if (_restEnd != null) _restBar(context),
          ],
        ),
      ),
    );
  }

  /// 声音开关（提示音和语音一起开关，单独设置在"我的"里）
  Widget _muteButton(BuildContext context) {
    final store = StoreScope.of(context);
    final muted = !store.soundOn && !store.voiceOn;
    return IconButton(
      tooltip: muted ? '打开声音' : '静音',
      icon: Icon(muted ? Icons.volume_off_outlined : Icons.volume_up_outlined),
      onPressed: () {
        store.updateSettings(sound: muted, voice: muted);
        if (muted) {
          CoachAudio.say('声音已打开');
        } else {
          CoachAudio.stop();
        }
      },
    );
  }

  /// 顶部动作条
  Widget _strip(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 52,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        itemCount: _slots.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final sel = i == _cur;
          final done = _complete(i);
          return ChoiceChip(
            selected: sel,
            showCheckmark: false,
            avatar: done
                ? Icon(Icons.check_circle, size: 18, color: sel ? cs.onPrimary : const Color(0xFF2EB872))
                : null,
            label: Text('${i + 1}. ${_slots[i].exercise.name}'),
            labelStyle: TextStyle(color: sel ? cs.onPrimary : null, fontWeight: FontWeight.w600),
            selectedColor: cs.primary,
            onSelected: (_) => _select(i),
          );
        },
      ),
    );
  }

  List<Widget> _current(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final slot = _slots[_cur];
    final ex = slot.exercise;
    final sug = _sugs[_cur];
    final log = _logs[_cur];
    final started = log.sets.any((s) => s.done);
    final complete = _complete(_cur);
    final isLast = _cur == _slots.length - 1;
    final (trendIcon, trendColor) = switch (sug.trend) {
      Trend.up => (Icons.trending_up, const Color(0xFF2EB872)),
      Trend.down => (Icons.trending_down, const Color(0xFFF5A623)),
      Trend.keep => (Icons.trending_flat, cs.primary),
      Trend.start => (Icons.flag_outlined, cs.primary),
    };

    return [
      // —— 动作示范 ——
      Container(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 10),
        decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
        child: PoseView(key: ValueKey(ex.id), exercise: ex, height: 170),
      ),
      const SizedBox(height: 14),
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(ex.name, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final m in ex.primary) MuscleChip(m),
                    for (final m in ex.secondary) MuscleChip(m, secondary: true),
                  ],
                ),
              ],
            ),
          ),
          IconButton.filledTonal(
            tooltip: '动作详解',
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseDetailPage(exercise: ex))),
            icon: const Icon(Icons.menu_book_outlined),
          ),
          IconButton.filledTonal(tooltip: '换动作', onPressed: started ? null : _swap, icon: const Icon(Icons.swap_horiz)),
        ],
      ),
      const SizedBox(height: 12),
      _note(context, Icons.lightbulb_outline, const Color(0xFFF5A623), ex.cue),
      const SizedBox(height: 8),
      _note(context, trendIcon, trendColor, sug.reason),
      const SizedBox(height: 14),

      // —— 组 ——
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(
          children: [
            SizedBox(
              width: 36,
              child: Text('组', style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
            ),
            if (!ex.isBodyweight)
              Expanded(
                child: Text(
                  '重量 kg${ex.weightNote}',
                  textAlign: TextAlign.center,
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            Expanded(
              child: Text(
                '${ex.timed ? '秒数' : '次数'}（目标 ${slot.repsLabel}）',
                textAlign: TextAlign.center,
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 52),
          ],
        ),
      ),
      for (var i = 0; i < log.sets.length; i++) _setRow(context, i, ex),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          TextButton.icon(onPressed: _addSet, icon: const Icon(Icons.add), label: const Text('加一组')),
          if (log.sets.length > 1 && !log.sets.last.done)
            TextButton.icon(onPressed: _removeSet, icon: const Icon(Icons.remove), label: const Text('减一组')),
        ],
      ),

      // —— 感觉反馈 ——
      if (started) ...[
        const SizedBox(height: 4),
        Text(
          ex.isBodyweight ? '这个动作感觉怎么样？' : '这个重量感觉怎么样？',
          style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 2),
        Text('告诉教练，下次自动调整', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        SegmentedButton<Feel>(
          segments: const [
            ButtonSegment(value: Feel.easy, label: Text('太轻'), icon: Icon(Icons.sentiment_very_satisfied)),
            ButtonSegment(value: Feel.ok, label: Text('刚好'), icon: Icon(Icons.sentiment_satisfied)),
            ButtonSegment(value: Feel.hard, label: Text('太重'), icon: Icon(Icons.sentiment_dissatisfied)),
          ],
          emptySelectionAllowed: true,
          showSelectedIcon: false,
          selected: log.feel == null ? const <Feel>{} : {log.feel!},
          onSelectionChanged: (s) {
            setState(() => log.feel = s.isEmpty ? null : s.first);
            _persist();
          },
        ),
      ],
      const SizedBox(height: 20),
      if (complete || started)
        FilledButton.icon(
          onPressed: isLast ? _finish : () => _select(_cur + 1),
          icon: Icon(isLast ? Icons.flag : Icons.arrow_forward),
          label: Text(isLast ? '完成训练' : '下一个：${_slots[_cur + 1].exercise.name}'),
        )
      else if (!isLast)
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => _select(_cur + 1),
          child: const Text('先跳过这个动作'),
        ),
    ];
  }

  Widget _note(BuildContext context, IconData icon, Color color, String text) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: tt.bodyMedium?.copyWith(height: 1.35))),
        ],
      ),
    );
  }

  Widget _setRow(BuildContext context, int i, GymExercise ex) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final set = _logs[_cur].sets[i];
    final inc = ex.equip.increment;
    final repStep = ex.timed ? 5 : 1;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      margin: const EdgeInsets.symmetric(vertical: 3),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: set.done ? const Color(0xFF2EB872).withValues(alpha: 0.12) : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            child: Text(
              '${i + 1}',
              textAlign: TextAlign.center,
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: cs.onSurfaceVariant),
            ),
          ),
          if (!ex.isBodyweight)
            Expanded(
              child: _Stepper(
                text: fmtKg(set.kg),
                enabled: !set.done,
                onMinus: set.kg - inc >= ex.equip.minKg - 0.01 ? () => _setKg(i, set.kg - inc) : null,
                onPlus: () => _setKg(i, set.kg + inc),
                onTapText: () async {
                  final v = await _askNumber('第 ${i + 1} 组重量', 'kg', set.kg);
                  if (v != null) _setKg(i, v);
                },
              ),
            ),
          Expanded(
            child: _Stepper(
              text: '${set.reps}',
              enabled: !set.done,
              onMinus: set.reps > repStep
                  ? () {
                      setState(() => set.reps -= repStep);
                      _persist();
                    }
                  : null,
              onPlus: () {
                setState(() => set.reps += repStep);
                _persist();
              },
              onTapText: () async {
                final v = await _askNumber('第 ${i + 1} 组${ex.timed ? '秒数' : '次数'}', ex.unit, set.reps.toDouble());
                if (v != null) {
                  setState(() => set.reps = v.round().clamp(1, 999));
                  _persist();
                }
              },
            ),
          ),
          SizedBox(
            width: 52,
            child: IconButton(
              onPressed: () => _toggleSet(i),
              style: IconButton.styleFrom(
                backgroundColor: set.done ? const Color(0xFF2EB872) : cs.surfaceContainerHighest,
                foregroundColor: set.done ? Colors.white : cs.onSurfaceVariant,
              ),
              icon: const Icon(Icons.check),
            ),
          ),
        ],
      ),
    );
  }

  Future<double?> _askNumber(String title, String unit, double initial) {
    final ctrl = TextEditingController(text: fmtKg(initial));
    return showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
          decoration: InputDecoration(suffixText: unit),
          onSubmitted: (v) => Navigator.pop(context, double.tryParse(v)),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context, double.tryParse(ctrl.text)),
            child: const Text('确定'),
          ),
        ],
      ),
    ).then((v) => v == null || v < 0 || v > 999 ? null : v);
  }

  Widget _restBar(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final left = _restEnd!.difference(DateTime.now()).inSeconds.clamp(0, 9999) + 1;
    final next = _logs[_cur].sets.where((s) => !s.done).firstOrNull;
    final ex = _slots[_cur].exercise;
    final nextText = next == null
        ? (_cur < _slots.length - 1 ? '下一个动作：${_slots[_cur + 1].exercise.name}' : '')
        : '下一组：${ex.isBodyweight ? '' : '${fmtKg(next.kg)}kg × '}${next.reps} ${ex.unit}';
    return Material(
      color: cs.inverseSurface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
          child: Row(
            children: [
              SizedBox(
                width: 54,
                height: 54,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: _restTotal == 0 ? 0 : left / _restTotal,
                      strokeWidth: 5,
                      color: cs.inversePrimary,
                      backgroundColor: cs.onInverseSurface.withValues(alpha: 0.15),
                    ),
                    Icon(Icons.timer_outlined, color: cs.onInverseSurface, size: 22),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '组间休息 ${formatDuration(left)}',
                      style: tt.titleLarge?.copyWith(
                        color: cs.onInverseSurface,
                        fontWeight: FontWeight.w900,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (nextText.isNotEmpty)
                      Text(
                        nextText,
                        style: tt.bodySmall?.copyWith(color: cs.onInverseSurface.withValues(alpha: 0.75)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    _restEnd = _restEnd!.add(const Duration(seconds: 30));
                    _restTotal += 30;
                    _lastLeft = null;
                  });
                  _persist();
                },
                child: Text('+30秒', style: TextStyle(color: cs.inversePrimary)),
              ),
              TextButton(
                onPressed: () => setState(_endRest),
                child: Text('跳过', style: TextStyle(color: cs.inversePrimary)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.text,
    required this.enabled,
    required this.onMinus,
    required this.onPlus,
    required this.onTapText,
  });

  final String text;
  final bool enabled;
  final VoidCallback? onMinus;
  final VoidCallback onPlus;
  final VoidCallback onTapText;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: enabled ? onMinus : null,
          icon: const Icon(Icons.remove, size: 18),
        ),
        Flexible(
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: enabled ? onTapText : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
        IconButton(
          visualDensity: VisualDensity.compact,
          onPressed: enabled ? onPlus : null,
          icon: const Icon(Icons.add, size: 18),
        ),
      ],
    );
  }
}
