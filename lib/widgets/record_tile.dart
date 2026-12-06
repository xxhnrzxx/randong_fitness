import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../store.dart';

/// 训练记录列表项
class RecordTile extends StatelessWidget {
  const RecordTile({super.key, required this.record, this.showDate = true});

  final WorkoutRecord record;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final plan = kPlanById[record.kind];
    final activity = record.isManual ? kActivityByKey[record.kind.substring(7)] : null;
    final color = plan?.colors.first ?? cs.primary;
    final icon = record.isGym ? Icons.fitness_center : (plan?.category.icon ?? activity?.icon ?? Icons.bolt);
    final d = record.date;
    final time = '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final when = showDate ? '${d.month}月${d.day}日 $time' : time;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
      leading: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(14)),
        child: Icon(icon, color: color),
      ),
      title: Text(record.title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      subtitle: Text(
        record.isGym
            ? '$when · ${record.doneSets} 组 · ${record.volume.round()}kg${record.prs.isEmpty ? '' : ' · 🏆${record.prs.length}'}'
            : record.isManual
            ? '$when · 手动记录'
            : '$when · ${record.exercises} 个动作',
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(formatMinutes(record.durationSeconds), style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text('${record.kcal} 千卡', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}
