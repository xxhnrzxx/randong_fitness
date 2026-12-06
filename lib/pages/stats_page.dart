import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import '../widgets/record_tile.dart';
import 'add_record_sheet.dart';
import 'exercise_detail_page.dart';

class StatsPage extends StatefulWidget {
  const StatsPage({super.key});

  @override
  State<StatsPage> createState() => _StatsPageState();
}

class _StatsPageState extends State<StatsPage> {
  late DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);

  void _deleteRecord(AppStore store, WorkoutRecord r) {
    store.removeRecord(r.id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已删除「${r.title}」'),
          action: SnackBarAction(label: '撤销', onPressed: () => store.restoreRecord(r)),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();

    // 本周 & 上周每日分钟
    final monday = startOfWeek(now);
    final byDay = store.secondsByDay;
    final week = List.generate(7, (i) => ((byDay[addDays(monday, i)] ?? 0) / 60).round());
    final weekTotal = week.fold<int>(0, (s, v) => s + v);
    final lastWeekTotal =
        List.generate(7, (i) => byDay[addDays(monday, i - 7)] ?? 0).fold<int>(0, (s, v) => s + v) ~/ 60;
    final diff = weekTotal - lastWeekTotal;

    final totalSeconds = store.records.fold<int>(0, (s, r) => s + r.durationSeconds);
    final totalKcal = store.records.fold<int>(0, (s, r) => s + r.kcal);

    // 每个练过的动作：第一次 vs 最好（自重动作看次数）
    final progress = <(GymExercise, double, double, int)>[];
    for (final ex in kGymExercises) {
      final h = store.historyOf(ex.id);
      if (h.isEmpty) continue;
      double v(ExerciseLog l) => ex.isBodyweight ? l.bestReps.toDouble() : l.topKg;
      final best = h.map((e) => v(e.$2)).reduce(math.max);
      progress.add((ex, v(h.last.$2), best, h.length));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('数据统计')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => showAddRecordSheet(context),
        icon: const Icon(Icons.add),
        label: const Text('记录运动'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          // —— 累计 ——
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: [cs.primary, Color.lerp(cs.primary, Colors.pink, 0.35)!]),
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  _total(context, '${store.records.length}', '累计次数'),
                  totalSeconds < 3600
                      ? _total(context, '${(totalSeconds / 60).round()}', '累计分钟')
                      : _total(context, (totalSeconds / 3600).toStringAsFixed(1), '累计小时'),
                  _total(context, '$totalKcal', '累计千卡'),
                ],
              ),
            ),
          ),

          // —— 本周 ——
          const SectionHeader('本周训练时长（分钟）'),
          _card(
            context,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('$weekTotal', style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text('分钟', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                    const Spacer(),
                    if (weekTotal > 0 || lastWeekTotal > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (diff >= 0 ? Colors.green : Colors.orange).withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          diff >= 0 ? '较上周 +$diff' : '较上周 $diff',
                          style: tt.labelMedium?.copyWith(
                            color: diff >= 0 ? Colors.green.shade700 : Colors.orange.shade800,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                WeekBarChart(minutes: week, todayIndex: now.weekday - 1),
              ],
            ),
          ),

          // —— 力量进步 ——
          if (progress.isNotEmpty) ...[
            const SectionHeader('力量进步'),
            _card(
              context,
              Column(
                children: [
                  for (final (ex, first, best, n) in progress)
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => ExerciseDetailPage(exercise: ex))),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(color: muscleColor(ex.primary.first), shape: BoxShape.circle),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(ex.name, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            ),
                            Text(
                              ex.isBodyweight
                                  ? '${first.round()} → ${best.round()} ${ex.unit}'
                                  : '${fmtKg(first)} → ${fmtKg(best)} kg',
                              style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 8),
                            SizedBox(
                              width: 64,
                              child: Text(
                                best > first
                                    ? '+${ex.isBodyweight ? (best - first).round() : fmtKg(best - first)}'
                                    : '练了 $n 次',
                                textAlign: TextAlign.right,
                                style: tt.labelMedium?.copyWith(
                                  color: best > first ? const Color(0xFF2EB872) : cs.onSurfaceVariant,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],

          // —— 月历 ——
          const SectionHeader('训练日历'),
          _card(context, _calendar(context, store, byDay)),

          // —— 记录 ——
          SectionHeader('全部记录（${store.records.length}）'),
          if (store.records.isEmpty)
            const EmptyHint(icon: Icons.history, text: '暂无记录\n完成一次训练或点击右下角手动记录')
          else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('左滑可删除记录', style: tt.bodySmall?.copyWith(color: cs.outline)),
            ),
            for (final r in store.records)
              Dismissible(
                key: ValueKey(r.id),
                direction: DismissDirection.endToStart,
                background: Container(
                  color: cs.errorContainer,
                  alignment: Alignment.centerRight,
                  padding: const EdgeInsets.only(right: 24),
                  child: Icon(Icons.delete_outline, color: cs.onErrorContainer),
                ),
                onDismissed: (_) => _deleteRecord(store, r),
                child: RecordTile(record: r),
              ),
          ],
        ],
      ),
    );
  }

  Widget _total(BuildContext context, String value, String label) {
    final tt = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: tt.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 2),
          Text(label, style: tt.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.85))),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, Widget child) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }

  Widget _calendar(BuildContext context, AppStore store, Map<DateTime, int> byDay) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final now = DateTime.now();
    final first = _month;
    final daysInMonth = DateTime(first.year, first.month + 1, 0).day;
    final leading = first.weekday - 1;
    final cells = leading + daysInMonth;
    final rows = (cells / 7).ceil();
    final isCurrentMonth = first.year == now.year && first.month == now.month;
    final activeDays = List.generate(
      daysInMonth,
      (i) => DateTime(first.year, first.month, i + 1),
    ).where((d) => (byDay[d] ?? 0) > 0).length;

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
            ),
            Expanded(
              child: Column(
                children: [
                  Text('${first.year}年${first.month}月', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text('训练 $activeDays 天', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              onPressed: isCurrentMonth ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            for (final w in kWeekdayShort)
              Expanded(
                child: Center(
                  child: Text(w, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (var r = 0; r < rows; r++)
          Row(
            children: List.generate(7, (c) {
              final idx = r * 7 + c;
              final dayNum = idx - leading + 1;
              if (dayNum < 1 || dayNum > daysInMonth) return const Expanded(child: SizedBox(height: 40));
              final d = DateTime(first.year, first.month, dayNum);
              final secs = byDay[d] ?? 0;
              final isToday = sameDay(d, now);
              // 颜色深浅：按训练时长，60 分钟封顶
              final t = secs == 0 ? 0.0 : 0.35 + 0.65 * math.min(1.0, secs / 3600);
              return Expanded(
                child: GestureDetector(
                  onTap: secs == 0 ? null : Feedback.wrapForTap(() => _showDay(context, store, d), context),
                  child: Container(
                    height: 36,
                    margin: const EdgeInsets.all(2),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: secs > 0 ? cs.primary.withValues(alpha: t) : null,
                      borderRadius: BorderRadius.circular(10),
                      border: isToday ? Border.all(color: cs.primary, width: 2) : null,
                    ),
                    child: Text(
                      '$dayNum',
                      style: tt.labelMedium?.copyWith(
                        color: t > 0.6
                            ? cs.onPrimary
                            : t > 0
                            ? cs.onPrimaryContainer
                            : (d.isAfter(now) ? cs.outline : cs.onSurface),
                        fontWeight: secs > 0 || isToday ? FontWeight.w800 : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              );
            }),
          ),
      ],
    );
  }

  void _showDay(BuildContext context, AppStore store, DateTime d) {
    final list = store.recordsOn(d);
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                formatDateCn(d),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
            for (final r in list) RecordTile(record: r, showDate: false),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
