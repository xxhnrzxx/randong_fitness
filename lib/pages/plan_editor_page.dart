import 'package:flutter/material.dart';

import '../coach.dart';
import '../gym_data.dart';
import '../gym_models.dart';
import '../store.dart';
import '../widgets/motivation.dart';

String restLabel(int s) {
  if (s < 60) return '$s 秒';
  final m = s ~/ 60, r = s % 60;
  return r == 0 ? '$m 分钟' : '$m 分 $r 秒';
}

/// 计划编辑器：照着网上的计划增删动作、调整顺序、组数和次数
class PlanEditorPage extends StatefulWidget {
  const PlanEditorPage({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<PlanEditorPage> createState() => _PlanEditorPageState();
}

class _PlanEditorPageState extends State<PlanEditorPage> {
  late Program _base;
  late List<WorkoutSession> _sessions;
  int _sel = 0;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _base = StoreScope.read(context).program;
    _sessions = [..._base.sessions];
    _sel = widget.initialIndex.clamp(0, _sessions.length - 1);
  }

  WorkoutSession get _day => _sessions[_sel];

  void _update(WorkoutSession s) => setState(() {
    _sessions[_sel] = s;
    _dirty = true;
  });

  void _setSlots(List<PlanSlot> slots) => _update(_day.copyWith(slots: slots));

  void _snack(String msg) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));

  // —— 动作 ——

  /// onReorderItem 已经处理过 newIndex 的偏移
  void _reorder(int from, int to) {
    final slots = [..._day.slots];
    slots.insert(to, slots.removeAt(from));
    _setSlots(slots);
  }

  Future<void> _addExercises() async {
    final ids = await pickExercises(context, existing: {for (final s in _day.slots) s.exerciseId});
    if (ids == null || ids.isEmpty || !mounted) return;
    final store = StoreScope.read(context);
    _setSlots([..._day.slots, for (final id in ids) defaultSlot(id, store.goal, store.experience)]);
  }

  Future<void> _editSlot(int i) async {
    final r = await showModalBottomSheet<_SlotResult>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _SlotSheet(slot: _day.slots[i]),
    );
    if (r == null || !mounted) return;
    final slots = [..._day.slots];
    if (r.slot == null) {
      final removed = slots.removeAt(i);
      _setSlots(slots);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('已删除 ${removed.exercise.name}'),
            action: SnackBarAction(
              label: '撤销',
              onPressed: () {
                if (!mounted) return;
                final s = [..._day.slots]..insert(i.clamp(0, _day.slots.length), removed);
                _setSlots(s);
              },
            ),
          ),
        );
    } else {
      slots[i] = r.slot!;
      _setSlots(slots);
    }
  }

  // —— 训练日 ——

  Future<String?> _askName(String title, {String initial = ''}) async {
    final ctrl = TextEditingController(text: initial);
    final v = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLength: 10,
          decoration: const InputDecoration(hintText: '例如：胸 + 三头'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('取消')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context, ctrl.text),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    final t = v?.trim();
    return t == null || t.isEmpty ? null : t;
  }

  Future<void> _addDay() async {
    final name = await _askName('新增训练日');
    if (name == null || !mounted) return;
    setState(() {
      _sessions.add(
        WorkoutSession(
          name: name,
          focus: focusOf(const []),
          slots: const [],
          cardio: _base.sessions.firstOrNull?.cardio,
        ),
      );
      _sel = _sessions.length - 1;
      _dirty = true;
    });
  }

  Future<void> _renameDay() async {
    final name = await _askName('训练日名称', initial: _day.name);
    if (name != null) _update(_day.copyWith(name: name));
  }

  void _moveDay(int delta) {
    final to = _sel + delta;
    if (to < 0 || to >= _sessions.length) return;
    setState(() {
      _sessions.insert(to, _sessions.removeAt(_sel));
      _sel = to;
      _dirty = true;
    });
  }

  Future<void> _deleteDay() async {
    if (_sessions.length <= 1) {
      _snack('至少要保留一个训练日');
      return;
    }
    final ok = await _confirm('删除「${_day.name}」？', '这一天的 ${_day.slots.length} 个动作会一起删除。', '删除');
    if (ok != true) return;
    setState(() {
      _sessions.removeAt(_sel);
      _sel = _sel.clamp(0, _sessions.length - 1);
      _dirty = true;
    });
  }

  Future<void> _reset() async {
    final ok = await _confirm('恢复成自动生成的计划？', '你对计划的所有修改都会丢失，训练记录不受影响。', '恢复');
    if (ok != true || !mounted) return;
    StoreScope.read(context).resetProgram();
    _dirty = false;
    Navigator.of(context).pop();
    _snack('已恢复自动生成的计划');
  }

  void _save() {
    final empty = _sessions.where((s) => s.slots.isEmpty).toList();
    if (empty.isNotEmpty) {
      setState(() => _sel = _sessions.indexOf(empty.first));
      _snack('「${empty.first.name}」还没有动作，加几个动作或删掉这一天');
      return;
    }
    StoreScope.read(context).saveCustomProgram(_base.copyWith(sessions: _sessions));
    setState(() => _dirty = false);
    Navigator.of(context).pop();
    _snack('计划已保存');
  }

  Future<bool?> _confirm(String title, String content, String yes) => showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(content),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('取消')),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
          onPressed: () => Navigator.pop(context, true),
          child: Text(yes),
        ),
      ],
    ),
  );

  Future<void> _onBack() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('保存修改吗？'),
        content: const Text('你修改了训练计划还没有保存。'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, 'discard'), child: const Text('不保存')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 40)),
            onPressed: () => Navigator.pop(context, 'save'),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (choice == 'save') {
      _save();
    } else if (choice == 'discard') {
      setState(() => _dirty = false);
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final store = StoreScope.of(context);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('编辑训练计划'),
          actions: [
            TextButton(onPressed: _dirty ? _save : null, child: const Text('保存')),
            PopupMenuButton<String>(
              tooltip: '更多',
              onSelected: (v) => switch (v) {
                'rename' => _renameDay(),
                'left' => _moveDay(-1),
                'right' => _moveDay(1),
                'delete' => _deleteDay(),
                'reset' => _reset(),
                _ => null,
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'rename', child: Text('重命名这一天')),
                if (_sel > 0) const PopupMenuItem(value: 'left', child: Text('这一天往前移')),
                if (_sel < _sessions.length - 1) const PopupMenuItem(value: 'right', child: Text('这一天往后移')),
                const PopupMenuItem(value: 'delete', child: Text('删除这一天')),
                if (store.hasCustomProgram) const PopupMenuItem(value: 'reset', child: Text('恢复自动生成的计划')),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            // —— 训练日切换 ——
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                children: [
                  for (final (i, s) in _sessions.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: i == _sel,
                        showCheckmark: false,
                        label: Text('${i + 1}. ${s.name}'),
                        onSelected: (_) => setState(() => _sel = i),
                      ),
                    ),
                  ActionChip(avatar: const Icon(Icons.add, size: 18), label: const Text('加一天'), onPressed: _addDay),
                ],
              ),
            ),
            // —— 当前训练日 ——
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_day.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                        Text(
                          '${_day.focus} · ${_day.slots.length} 个动作 · 约 ${_day.estimatedMinutes} 分钟',
                          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(tooltip: '重命名', onPressed: _renameDay, icon: const Icon(Icons.edit_outlined)),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('点动作修改组数、次数、休息时间；按住右侧把手拖动调整顺序', style: tt.labelSmall?.copyWith(color: cs.outline)),
            ),
            Expanded(
              child: ReorderableListView.builder(
                buildDefaultDragHandles: false,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                itemCount: _day.slots.length,
                onReorderItem: _reorder,
                footer: Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 0),
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: _addExercises,
                    icon: const Icon(Icons.add),
                    label: const Text('添加动作'),
                  ),
                ),
                itemBuilder: (context, i) {
                  final s = _day.slots[i];
                  final ex = s.exercise;
                  return Padding(
                    key: ObjectKey(s),
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: cs.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
                        leading: ExerciseThumb(exercise: ex, size: 48),
                        title: Text(ex.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${s.sets} 组 × ${s.repsLabel} ${ex.unit} · 休息 ${restLabel(s.restSeconds)}'),
                        onTap: () => _editSlot(i),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: const Padding(padding: EdgeInsets.all(12), child: Icon(Icons.drag_handle)),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 编辑动作的结果：slot 为 null 表示删除
class _SlotResult {
  const _SlotResult(this.slot);
  final PlanSlot? slot;
}

class _SlotSheet extends StatefulWidget {
  const _SlotSheet({required this.slot});

  final PlanSlot slot;

  @override
  State<_SlotSheet> createState() => _SlotSheetState();
}

class _SlotSheetState extends State<_SlotSheet> {
  late PlanSlot _s = widget.slot;

  Future<void> _swap() async {
    final ids = await pickExercises(context, single: true, title: '换成哪个动作？');
    if (ids == null || ids.isEmpty || !mounted) return;
    setState(() => _s = swapSlot(_s, kGymById[ids.first]!));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final ex = _s.exercise;
    final step = ex.timed ? 5 : 1;
    final maxReps = ex.timed ? 300 : 50;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                ExerciseThumb(exercise: ex, size: 52),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(ex.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      Text(
                        '${ex.equip.label} · ${ex.primary.map((m) => m.label).join('、')}',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                TextButton.icon(onPressed: _swap, icon: const Icon(Icons.swap_horiz), label: const Text('换动作')),
              ],
            ),
            const SizedBox(height: 12),
            _StepperRow(
              label: '组数',
              value: '${_s.sets} 组',
              onMinus: _s.sets > 1 ? () => setState(() => _s = _s.copyWith(sets: _s.sets - 1)) : null,
              onPlus: _s.sets < 10 ? () => setState(() => _s = _s.copyWith(sets: _s.sets + 1)) : null,
            ),
            _StepperRow(
              label: ex.timed ? '最少秒数' : '最少次数',
              value: '${_s.repsLow} ${ex.unit}',
              onMinus: _s.repsLow > step ? () => setState(() => _s = _s.copyWith(repsLow: _s.repsLow - step)) : null,
              onPlus: _s.repsLow < maxReps
                  ? () => setState(() {
                      final lo = _s.repsLow + step;
                      _s = _s.copyWith(repsLow: lo, repsHigh: _s.repsHigh < lo ? lo : null);
                    })
                  : null,
            ),
            _StepperRow(
              label: ex.timed ? '最多秒数' : '最多次数',
              value: '${_s.repsHigh} ${ex.unit}',
              onMinus: _s.repsHigh > step
                  ? () => setState(() {
                      final hi = _s.repsHigh - step;
                      _s = _s.copyWith(repsHigh: hi, repsLow: _s.repsLow > hi ? hi : null);
                    })
                  : null,
              onPlus: _s.repsHigh < maxReps
                  ? () => setState(() => _s = _s.copyWith(repsHigh: _s.repsHigh + step))
                  : null,
            ),
            _StepperRow(
              label: '组间休息',
              value: restLabel(_s.restSeconds),
              onMinus: _s.restSeconds > 15
                  ? () => setState(() => _s = _s.copyWith(restSeconds: _s.restSeconds - 15))
                  : null,
              onPlus: _s.restSeconds < 300
                  ? () => setState(() => _s = _s.copyWith(restSeconds: _s.restSeconds + 15))
                  : null,
            ),
            const SizedBox(height: 4),
            Text(
              ex.timed ? '每组坚持的时间在这个范围内，做到上限后教练会建议延长。' : '网上计划写「4×10」，就把组数设成 4，最少、最多次数都设成 10。每组都做满最多次数，下次教练就会建议加重。',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: cs.error),
                  onPressed: () => Navigator.pop(context, const _SlotResult(null)),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('删除'),
                ),
                const Spacer(),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(120, 48)),
                  onPressed: () => Navigator.pop(context, _SlotResult(_s)),
                  child: const Text('确定'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperRow extends StatelessWidget {
  const _StepperRow({required this.label, required this.value, this.onMinus, this.onPlus});

  final String label, value;
  final VoidCallback? onMinus, onPlus;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(label, style: tt.bodyLarge?.copyWith(color: cs.onSurfaceVariant)),
          const Spacer(),
          IconButton(onPressed: onMinus, icon: const Icon(Icons.remove_circle_outline), tooltip: '减少$label'),
          SizedBox(
            width: 88,
            child: Text(
              value,
              textAlign: TextAlign.center,
              style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          IconButton(onPressed: onPlus, icon: const Icon(Icons.add_circle_outline), tooltip: '增加$label'),
        ],
      ),
    );
  }
}

/// 从动作库里挑动作。[single] 为 true 时点一下就返回。
Future<List<String>?> pickExercises(
  BuildContext context, {
  Set<String> existing = const {},
  bool single = false,
  String title = '添加动作',
}) => showModalBottomSheet<List<String>>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _ExercisePicker(existing: existing, single: single, title: title),
);

class _ExercisePicker extends StatefulWidget {
  const _ExercisePicker({required this.existing, required this.single, required this.title});

  final Set<String> existing;
  final bool single;
  final String title;

  @override
  State<_ExercisePicker> createState() => _ExercisePickerState();
}

class _ExercisePickerState extends State<_ExercisePicker> {
  Muscle? _filter;
  final List<String> _picked = [];

  void _toggle(String id) => setState(() => _picked.contains(id) ? _picked.remove(id) : _picked.add(id));

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final list = kGymExercises.where((e) => _filter == null || e.primary.contains(_filter)).toList();

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.82,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(widget.title, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                if (!widget.single)
                  FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(88, 40)),
                    onPressed: _picked.isEmpty ? null : () => Navigator.pop(context, _picked),
                    child: Text(_picked.isEmpty ? '添加' : '添加 ${_picked.length} 个'),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('全部'),
                    selected: _filter == null,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                ),
                for (final m in Muscle.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(m.label),
                      selected: _filter == m,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = m),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView.builder(
                itemCount: list.length,
                itemBuilder: (context, i) {
                  final e = list[i];
                  final inDay = widget.existing.contains(e.id);
                  final picked = _picked.contains(e.id);
                  return ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 2),
                    leading: ExerciseThumb(exercise: e, size: 48),
                    title: Text(e.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                      '${e.equip.label} · ${e.primary.map((m) => m.label).join('、')}${inDay ? ' · 已在这天' : ''}',
                      style: TextStyle(color: inDay ? cs.primary : null),
                    ),
                    trailing: widget.single
                        ? const Icon(Icons.chevron_right)
                        : Icon(
                            picked ? Icons.check_circle : Icons.add_circle_outline,
                            color: picked ? cs.primary : cs.outline,
                          ),
                    onTap: widget.single ? () => Navigator.pop(context, [e.id]) : () => _toggle(e.id),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}
