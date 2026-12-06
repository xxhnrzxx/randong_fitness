import 'package:flutter/material.dart';

import '../data.dart';
import '../models.dart';
import '../widgets/common.dart';
import 'plan_detail_page.dart';

class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  PlanCategory? _filter;

  @override
  Widget build(BuildContext context) {
    final plans = _filter == null ? kPlans : kPlans.where((p) => p.category == _filter).toList();
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('训练计划')),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [_chip(null, '全部', Icons.apps), for (final c in PlanCategory.values) _chip(c, c.label, c.icon)],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              itemCount: plans.length + 1,
              separatorBuilder: (_, _) => const SizedBox(height: 14),
              itemBuilder: (context, i) {
                if (i == plans.length) {
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '所有训练均无需器械，在家即可完成',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.outline, fontSize: 12),
                    ),
                  );
                }
                final p = plans[i];
                return PlanCard(
                  plan: p,
                  height: 140,
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => PlanDetailPage(plan: p))),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(PlanCategory? c, String label, IconData icon) {
    final selected = _filter == c;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => setState(() => _filter = c),
      ),
    );
  }
}
