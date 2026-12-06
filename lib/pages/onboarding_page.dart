import 'package:flutter/material.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../store.dart';
import '../widgets/pose_view.dart';

/// 新手引导：问几个问题，生成专属训练计划
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key, this.editing = false});

  /// 从"我的"页重新定制计划（跳过欢迎页，完成后返回）
  final bool editing;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  static const _total = 8;

  late final PageController _pc;
  late int _page;
  Goal? _goal;
  Experience? _exp;
  PushupLevel? _push;
  int _days = 3;
  SplitType _split = SplitType.auto;
  double _weight = 65;
  double _height = 170;
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _page = widget.editing ? 1 : 0;
    _pc = PageController(initialPage: _page);
    final s = StoreScope.read(context);
    _height = s.heightCm;
    _weight = s.latestWeight ?? 65;
    _days = s.weeklyGoal.clamp(2, 6);
    if (widget.editing || s.onboarded) {
      _goal = s.goal;
      _exp = s.experience;
      _push = s.pushup;
      _split = s.split;
    }
    if (s.nickname != '健身达人') _name.text = s.nickname;
  }

  @override
  void dispose() {
    _pc.dispose();
    _name.dispose();
    super.dispose();
  }

  bool get _canNext => switch (_page) {
    1 => _goal != null,
    2 => _exp != null,
    3 => _push != null,
    _ => true,
  };

  void _go(int p) {
    FocusScope.of(context).unfocus();
    setState(() => _page = p);
    _pc.animateToPage(p, duration: const Duration(milliseconds: 320), curve: Curves.easeOutCubic);
  }

  Future<void> _finish() async {
    final s = StoreScope.read(context);
    if (s.hasCustomProgram) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('替换你编辑过的计划？'),
          content: const Text('你之前手动调整过训练计划，保存后会换成这份新生成的计划。'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('替换'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final name = _name.text.trim();
    s.updateProfile(
      goal: _goal,
      experience: _exp,
      pushup: _push,
      weeklyGoal: _days,
      split: _split,
      heightCm: _height,
      nickname: name.isEmpty ? null : name,
      onboarded: true,
    );
    s.chooseNextSession(0);
    if (s.latestWeight == null || (s.latestWeight! - _weight).abs() > 0.01) s.addWeight(_weight);
    if (widget.editing) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final first = widget.editing ? 1 : 0;
    final last = _page == _total - 1;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            // —— 顶部进度 ——
            if (_page > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 20, 0),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: _page > first ? () => _go(_page - 1) : () => Navigator.of(context).maybePop(),
                      icon: Icon(_page > first ? Icons.arrow_back : Icons.close),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: _page / (_total - 1)),
                          duration: const Duration(milliseconds: 300),
                          builder: (context, v, _) => LinearProgressIndicator(
                            value: v,
                            minHeight: 6,
                            backgroundColor: cs.surfaceContainerHighest,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // key：顶部进度条出现时 PageView 不会被重建（否则会丢失翻页）
            Expanded(
              key: const ValueKey('pages'),
              child: PageView(
                controller: _pc,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _welcome(context),
                  _question(
                    '你的健身目标是？',
                    '不同目标的次数和休息时间不一样',
                    Goal.values
                        .map(
                          (g) => _Option(
                            icon: g.icon,
                            title: g.label,
                            subtitle: g.desc,
                            selected: _goal == g,
                            onTap: () => setState(() => _goal = g),
                          ),
                        )
                        .toList(),
                  ),
                  _question(
                    '你的训练经验？',
                    '新手会先用器械和哑铃，更安全、更容易学',
                    Experience.values
                        .map(
                          (e) => _Option(
                            icon: const [Icons.eco_outlined, Icons.park_outlined, Icons.forest_outlined][e.index],
                            title: e.label,
                            subtitle: e.desc,
                            selected: _exp == e,
                            onTap: () => setState(() => _exp = e),
                          ),
                        )
                        .toList(),
                  ),
                  _question(
                    '现在能做几个标准俯卧撑？',
                    '用来估算你的起始重量，不准也没关系，练一次就会自动校准',
                    PushupLevel.values
                        .map(
                          (p) => _Option(
                            icon: const [
                              Icons.sentiment_neutral,
                              Icons.sentiment_satisfied,
                              Icons.sentiment_very_satisfied,
                            ][p.index],
                            title: p.label,
                            selected: _push == p,
                            onTap: () => setState(() => _push = p),
                          ),
                        )
                        .toList(),
                  ),
                  _daysPage(context),
                  _splitPage(context),
                  _bodyPage(context),
                  if (_goal != null && _exp != null && _push != null) _resultPage(context) else const SizedBox(),
                ],
              ),
            ),
            if (_page > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: !_canNext ? null : (last ? _finish : () => _go(_page + 1)),
                    child: Text(
                      last
                          ? (widget.editing ? '保存计划' : '开始我的训练之旅')
                          : _page == _total - 2
                          ? '生成我的计划'
                          : '下一步',
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _welcome(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    Widget feature(IconData icon, String title, String sub) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: cs.primary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
                Text(sub, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
          ),
        ],
      ),
    );

    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
      children: [
        Container(
          height: 230,
          decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(28)),
          padding: const EdgeInsets.all(12),
          child: PoseView(exercise: kGymById['goblet_squat']!, height: 170),
        ),
        const SizedBox(height: 24),
        Text('去健身房不知道练什么？', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text(
          '燃动健身是你口袋里的私人教练',
          style: tt.titleMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        feature(Icons.event_note, '每天告诉你练什么', '按你的目标和经验排好计划，打开就知道今天练哪里'),
        feature(Icons.accessibility_new, '动画演示标准动作', '发力肌肉高亮、常见错误对照，不用再边练边刷视频'),
        feature(Icons.trending_up, '自动帮你算重量', '根据上次的表现推荐今天的重量，进步看得见'),
        feature(Icons.local_fire_department, '让坚持变简单', '连续打卡、等级、成就，休息日拉伸也算数'),
        const SizedBox(height: 20),
        FilledButton(onPressed: () => _go(1), child: const Text('1 分钟定制我的计划')),
      ],
    );
  }

  Widget _question(String title, String sub, List<Widget> options) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Text(title, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(sub, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 24),
        for (final o in options) Padding(padding: const EdgeInsets.only(bottom: 12), child: o),
      ],
    );
  }

  Widget _daysPage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Text('每周能去几次健身房？', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('选一个能长期坚持的数字，比一时冲动更重要', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 28),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var d = 2; d <= 6; d++)
              GestureDetector(
                onTap: Feedback.wrapForTap(() => setState(() => _days = d), context),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 56,
                  height: 72,
                  decoration: BoxDecoration(
                    color: _days == d ? cs.primary : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '$d',
                        style: tt.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w900,
                          color: _days == d ? cs.onPrimary : cs.onSurface,
                        ),
                      ),
                      Text('天', style: tt.labelSmall?.copyWith(color: _days == d ? cs.onPrimary : cs.onSurfaceVariant)),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text(switch (_days) {
          2 => '每周 2 练：每次练全身最划算。',
          3 => '每周 3 练：全身训练，或者三分化每个部位一周练一次，都可以。',
          4 => '每周 4 练：上下肢分化或三分化都很合适。',
          _ => '每周 $_days 练：三分化或五分化，每个部位练得更透。',
        }, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      ],
    );
  }

  Widget _splitPage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final exp = _exp ?? Experience.beginner;
    final preview = buildProgram(_goal ?? Goal.muscle, exp, _days, _split);
    const icons = {
      SplitType.auto: Icons.auto_awesome,
      SplitType.fullBody: Icons.accessibility_new,
      SplitType.upperLower: Icons.swap_vert,
      SplitType.bro3: Icons.looks_3_outlined,
      SplitType.ppl: Icons.call_split,
      SplitType.fiveDay: Icons.looks_5_outlined,
    };
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Text('想怎么分化？', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('照着网上的计划练？选一样的分化就行，生成后还能在「我的 → 编辑计划」里增删动作', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 20),
        for (final sp in SplitType.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _Option(
              icon: icons[sp]!,
              title: sp.label,
              subtitle: sp == SplitType.auto ? '按你的情况会用：${resolveSplit(sp, exp, _days).label}' : sp.desc,
              selected: _split == sp,
              onTap: () => setState(() => _split = sp),
            ),
          ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '一轮 ${preview.sessions.length} 个训练日，按顺序轮换',
                style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final s in preview.sessions)
                    Chip(label: Text(s.name), visualDensity: VisualDensity.compact, side: BorderSide.none),
                ],
              ),
              if (exp == Experience.beginner && (_split == SplitType.fiveDay || _split == SplitType.bro3)) ...[
                const SizedBox(height: 8),
                Text(
                  '新手每个部位每周只练 1 次，进步会慢一些。刚开始也可以先选「智能推荐」。',
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _bodyPage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Text('最后，介绍一下你自己', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text('体重用来推算起始重量和消耗，只保存在你的手机上', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 24),
        TextField(
          controller: _name,
          maxLength: 12,
          decoration: InputDecoration(
            labelText: '昵称（选填）',
            filled: true,
            fillColor: cs.surfaceContainerLow,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
        const SizedBox(height: 8),
        _NumberSlider(
          label: '体重',
          unit: 'kg',
          value: _weight,
          min: 35,
          max: 150,
          step: 0.5,
          onChanged: (v) => setState(() => _weight = v),
        ),
        const SizedBox(height: 12),
        _NumberSlider(
          label: '身高',
          unit: 'cm',
          value: _height,
          min: 140,
          max: 210,
          step: 1,
          onChanged: (v) => setState(() => _height = v),
        ),
      ],
    );
  }

  Widget _resultPage(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final program = buildProgram(_goal!, _exp!, _days, _split);
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      children: [
        Text('你的专属计划', style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        Text(
          '${_goal!.label} · ${_exp!.label} · 每周 $_days 练',
          style: tt.bodyMedium?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFFF7A45), Color(0xFFFF4D6D)]),
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                program.name,
                style: tt.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 4),
              Text(program.desc, style: tt.bodyMedium?.copyWith(color: Colors.white.withValues(alpha: 0.92))),
            ],
          ),
        ),
        const SizedBox(height: 8),
        for (final s in program.sessions) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(s.name, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s.focus, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                    Text('约 ${s.estimatedMinutes} 分钟', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
                const SizedBox(height: 6),
                for (final slot in s.slots) _slotLine(context, slot),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text('起始重量是根据你的情况估算的，第一次练完点"太轻 / 刚好 / 太重"，教练会自动调整。', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ],
    );
  }

  Widget _slotLine(BuildContext context, PlanSlot slot) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ex = slot.exercise;
    final sug = suggest(slot: slot, history: const [], bodyweight: _weight, exp: _exp!, pushup: _push!);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: muscleColor(ex.primary.first), shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(ex.name, style: tt.bodyMedium)),
          Text(
            '${slot.sets}×${slot.repsLabel}${ex.timed ? '秒' : ''}',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
          SizedBox(
            width: 64,
            child: Text(
              ex.isBodyweight ? '自重' : '${fmtKg(sug.kg)}kg',
              textAlign: TextAlign.right,
              style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w700, color: cs.primary),
            ),
          ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.icon, required this.title, this.subtitle, required this.selected, required this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(icon, size: 28, color: selected ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    if (subtitle != null) Text(subtitle!, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              AnimatedOpacity(
                opacity: selected ? 1 : 0,
                duration: const Duration(milliseconds: 200),
                child: Icon(Icons.check_circle, color: cs.primary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NumberSlider extends StatelessWidget {
  const _NumberSlider({
    required this.label,
    required this.unit,
    required this.value,
    required this.min,
    required this.max,
    required this.step,
    required this.onChanged,
  });

  final String label, unit;
  final double value, min, max, step;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final v = value.clamp(min, max);
    String fmt(double x) => step < 1 ? x.toStringAsFixed(1) : x.toStringAsFixed(0);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
      decoration: BoxDecoration(color: cs.surfaceContainerLow, borderRadius: BorderRadius.circular(20)),
      child: Column(
        children: [
          Row(
            children: [
              Text(label, style: tt.titleSmall?.copyWith(color: cs.onSurfaceVariant)),
              const Spacer(),
              IconButton(
                onPressed: v > min ? () => onChanged((v - step).clamp(min, max)) : null,
                icon: const Icon(Icons.remove_circle_outline),
              ),
              SizedBox(
                width: 96,
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: fmt(v),
                        style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
                      ),
                      TextSpan(
                        text: ' $unit',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              IconButton(
                onPressed: v < max ? () => onChanged((v + step).clamp(min, max)) : null,
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
          Slider(
            value: v,
            min: min,
            max: max,
            divisions: ((max - min) / step).round(),
            onChanged: (x) => onChanged((x / step).round() * step),
          ),
        ],
      ),
    );
  }
}
