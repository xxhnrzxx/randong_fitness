import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../store.dart';

/// 手动记录户外/其他运动
Future<void> showAddRecordSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _AddRecordSheet(),
  );
}

class _AddRecordSheet extends StatefulWidget {
  const _AddRecordSheet();

  @override
  State<_AddRecordSheet> createState() => _AddRecordSheetState();
}

class _AddRecordSheetState extends State<_AddRecordSheet> {
  ActivityType _type = kActivityTypes.first;
  double _minutes = 30;
  DateTime _date = DateTime.now();

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now,
    );
    if (d != null) setState(() => _date = DateTime(d.year, d.month, d.day, now.hour, now.minute));
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final seconds = _minutes.round() * 60;
    final kcal = calcKcal(met: _type.met, weightKg: store.weightForCalc, seconds: seconds);
    final today = DateTime.now();
    final yesterday = addDays(today, -1);
    final dateLabel = sameDay(_date, today)
        ? '今天'
        : sameDay(_date, yesterday)
        ? '昨天'
        : '${_date.month}月${_date.day}日';

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('记录运动', style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('记录跑步、骑行等 App 外的运动', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final a in kActivityTypes)
                  ChoiceChip(
                    avatar: Icon(a.icon, size: 18),
                    label: Text(a.name),
                    selected: a == _type,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _type = a),
                  ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Text('时长', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text('${_minutes.round()} 分钟', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
            Slider(
              value: _minutes,
              min: 5,
              max: 180,
              divisions: 35,
              label: '${_minutes.round()} 分钟',
              onChanged: (v) => setState(() => _minutes = v),
            ),
            Row(
              children: [
                Text('日期', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                TextButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.calendar_today, size: 18),
                  label: Text(dateLabel),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cs.primaryContainer.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(Icons.local_fire_department, color: cs.primary),
                  const SizedBox(width: 8),
                  Text('预计消耗约 $kcal 千卡', style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  final messenger = ScaffoldMessenger.of(context);
                  store.addRecord(
                    WorkoutRecord(
                      id: DateTime.now().microsecondsSinceEpoch.toString(),
                      date: _date,
                      title: _type.name,
                      kind: 'manual:${_type.key}',
                      durationSeconds: seconds,
                      kcal: kcal,
                    ),
                  );
                  Navigator.of(context).pop();
                  messenger.showSnackBar(SnackBar(content: Text('已记录 ${_type.name} ${_minutes.round()} 分钟')));
                },
                child: const Text('保存'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
