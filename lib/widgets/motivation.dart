import 'package:flutter/material.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../store.dart';
import 'common.dart';
import 'pose_view.dart';

/// 连续打卡徽章
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.days});

  final int days;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final active = days > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: active ? cs.primaryContainer : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.local_fire_department, size: 20, color: active ? cs.primary : cs.outline),
          const SizedBox(width: 4),
          Text(
            '连续 $days 天',
            style: TextStyle(fontWeight: FontWeight.w700, color: active ? cs.onPrimaryContainer : cs.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

/// 等级 & 经验条
class LevelCard extends StatelessWidget {
  const LevelCard({super.key, required this.xp, this.onTap, this.compact = false});

  final int xp;
  final VoidCallback? onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final lv = levelFor(xp);
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: compact ? 10 : 14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFFFFB443), Color(0xFFFF5A36)]),
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  'Lv${lv.level}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(lv.title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                        const Spacer(),
                        Text(
                          lv.ceil == null ? '$xp XP' : '$xp / ${lv.ceil} XP',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: lv.progress(xp)),
                        duration: const Duration(milliseconds: 700),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 7,
                          color: const Color(0xFFFF8A3D),
                          backgroundColor: cs.surfaceContainerHighest,
                        ),
                      ),
                    ),
                    if (!compact && lv.ceil != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '再获得 ${lv.ceil! - xp} XP 升到 Lv${lv.level + 1}',
                        style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
              if (onTap != null) Icon(Icons.chevron_right, color: cs.outline),
            ],
          ),
        ),
      ),
    );
  }
}

/// 本周目标：圆环 + 一周打卡点
class WeekGoalCard extends StatelessWidget {
  const WeekGoalCard({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final monday = startOfWeek(now);
    final trainedDays = store.thisWeek.map((r) => dayOf(r.date)).toSet();
    final done = store.activeDaysThisWeek;
    final goal = store.weeklyGoal;
    final left = goal - done;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
      child: Column(
        children: [
          Row(
            children: [
              ProgressRing(
                progress: goal == 0 ? 0 : done / goal,
                size: 72,
                stroke: 9,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$done',
                        style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(
                        text: '/$goal',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('本周目标', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(
                      left > 0 ? '每周练 $goal 天，还差 $left 天' : '本周目标已达成，太棒了！',
                      style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(7, (i) {
              final d = addDays(monday, i);
              final trained = trainedDays.contains(d);
              final isToday = sameDay(d, now);
              final future = d.isAfter(now);
              return Column(
                children: [
                  Text(
                    kWeekdayShort[i],
                    style: tt.labelSmall?.copyWith(
                      color: isToday ? cs.primary : cs.onSurfaceVariant,
                      fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: trained ? cs.primary : (future ? Colors.transparent : cs.surfaceContainerHighest),
                      border: isToday && !trained ? Border.all(color: cs.primary, width: 2) : null,
                    ),
                    child: trained
                        ? Icon(Icons.check, size: 18, color: cs.onPrimary)
                        : Center(
                            child: Text(
                              '${d.day}',
                              style: tt.labelMedium?.copyWith(color: future ? cs.outline : cs.onSurfaceVariant),
                            ),
                          ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// 肌肉恢复地图
class MuscleRecoveryCard extends StatelessWidget {
  const MuscleRecoveryCard({super.key, required this.recovery});

  final Map<Muscle, double> recovery;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ms = Muscle.values;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              for (final (c, t) in [
                (recoveryColor(1), '可以练'),
                (recoveryColor(0.6), '恢复中'),
                (recoveryColor(0), '需要休息'),
              ]) ...[
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text(t, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                const SizedBox(width: 12),
              ],
            ],
          ),
          const SizedBox(height: 10),
          for (var row = 0; row < ms.length; row += 2)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  for (final m in ms.sublist(row, (row + 2).clamp(0, ms.length))) ...[
                    Expanded(child: _bar(context, m)),
                    if (m != ms.last && ms.indexOf(m) == row) const SizedBox(width: 18),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _bar(BuildContext context, Muscle m) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final v = recovery[m] ?? 1;
    final c = recoveryColor(v);
    return Row(
      children: [
        SizedBox(width: 44, child: Text(m.label, style: tt.labelMedium)),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: v,
              minHeight: 8,
              color: c,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
        ),
        SizedBox(
          width: 38,
          child: Text(
            '${(v * 100).round()}%',
            textAlign: TextAlign.right,
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// 动作缩略图（静态骨架）
class ExerciseThumb extends StatelessWidget {
  const ExerciseThumb({super.key, required this.exercise, this.size = 56});

  final GymExercise exercise;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.06),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest, borderRadius: BorderRadius.circular(size * 0.25)),
      child: PoseView(exercise: exercise, height: size * 0.88, playing: false, showLabel: false),
    );
  }
}

/// 肌群小标签
class MuscleChip extends StatelessWidget {
  const MuscleChip(this.muscle, {super.key, this.secondary = false});

  final Muscle muscle;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final c = muscleColor(muscle);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: secondary ? 0.08 : 0.16),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        muscle.label,
        style: TextStyle(color: c, fontSize: 12, fontWeight: secondary ? FontWeight.w500 : FontWeight.w700),
      ),
    );
  }
}
