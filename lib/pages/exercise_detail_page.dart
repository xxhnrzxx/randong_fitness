import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/motivation.dart';
import '../widgets/pose_view.dart';
import 'plan_editor_page.dart';

/// 动作详解：动画示范、步骤、常见错误、真人视频、我的历史
class ExerciseDetailPage extends StatefulWidget {
  const ExerciseDetailPage({super.key, required this.exercise});

  final GymExercise exercise;

  @override
  State<ExerciseDetailPage> createState() => _ExerciseDetailPageState();
}

class _ExerciseDetailPageState extends State<ExerciseDetailPage> {
  bool _playing = true;

  Future<void> _openVideo(String site) async {
    final kw = Uri.encodeComponent(widget.exercise.videoKeyword);
    final url = switch (site) {
      'douyin' => 'https://www.douyin.com/search/$kw',
      _ => 'https://search.bilibili.com/all?keyword=$kw',
    };
    var ok = false;
    try {
      ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      await Clipboard.setData(ClipboardData(text: widget.exercise.videoKeyword));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('没能打开，已复制搜索词「${widget.exercise.videoKeyword}」')));
    }
  }

  /// 加到训练计划的某一天
  Future<void> _addToPlan() async {
    final store = StoreScope.read(context);
    final ex = widget.exercise;
    final sessions = store.program.sessions;
    final i = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) {
        final tt = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.7),
            child: ListView(
              shrinkWrap: true,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                  child: Text('把「${ex.name}」加到哪一天？', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                for (final (i, s) in sessions.indexed)
                  Builder(
                    builder: (context) {
                      final has = s.slots.any((e) => e.exerciseId == ex.id);
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                        title: Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(has ? '这天已经有这个动作了' : '${s.focus} · ${s.slots.length} 个动作'),
                        trailing: Icon(
                          has ? Icons.check_circle : Icons.add_circle_outline,
                          color: has ? cs.primary : cs.outline,
                        ),
                        onTap: has ? null : () => Navigator.pop(context, i),
                      );
                    },
                  ),
                const SizedBox(height: 12),
              ],
            ),
          ),
        );
      },
    );
    if (i == null || !mounted) return;
    store.addToPlan(i, ex.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已加入「${sessions[i].name}」'),
          action: SnackBarAction(
            label: '调整',
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlanEditorPage(initialIndex: i))),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ex = widget.exercise;
    final history = store.historyOf(ex.id);
    final alts = alternativesFor(ex);

    return Scaffold(
      appBar: AppBar(
        title: Text(ex.name),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextButton.icon(
              onPressed: _addToPlan,
              icon: const Icon(Icons.playlist_add),
              label: const Text('加入计划'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          // —— 动画 ——
          Container(
            padding: const EdgeInsets.fromLTRB(8, 16, 8, 12),
            decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(26)),
            child: Stack(
              children: [
                PoseView(exercise: ex, height: 230, playing: _playing),
                Positioned(
                  right: 4,
                  top: 0,
                  child: IconButton.filledTonal(
                    tooltip: _playing ? '暂停' : '播放',
                    onPressed: () => setState(() => _playing = !_playing),
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _tag(context, ex.equip.label, Icons.fitness_center),
              if (ex.compound) _tag(context, '复合动作', Icons.hub_outlined),
              for (final m in ex.primary) MuscleChip(m),
              for (final m in ex.secondary) MuscleChip(m, secondary: true),
            ],
          ),
          const SizedBox(height: 6),
          Text('高亮的是主要发力肌肉 · 深色标签为主要肌群，浅色为辅助', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),

          // —— 要点 ——
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFF5A623).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.lightbulb, color: Color(0xFFF5A623)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('核心要点', style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(ex.cue, style: tt.bodyLarge?.copyWith(height: 1.4)),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // —— 步骤 ——
          _header(context, '动作步骤'),
          for (final (i, s) in ex.steps.indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 12,
                    backgroundColor: cs.primary,
                    child: Text(
                      '${i + 1}',
                      style: TextStyle(color: cs.onPrimary, fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(s, style: tt.bodyLarge?.copyWith(height: 1.4))),
                ],
              ),
            ),

          // —— 常见错误 ——
          _header(context, '新手常犯的错误'),
          for (final m in ex.mistakes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(16)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _mistakeLine(context, Icons.close, const Color(0xFFE5484D), m.wrong),
                  const SizedBox(height: 6),
                  _mistakeLine(context, Icons.check, const Color(0xFF2EB872), m.fix),
                ],
              ),
            ),

          // —— 真人视频 ——
          _header(context, '看真人示范'),
          Text('一键搜索「${ex.videoKeyword}」，对照动画看更清楚', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
                  onPressed: () => _openVideo('douyin'),
                  icon: const Icon(Icons.music_note),
                  label: const Text('抖音搜索'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
                  onPressed: () => _openVideo('bilibili'),
                  icon: const Icon(Icons.smart_display_outlined),
                  label: const Text('B站搜索'),
                ),
              ),
            ],
          ),

          // —— 我的记录 ——
          if (history.isNotEmpty) ..._history(context, ex, history),

          // —— 替换动作 ——
          if (alts.isNotEmpty) ...[
            _header(context, '练同一部位的其他动作'),
            SizedBox(
              height: 128,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: alts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => SizedBox(
                  width: 104,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () =>
                        Navigator.of(context)
                            .pushReplacement(MaterialPageRoute(builder: (_) => ExerciseDetailPage(exercise: alts[i]))),
                    child: Column(
                      children: [
                        ExerciseThumb(exercise: alts[i], size: 88),
                        const SizedBox(height: 6),
                        Text(
                          alts[i].name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  List<Widget> _history(BuildContext context, GymExercise ex, List<(DateTime, ExerciseLog)> history) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final bw = ex.isBodyweight;
    final chrono = history.reversed.toList();
    final recent = chrono.length > 10 ? chrono.sublist(chrono.length - 10) : chrono;
    final best = history.fold<double>(0, (m, e) {
      final v = bw ? e.$2.bestReps.toDouble() : e.$2.topKg;
      return v > m ? v : m;
    });
    final bestE1rm = history.fold<double>(0, (m, e) => e.$2.bestE1rm > m ? e.$2.bestE1rm : m);

    return [
      _header(context, '我的记录'),
      Row(
        children: [
          Expanded(
            child: StatTile(
              icon: Icons.emoji_events_outlined,
              value: bw ? '${best.round()}' : fmtKg(best),
              unit: bw ? ex.unit : 'kg',
              label: bw ? '单组最多' : '最大重量',
              color: const Color(0xFFF2A100),
            ),
          ),
          const SizedBox(width: 8),
          if (!bw) ...[
            Expanded(
              child: StatTile(
                icon: Icons.bolt,
                value: fmtKg((bestE1rm * 2).round() / 2),
                unit: 'kg',
                label: '估算极限',
                color: const Color(0xFFFF5A36),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: StatTile(
              icon: Icons.history,
              value: '${history.length}',
              unit: '次',
              label: '练过',
              color: const Color(0xFF2D9CDB),
            ),
          ),
        ],
      ),
      if (recent.length >= 2) ...[
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.fromLTRB(8, 14, 8, 8),
          decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Text(
                  bw ? '每次最好的一组（${ex.unit}）' : '每次的最大重量（kg）',
                  style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                ),
              ),
              LineChart(
                values: recent.map((e) => bw ? e.$2.bestReps.toDouble() : e.$2.topKg).toList(),
                labels: recent.map((e) => '${e.$1.month}/${e.$1.day}').toList(),
                height: 150,
              ),
            ],
          ),
        ),
      ],
      const SizedBox(height: 6),
      for (final (d, l) in history.take(5))
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 4),
          leading: Text('${d.month}/${d.day}', style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
          title: Text(l.doneSets.map((s) => bw ? '${s.reps}${ex.unit}' : '${fmtKg(s.kg)}×${s.reps}').join('  ·  ')),
          trailing: l.feel == null ? null : Text(l.feel!.label, style: tt.labelSmall),
        ),
    ];
  }

  Widget _header(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
  );

  Widget _tag(BuildContext context, String text, IconData icon) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: cs.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _mistakeLine(BuildContext context, IconData icon, Color color, String text) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 18, color: color),
      const SizedBox(width: 8),
      Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.35))),
    ],
  );
}
