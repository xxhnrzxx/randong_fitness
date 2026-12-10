import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/motivation.dart';

/// 训练完成：成绩单 + 经验 + 新纪录 + 成就
class SessionSummaryPage extends StatelessWidget {
  const SessionSummaryPage({
    super.key,
    required this.record,
    required this.xpBefore,
    required this.xpAfter,
    required this.newAchievements,
  });

  final WorkoutRecord record;
  final int xpBefore, xpAfter;
  final List<Achievement> newAchievements;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final lvBefore = levelFor(xpBefore), lvAfter = levelFor(xpAfter);
    final levelUp = lvAfter.level > lvBefore.level;
    final logs = record.logs ?? const <ExerciseLog>[];
    final volume = record.volume;
    final next = store.todaySession;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 24),
          children: [
            // —— 庆祝 ——
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.4, end: 1),
                duration: const Duration(milliseconds: 700),
                curve: Curves.elasticOut,
                builder: (context, v, child) => Transform.scale(scale: v, child: child),
                child: Container(
                  width: 96,
                  height: 96,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(colors: [Color(0xFFFFB443), Color(0xFFFF5A36)]),
                  ),
                  child: const Icon(Icons.emoji_events, color: Colors.white, size: 52),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '训练完成！',
              textAlign: TextAlign.center,
              style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w900),
            ),
            Text(
              '${record.sessionName ?? record.title} · ${formatDateCn(record.date)}',
              textAlign: TextAlign.center,
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    icon: Icons.timer_outlined,
                    value: '${record.minutes}',
                    unit: '分钟',
                    label: '时长',
                    color: const Color(0xFF2D9CDB),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    icon: Icons.done_all,
                    value: '${record.doneSets}',
                    unit: '组',
                    label: '完成',
                    color: const Color(0xFF2EB872),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatTile(
                    icon: Icons.scale,
                    value: volume >= 1000 ? (volume / 1000).toStringAsFixed(1) : volume.toStringAsFixed(0),
                    unit: volume >= 1000 ? '吨' : 'kg',
                    label: '训练容量',
                    color: const Color(0xFFFF5A36),
                  ),
                ),
              ],
            ),

            // —— 经验 ——
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
              decoration: BoxDecoration(color: cs.primaryContainer, borderRadius: BorderRadius.circular(22)),
              child: Column(
                children: [
                  Row(
                    children: [
                      Icon(Icons.bolt, color: cs.primary),
                      const SizedBox(width: 6),
                      Text(
                        '+${xpAfter - xpBefore} XP',
                        style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w900, color: cs.onPrimaryContainer),
                      ),
                      const Spacer(),
                      if (levelUp)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(20)),
                          child: Text(
                            '升级啦！Lv${lvAfter.level}',
                            style: TextStyle(color: cs.onPrimary, fontWeight: FontWeight.w800, fontSize: 12),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LevelCard(xp: xpAfter),
                  const SizedBox(height: 10),
                ],
              ),
            ),

            // —— 新纪录 ——
            if (record.prs.isNotEmpty) ...[
              const SectionHeader('🏆 个人新纪录'),
              for (final id in record.prs) _prTile(context, id, logs),
            ],

            // —— 新成就 ——
            if (newAchievements.isNotEmpty) ...[
              const SectionHeader('🎉 解锁新成就'),
              for (final a in newAchievements)
                Card(
                  elevation: 0,
                  color: const Color(0xFFFFB443).withValues(alpha: 0.16),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: const Color(0xFFFFB443),
                      child: Icon(a.icon, color: Colors.white),
                    ),
                    title: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(a.desc),
                  ),
                ),
            ],

            // —— 明细 ——
            const SectionHeader('训练明细'),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(22)),
              child: Column(
                children: [
                  for (final l in logs)
                    if (kGymById[l.exerciseId] case final ex?)
                      ListTile(
                        dense: true,
                        title: Row(
                          children: [
                            Text(ex.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                            if (l.feel != null) ...[
                              const SizedBox(width: 6),
                              Text(l.feel!.label, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          l.doneSets
                              .map((s) => ex.isBodyweight ? '${s.reps}${ex.unit}' : '${fmtKg(s.kg)}×${s.reps}')
                              .join('  ·  '),
                        ),
                        trailing: record.prs.contains(l.exerciseId)
                            ? const Icon(Icons.emoji_events, color: Color(0xFFFFB443))
                            : null,
                      ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(22)),
              child: Row(
                children: [
                  Icon(Icons.event_available, color: cs.primary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '下次训练：${next.name}（${next.focus}）\n休息一天再练效果更好，重量教练已经帮你调好了。',
                      style: tt.bodyMedium?.copyWith(height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(minimumSize: const Size(64, 52)),
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => _SharePreviewDialog(
                        record: record,
                        nickname: store.nickname,
                        streak: store.streak,
                      ),
                    ),
                    icon: const Icon(Icons.ios_share),
                    label: const Text('分享成绩'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('完成')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _prTile(BuildContext context, String id, List<ExerciseLog> logs) {
    final ex = kGymById[id];
    final log = logs.where((l) => l.exerciseId == id).firstOrNull;
    if (ex == null || log == null) return const SizedBox();
    final text = ex.isBodyweight
        ? '单组最多 ${log.bestReps} ${ex.unit}'
        : '最大重量 ${fmtKg(log.topKg)}kg · 估算极限 ${fmtKg((log.bestE1rm * 2).round() / 2)}kg';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: ExerciseThumb(exercise: ex, size: 48),
      title: Text(ex.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(text),
      trailing: const Icon(Icons.trending_up, color: Color(0xFF2EB872)),
    );
  }
}

/// 分享预览弹窗：先给用户看卡片长什么样，确认后再调系统分享。
/// 系统分享不可用（部分浏览器）时，卡片本身也能直接截图保存。
class _SharePreviewDialog extends StatefulWidget {
  const _SharePreviewDialog({required this.record, required this.nickname, required this.streak});

  final WorkoutRecord record;
  final String nickname;
  final int streak;

  @override
  State<_SharePreviewDialog> createState() => _SharePreviewDialogState();
}

class _SharePreviewDialogState extends State<_SharePreviewDialog> {
  final _cardKey = GlobalKey();
  bool _busy = false;

  Future<void> _share() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      // 等当前帧画完再截，确保拿到的是完整卡片
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _cardKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) throw StateError('share card not ready');
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) throw StateError('share card encode failed');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(byteData.buffer.asUint8List(), name: 'randong-share.png', mimeType: 'image/png'),
          ],
          text: '我在燃动健身完成了「${widget.record.sessionName ?? widget.record.title}」，一起来练！',
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('系统分享不可用，可以直接截图保存这张卡片')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RepaintBoundary(
              key: _cardKey,
              child: _ShareCard(record: widget.record, nickname: widget.nickname, streak: widget.streak),
            ),
            const SizedBox(height: 10),
            Text(
              '点「分享」发给朋友，也可以截图保存这张卡片',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('关闭')),
        FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: _busy ? null : _share,
          icon: const Icon(Icons.ios_share, size: 18),
          label: Text(_busy ? '生成中…' : '分享'),
        ),
      ],
    );
  }
}

/// 成绩分享卡：品牌橙渐变竖版卡，和 App 的庆祝视觉保持一致
class _ShareCard extends StatelessWidget {
  const _ShareCard({required this.record, required this.nickname, required this.streak});

  final WorkoutRecord record;
  final String nickname;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final logs = record.logs ?? const <ExerciseLog>[];
    final volume = record.volume;
    final names = [for (final l in logs) if (kGymById[l.exerciseId] case final ex?) ex.name];
    return Container(
      width: 320,
      padding: const EdgeInsets.fromLTRB(22, 24, 22, 20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          colors: [Color(0xFFFF5A36), Color(0xFFFF8A3D), Color(0xFFFFB443)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(Icons.local_fire_department, color: Colors.white, size: 22),
              const SizedBox(width: 6),
              const Text(
                '燃动健身',
                style: TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const Spacer(),
              Text(formatDateCn(record.date), style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            record.sessionName ?? record.title,
            style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 4),
          Text('$nickname 完成了今天的训练', style: const TextStyle(color: Colors.white, fontSize: 14)),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                _stat('${record.minutes}', '分钟'),
                _stat('${record.doneSets}', '完成组数'),
                _stat(
                  volume >= 1000 ? '${(volume / 1000).toStringAsFixed(1)} 吨' : '${volume.toStringAsFixed(0)} kg',
                  '训练容量',
                ),
                _stat('${record.kcal}', '千卡'),
              ],
            ),
          ),
          if (names.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              '${names.take(6).join(' · ')}${names.length > 6 ? ' 等 ${names.length} 个动作' : ''}',
              style: const TextStyle(color: Colors.white, fontSize: 13, height: 1.5),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              if (streak > 0) ...[
                const Icon(Icons.whatshot, color: Colors.white, size: 16),
                const SizedBox(width: 4),
                Text(
                  '连续打卡 $streak 天',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                ),
                const Spacer(),
              ],
              const Text('科学开练，坚持就有回报', style: TextStyle(color: Colors.white70, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stat(String value, String label) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w900),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
        ],
      ),
    );
  }
}
