import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../store.dart';
import '../widgets/common.dart';
import 'workout_page.dart';

class PlanDetailPage extends StatelessWidget {
  const PlanDetailPage({super.key, required this.plan});

  final WorkoutPlan plan;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final doneTimes = store.records.where((r) => r.kind == plan.id).length;

    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            foregroundColor: Colors.white,
            backgroundColor: plan.colors.last,
            flexibleSpace: LayoutBuilder(
              builder: (context, c) {
                // t：1 = 完全展开，0 = 完全收起
                final top = MediaQuery.paddingOf(context).top;
                final minH = kToolbarHeight + top;
                final t = ((c.maxHeight - minH) / (220 + top - minH)).clamp(0.0, 1.0);
                return DecoratedBox(
                  decoration: BoxDecoration(gradient: plan.gradient),
                  child: Stack(
                    clipBehavior: Clip.hardEdge,
                    children: [
                      Positioned(
                        right: -30,
                        bottom: -30,
                        child: Icon(plan.category.icon, size: 220, color: Colors.white.withValues(alpha: 0.15)),
                      ),
                      Positioned(
                        left: 20,
                        right: 20,
                        bottom: 20,
                        child: Opacity(
                          opacity: t,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                plan.subtitle,
                                style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 14),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                plan.name,
                                style: const TextStyle(color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Positioned(
                        left: 60,
                        right: 16,
                        top: top,
                        height: kToolbarHeight,
                        child: Opacity(
                          opacity: (1 - t * 2).clamp(0.0, 1.0),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              plan.name,
                              style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  _info(context, '${plan.estimatedMinutes}', '分钟'),
                  _info(context, '${plan.steps.length}', '个动作'),
                  _info(context, '~${plan.estimatedKcal(store.weightForCalc)}', '千卡'),
                  _info(context, plan.levelLabel, '难度'),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(plan.description, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.6)),
                  if (doneTimes > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Icon(Icons.check_circle, size: 16, color: cs.primary),
                        const SizedBox(width: 6),
                        Text('已完成 $doneTimes 次', style: tt.bodySmall?.copyWith(color: cs.primary)),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(child: SectionHeader('动作列表 · 每组间休息 ${plan.restSeconds} 秒')),
          SliverList.builder(
            itemCount: plan.steps.length,
            itemBuilder: (context, i) {
              final step = plan.steps[i];
              final ex = kExerciseById[step.exerciseId]!;
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                leading: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: plan.colors.first.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(ex.icon, color: plan.colors.first),
                ),
                title: Text(ex.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(ex.target),
                trailing: Text(
                  step.amountLabel,
                  style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800, color: cs.onSurface),
                ),
                onTap: () => showExerciseSheet(context, ex, plan.colors.first),
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(backgroundColor: plan.colors.first, foregroundColor: Colors.white),
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => WorkoutPage(plan: plan))),
            icon: const Icon(Icons.play_arrow_rounded),
            label: const Text('开始训练'),
          ),
        ),
      ),
    );
  }

  Widget _info(BuildContext context, String value, String label) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Expanded(
      child: Column(
        children: [
          Text(value, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      ),
    );
  }
}

/// 动作要点底部弹窗
void showExerciseSheet(BuildContext context, Exercise ex, Color color) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final tt = Theme.of(context).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(ex.icon, color: color, size: 30),
                  ),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ex.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      Text('目标部位：${ex.target}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text('动作要点', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              for (var i = 0; i < ex.tips.length; i++)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                        child: Text('${i + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(ex.tips[i], style: tt.bodyMedium?.copyWith(height: 1.5))),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
