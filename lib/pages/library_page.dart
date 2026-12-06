import 'package:flutter/material.dart';

import '../data.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../store.dart';
import '../widgets/pose_view.dart';
import 'exercise_detail_page.dart';
import 'plans_page.dart';

/// 动作库：按肌群浏览所有动作
class LibraryPage extends StatefulWidget {
  const LibraryPage({super.key});

  @override
  State<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends State<LibraryPage> {
  Muscle? _filter;

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final inPlan = {
      for (final s in store.program.sessions)
        for (final slot in s.slots) slot.exerciseId,
    };
    // 选中肌群时：主要练这块肌肉的排在前面
    final f = _filter;
    final list = f == null
        ? kGymExercises
        : [
            ...kGymExercises.where((e) => e.primary.contains(f)),
            ...kGymExercises.where((e) => !e.primary.contains(f) && e.secondary.contains(f)),
          ];

    return Scaffold(
      appBar: AppBar(title: const Text('动作库')),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: SizedBox(
              height: 48,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [_chip(null, '全部'), for (final m in Muscle.values) _chip(m, m.label)],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Material(
                color: cs.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlansPage())),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: const Color(0xFF3D8BFD).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(Icons.home_outlined, color: Color(0xFF3D8BFD)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('今天不去健身房？', style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                              Text(
                                '${kPlans.length} 套居家跟练 · 无需器械 · 跟着计时练',
                                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: cs.outline),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 220,
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 0.82,
              ),
              itemCount: list.length,
              itemBuilder: (context, i) => _ExerciseCard(exercise: list[i], inPlan: inPlan.contains(list[i].id)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(Muscle? m, String label) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: m == null
            ? null
            : Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: muscleColor(m), shape: BoxShape.circle),
              ),
        label: Text(label),
        selected: _filter == m,
        showCheckmark: false,
        onSelected: (_) => setState(() => _filter = m),
      ),
    );
  }
}

class _ExerciseCard extends StatelessWidget {
  const _ExerciseCard({required this.exercise, required this.inPlan});

  final GymExercise exercise;
  final bool inPlan;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ex = exercise;
    return Material(
      color: cs.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExerciseDetailPage(exercise: ex))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: LayoutBuilder(
                        builder: (context, c) =>
                            PoseView(exercise: ex, height: c.maxHeight, playing: false, showLabel: false),
                      ),
                    ),
                    if (inPlan)
                      Positioned(
                        left: 0,
                        top: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            '计划中',
                            style: TextStyle(color: cs.onPrimary, fontSize: 10, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                ex.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: muscleColor(ex.primary.first), shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      '${ex.primary.map((m) => m.label).join('、')} · ${ex.equip.label}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
