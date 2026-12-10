import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'data.dart';
import 'gym_data.dart';
import 'gym_models.dart';
import 'models.dart';

// ═══════════════════════ 训练计划 ═══════════════════════

/// 训练日里的一个动作安排
class PlanSlot {
  const PlanSlot({
    required this.exerciseId,
    required this.sets,
    required this.repsLow,
    required this.repsHigh,
    required this.restSeconds,
  });

  final String exerciseId;
  final int sets;
  final int repsLow, repsHigh;
  final int restSeconds;

  GymExercise get exercise => kGymById[exerciseId]!;

  String get repsLabel => repsLow == repsHigh ? '$repsLow' : '$repsLow-$repsHigh';

  PlanSlot copyWith({String? exerciseId, int? sets, int? repsLow, int? repsHigh, int? restSeconds}) => PlanSlot(
    exerciseId: exerciseId ?? this.exerciseId,
    sets: sets ?? this.sets,
    repsLow: repsLow ?? this.repsLow,
    repsHigh: repsHigh ?? this.repsHigh,
    restSeconds: restSeconds ?? this.restSeconds,
  );

  Map<String, dynamic> toJson() => {'id': exerciseId, 'sets': sets, 'lo': repsLow, 'hi': repsHigh, 'rest': restSeconds};

  /// 动作已从动作库移除时返回 null
  static PlanSlot? fromJson(Map<String, dynamic> m) {
    final id = m['id'] as String;
    if (!kGymById.containsKey(id)) return null;
    return PlanSlot(
      exerciseId: id,
      sets: m['sets'] as int,
      repsLow: m['lo'] as int,
      repsHigh: m['hi'] as int,
      restSeconds: m['rest'] as int,
    );
  }
}

/// 一个训练日（如"推"、"上肢 A"）
class WorkoutSession {
  const WorkoutSession({required this.name, required this.focus, required this.slots, this.cardio});

  final String name;

  /// 一句话说明练哪里
  final String focus;
  final List<PlanSlot> slots;

  /// 减脂目标：结束后的有氧建议
  final String? cardio;

  /// 主要训练的肌群（按出现次数排序）
  List<Muscle> get muscles => musclesOf(slots);

  /// 估算时长：每组约 45 秒 + 组间休息 + 8 分钟热身
  int get estimatedMinutes {
    final s = slots.fold<int>(0, (t, e) => t + e.sets * (45 + e.restSeconds));
    return (s / 60 + 8 + (cardio != null ? 15 : 0)).round();
  }

  /// 编辑后重新生成"练哪里"
  WorkoutSession copyWith({String? name, List<PlanSlot>? slots}) {
    final ss = slots ?? this.slots;
    return WorkoutSession(name: name ?? this.name, focus: focusOf(ss), slots: ss, cardio: cardio);
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'focus': focus,
    'slots': slots.map((e) => e.toJson()).toList(),
    if (cardio != null) 'cardio': cardio,
  };

  factory WorkoutSession.fromJson(Map<String, dynamic> m) => WorkoutSession(
    name: m['name'] as String,
    focus: m['focus'] as String? ?? '',
    slots: [for (final e in m['slots'] as List) ?PlanSlot.fromJson(e as Map<String, dynamic>)],
    cardio: m['cardio'] as String?,
  );
}

List<Muscle> musclesOf(List<PlanSlot> slots) {
  final count = <Muscle, int>{};
  for (final s in slots) {
    for (final m in s.exercise.primary) {
      count[m] = (count[m] ?? 0) + s.sets;
    }
  }
  return count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
}

/// "胸 · 三头 · 肩"
String focusOf(List<PlanSlot> slots) {
  final m = musclesOf(slots);
  return m.isEmpty ? '还没有动作' : m.take(4).map((e) => e.label).join(' · ');
}

class Program {
  const Program({required this.name, required this.desc, required this.sessions});

  final String name;
  final String desc;
  final List<WorkoutSession> sessions;

  Program copyWith({String? name, String? desc, List<WorkoutSession>? sessions}) =>
      Program(name: name ?? this.name, desc: desc ?? this.desc, sessions: sessions ?? this.sessions);

  Map<String, dynamic> toJson() => {'name': name, 'desc': desc, 'sessions': sessions.map((e) => e.toJson()).toList()};

  factory Program.fromJson(Map<String, dynamic> m) => Program(
    name: m['name'] as String,
    desc: m['desc'] as String? ?? '',
    sessions: [for (final e in m['sessions'] as List) WorkoutSession.fromJson(e as Map<String, dynamic>)],
  );
}

/// 进行中的训练存档：训练页每有改动就落盘，App 被杀后能恢复。
/// slots 与 logs 按下标配对存（items），恢复时动作已被移除的那一对整体丢弃，
/// 保证两个列表始终对齐。
class SessionDraft {
  SessionDraft({
    required this.start,
    required this.session,
    required this.slots,
    required this.logs,
    required this.cur,
    this.restEnd,
    this.restTotal = 0,
  });

  /// 训练开始时间（恢复后计时接着走）
  final DateTime start;

  /// 进入训练时的训练日（名字用来匹配计划轮换，focus/cardio 用来还原页面）
  final WorkoutSession session;

  /// 当前动作安排（训练中换过动作，以这里为准，不是 session.slots）
  final List<PlanSlot> slots;

  /// 与 slots 同下标的每组记录
  final List<ExerciseLog> logs;

  /// 当前动作下标
  final int cur;

  /// 组间休息结束的绝对时间（null = 不在休息）；恢复时已过期则丢弃
  final DateTime? restEnd;
  final int restTotal;

  int get doneSets => logs.fold(0, (s, l) => s + l.doneSets.length);

  Map<String, dynamic> toJson() => {
    'start': start.toIso8601String(),
    'session': session.toJson(),
    'items': [
      for (var i = 0; i < slots.length; i++) {'slot': slots[i].toJson(), 'log': logs[i].toJson()},
    ],
    'cur': cur,
    if (restEnd != null) 'restEnd': restEnd!.toIso8601String(),
    'restTotal': restTotal,
  };

  /// 解析失败 / 动作全被移除时返回 null（当作没有存档）
  static SessionDraft? fromJson(Map<String, dynamic> m) {
    try {
      final slots = <PlanSlot>[];
      final logs = <ExerciseLog>[];
      for (final e in m['items'] as List) {
        final item = e as Map<String, dynamic>;
        final slot = PlanSlot.fromJson(item['slot'] as Map<String, dynamic>);
        if (slot == null) continue; // 动作已下架：连同它的记录一起丢弃，保持对齐
        slots.add(slot);
        logs.add(ExerciseLog.fromJson(item['log'] as Map<String, dynamic>));
      }
      if (slots.isEmpty) return null;
      final restRaw = m['restEnd'] as String?;
      return SessionDraft(
        start: DateTime.parse(m['start'] as String),
        session: WorkoutSession.fromJson(m['session'] as Map<String, dynamic>),
        slots: slots,
        logs: logs,
        cur: (m['cur'] as int? ?? 0).clamp(0, slots.length - 1),
        restEnd: restRaw == null ? null : DateTime.tryParse(restRaw),
        restTotal: m['restTotal'] as int? ?? 0,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 分化方式
enum SplitType {
  auto('智能推荐', '根据每周天数和经验自动选择'),
  fullBody('全身训练', '每次练全身，A/B 两套交替。适合每周 2~3 练'),
  upperLower('上下肢分化', '上肢、下肢轮流练。适合每周 4 练'),
  bro3('三分化 · 胸/背/腿', '胸+三头、背+二头、腿+肩，三天一轮。网上最常见的三分化'),
  ppl('三分化 · 推/拉/腿', '推（胸肩三头）、拉（背二头）、腿，三天一轮'),
  fiveDay('五分化', '胸、背、腿、肩、手臂各练一天。适合有基础、每周 5 练');

  const SplitType(this.label, this.desc);
  final String label;
  final String desc;
}

/// 智能推荐时实际使用的分化
SplitType resolveSplit(SplitType split, Experience exp, int daysPerWeek) {
  if (split != SplitType.auto) return split;
  if (daysPerWeek <= 3) return SplitType.fullBody;
  if (daysPerWeek == 4 || exp == Experience.beginner) return SplitType.upperLower;
  return SplitType.ppl;
}

/// 按目标和经验给一个动作安排组数、次数和休息时间
PlanSlot defaultSlot(String id, Goal goal, Experience exp) {
  final beginner = exp == Experience.beginner;
  final trained = exp == Experience.trained;
  final ex = kGymById[id]!;
  if (ex.timed) {
    return PlanSlot(
      exerciseId: id,
      sets: 3,
      repsLow: beginner ? 20 : 30,
      repsHigh: beginner ? 40 : 60,
      restSeconds: 45,
    );
  }
  if (ex.isBodyweight) {
    final hi = id == 'crunch' ? 20 : 12;
    return PlanSlot(exerciseId: id, sets: 3, repsLow: hi ~/ 2, repsHigh: hi, restSeconds: 60);
  }
  final c = ex.compound;
  final sets = c && trained ? 4 : 3;
  return switch (goal) {
    Goal.muscle => PlanSlot(
      exerciseId: id,
      sets: sets,
      repsLow: c ? 8 : 10,
      repsHigh: c ? 12 : 15,
      restSeconds: c ? 120 : 75,
    ),
    Goal.fatLoss => PlanSlot(exerciseId: id, sets: sets, repsLow: c ? 10 : 12, repsHigh: 15, restSeconds: c ? 75 : 45),
    Goal.strength => PlanSlot(
      exerciseId: id,
      sets: c ? (beginner ? 3 : 5) : 3,
      repsLow: c ? 5 : 8,
      repsHigh: c ? 8 : 12,
      restSeconds: c ? 180 : 90,
    ),
  };
}

typedef _T = List<String>;

/// 根据目标、经验、每周天数和分化方式生成计划
Program buildProgram(Goal goal, Experience exp, int daysPerWeek, [SplitType split = SplitType.auto]) {
  final beginner = exp == Experience.beginner;
  final trained = exp == Experience.trained;
  final pull = trained ? 'pullup' : 'lat_pulldown';

  final cardio = goal == Goal.fatLoss ? '最后做 15 分钟有氧：跑步机坡度快走（坡度 8~12，速度 5~6）' : null;
  WorkoutSession s(String name, String focus, _T ids) => WorkoutSession(
    name: name,
    focus: focus,
    slots: ids.map((id) => defaultSlot(id, goal, exp)).toList(),
    cardio: cardio,
  );

  final chosen = resolveSplit(split, exp, daysPerWeek);
  final newbie = beginner ? '新手版以器械和哑铃为主，动作更容易学，也更安全。' : '';

  // 新手：器械和哑铃为主，动作简单、安全，先建立动作模式
  switch (chosen) {
    case SplitType.auto:
    case SplitType.fullBody:
      return Program(
        name: '全身训练 A/B',
        desc: '每次练全身，A、B 两套交替进行。每周 $daysPerWeek 次，练一天休一天，最适合入门。',
        sessions: beginner
            ? [
                s('全身 A', '腿 · 胸 · 背 · 肩', ['leg_press', 'chest_press', 'lat_pulldown', 'db_press', 'plank']),
                s('全身 B', '腿 · 胸 · 背 · 核心', ['goblet_squat', 'db_bench', 'seated_row', 'leg_curl', 'crunch']),
              ]
            : [
                s('全身 A', '腿 · 胸 · 背 · 肩', ['squat', 'bench_press', 'barbell_row', 'db_press', 'plank']),
                s('全身 B', '臀腿 · 胸 · 背', ['rdl', 'incline_db', pull, 'lunge_db', 'crunch']),
              ],
      );
    case SplitType.upperLower:
      return Program(
        name: '上下肢分化',
        desc:
            '上肢、下肢轮流练，每个部位每周练 2 次。${beginner && daysPerWeek > 4 && split == SplitType.auto ? '新手先从每周 4 练开始，比练太多更容易坚持。' : ''}',
        sessions: beginner
            ? [
                s('上肢 A', '胸 · 背 · 肩 · 手臂', [
                  'chest_press',
                  'lat_pulldown',
                  'db_press',
                  'seated_row',
                  'db_curl',
                  'pushdown',
                ]),
                s('下肢 A', '大腿 · 臀 · 小腿', ['leg_press', 'goblet_squat', 'leg_curl', 'calf_raise', 'plank']),
                s('上肢 B', '胸 · 背 · 肩 · 手臂', [
                  'db_bench',
                  'seated_row',
                  'lateral_raise',
                  'lat_pulldown',
                  'pushdown',
                  'db_curl',
                ]),
                s('下肢 B', '臀 · 大腿 · 核心', ['goblet_squat', 'leg_extension', 'hip_thrust', 'leg_curl', 'crunch']),
              ]
            : [
                s('上肢 A', '胸 · 背 · 肩 · 手臂', [
                  'bench_press',
                  'barbell_row',
                  'db_press',
                  'lat_pulldown',
                  'db_curl',
                  'pushdown',
                ]),
                s('下肢 A', '大腿 · 臀 · 小腿', ['squat', 'leg_curl', 'leg_extension', 'calf_raise', 'plank']),
                s('上肢 B', '胸 · 背 · 肩 · 手臂', ['incline_db', 'db_row', 'lateral_raise', pull, 'pushdown', 'db_curl']),
                s('下肢 B', '臀 · 大腿后侧 · 核心', ['rdl', 'leg_press', 'lunge_db', 'hip_thrust', 'crunch']),
              ],
      );
    case SplitType.bro3:
      return Program(
        name: '三分化 · 胸/背/腿',
        desc: '胸+三头、背+二头、腿+肩三天一轮，每周 $daysPerWeek 练。$newbie',
        sessions: beginner
            ? [
                s('胸 + 三头', '胸 · 三头', ['chest_press', 'db_bench', 'cable_fly', 'pushdown', 'overhead_ext']),
                s('背 + 二头', '背 · 二头', ['lat_pulldown', 'seated_row', 'db_row', 'db_curl', 'hammer_curl']),
                s('腿 + 肩', '大腿 · 臀 · 肩', [
                  'leg_press',
                  'leg_curl',
                  'leg_extension',
                  'db_press',
                  'lateral_raise',
                  'plank',
                ]),
              ]
            : [
                s('胸 + 三头', '胸 · 三头', [
                  'bench_press',
                  'incline_db',
                  'cable_fly',
                  if (trained) 'dips',
                  'pushdown',
                  'overhead_ext',
                ]),
                s('背 + 二头', '背 · 二头', [pull, 'barbell_row', 'seated_row', 'face_pull', 'db_curl', 'hammer_curl']),
                s('腿 + 肩', '大腿 · 臀 · 肩', ['squat', 'rdl', 'leg_press', 'db_press', 'lateral_raise', 'calf_raise']),
              ],
      );
    case SplitType.ppl:
      return Program(
        name: '三分化 · 推/拉/腿',
        desc: '推（胸肩三头）、拉（背二头）、腿三天一轮，每周 $daysPerWeek 练。$newbie',
        sessions: beginner
            ? [
                s('推', '胸 · 肩 · 三头', ['chest_press', 'incline_db', 'db_press', 'lateral_raise', 'pushdown']),
                s('拉', '背 · 二头', ['lat_pulldown', 'seated_row', 'db_row', 'face_pull', 'db_curl']),
                s('腿', '大腿 · 臀 · 小腿 · 核心', [
                  'leg_press',
                  'goblet_squat',
                  'leg_curl',
                  'leg_extension',
                  'calf_raise',
                  'plank',
                ]),
              ]
            : [
                s('推', '胸 · 肩 · 三头', [
                  'bench_press',
                  'incline_db',
                  'db_press',
                  'lateral_raise',
                  'pushdown',
                  'overhead_ext',
                ]),
                s('拉', '背 · 二头', [pull, 'barbell_row', 'seated_row', 'face_pull', 'db_curl', 'hammer_curl']),
                s('腿', '大腿 · 臀 · 小腿 · 核心', ['squat', 'rdl', 'leg_press', 'leg_curl', 'calf_raise', 'plank']),
              ],
      );
    case SplitType.fiveDay:
      return Program(
        name: '五分化',
        desc: '胸、背、腿、肩、手臂各练一天，每个部位每周练 1 次、练得更透。每周 $daysPerWeek 练。$newbie',
        sessions: [
          s('胸', '胸 · 三头', [
            beginner ? 'chest_press' : 'bench_press',
            'incline_db',
            beginner ? 'db_bench' : 'dips',
            'cable_fly',
          ]),
          s('背', '背 · 二头', [
            beginner ? 'lat_pulldown' : pull,
            beginner ? 'seated_row' : 'barbell_row',
            beginner ? 'db_row' : 'seated_row',
            'face_pull',
          ]),
          s('腿', '大腿 · 臀 · 小腿', [
            beginner ? 'leg_press' : 'squat',
            beginner ? 'goblet_squat' : 'rdl',
            'leg_curl',
            'leg_extension',
            'calf_raise',
          ]),
          s('肩', '肩 · 核心', ['db_press', 'lateral_raise', 'face_pull', 'plank', 'crunch']),
          s('手臂', '二头 · 三头', ['db_curl', 'pushdown', 'hammer_curl', 'overhead_ext']),
        ],
      );
  }
}

/// 器械被占用时换成同部位的另一个动作；计时 ↔ 计次动作需要换一套次数
PlanSlot swapSlot(PlanSlot s, GymExercise to) {
  if (s.exercise.timed == to.timed) return s.copyWith(exerciseId: to.id);
  return to.timed
      ? PlanSlot(exerciseId: to.id, sets: s.sets, repsLow: 30, repsHigh: 60, restSeconds: 45)
      : PlanSlot(exerciseId: to.id, sets: s.sets, repsLow: 10, repsHigh: 20, restSeconds: 60);
}

// ═══════════════════════ 自动加重教练 ═══════════════════════

enum Trend { start, up, keep, down }

class Suggestion {
  const Suggestion({required this.kg, required this.reps, required this.reason, required this.trend});

  final double kg;
  final int reps;
  final String reason;
  final Trend trend;
}

double _round(double kg, Equip e) {
  if (e == Equip.bodyweight) return 0;
  final inc = e.increment;
  return math.max(e.minKg, (kg / inc).round() * inc);
}

String fmtKg(double kg) => kg == kg.roundToDouble() ? kg.toStringAsFixed(0) : kg.toStringAsFixed(1);

/// 根据历史表现给出本次建议的重量和次数
Suggestion suggest({
  required PlanSlot slot,
  required List<(DateTime, ExerciseLog)> history,
  required double bodyweight,
  required Experience exp,
  required PushupLevel pushup,
}) {
  final ex = slot.exercise;
  final e = ex.equip;
  final unit = ex.unit;

  if (history.isEmpty) {
    if (ex.isBodyweight) {
      return Suggestion(
        kg: 0,
        reps: slot.repsLow,
        trend: Trend.start,
        reason: '第一次练：先做 ${slot.repsLow} $unit，动作标准最重要。做完告诉我感觉，下次我来调整。',
      );
    }
    final expF = switch (exp) {
      Experience.beginner => 0.75,
      Experience.novice => 1.0,
      Experience.trained => 1.25,
    };
    final kg = _round(bodyweight * ex.startRatio * expF * pushup.factor, e);
    return Suggestion(
      kg: kg,
      reps: slot.repsLow,
      trend: Trend.start,
      reason: '第一次练：从 ${fmtKg(kg)}kg${ex.weightNote} 开始，先把动作练标准。太轻太重都没关系，做完点"感觉"，下次自动调整。',
    );
  }

  final last = history.first.$2;
  final done = last.doneSets;
  final lastKg = last.topKg;

  // 停练两周以上：先退一点，找回感觉
  final gapDays = DateTime.now().difference(history.first.$1).inDays;
  if (gapDays >= 14) {
    final kg = ex.isBodyweight ? 0.0 : _round(lastKg * 0.85, e);
    return Suggestion(
      kg: kg,
      reps: slot.repsLow,
      trend: Trend.down,
      reason:
          '$gapDays 天没练这个动作了，${ex.isBodyweight ? '先做 ${slot.repsLow} ${ex.unit}' : '先用 ${fmtKg(kg)}kg'}找回感觉，很快就能回到之前的水平。',
    );
  }
  final repsText = done.map((s) => s.reps).join('/');
  final allTop = done.length >= last.sets.length && done.every((s) => s.reps >= last.repsHigh);
  bool failed(ExerciseLog l) => l.doneSets.length < l.sets.length || l.doneSets.any((s) => s.reps < l.repsLow);
  final anyFail = failed(last);
  final inc = e.increment;

  // 自重 / 计时动作：按次数（秒数）进步
  if (ex.isBodyweight) {
    final best = last.bestReps;
    if (allTop || last.feel == Feel.easy) {
      final step = ex.timed ? 5 : 1;
      return Suggestion(
        kg: 0,
        reps: math.min(best + step, slot.repsHigh + (ex.timed ? 30 : 10)),
        trend: Trend.up,
        reason: '上次做到 $repsText $unit，状态不错，今天每组多做一点！',
      );
    }
    return Suggestion(
      kg: 0,
      reps: math.max(slot.repsLow, best),
      trend: Trend.keep,
      reason: '上次 $repsText $unit，今天争取每组追平最好的一组。',
    );
  }

  // 连续两次没完成 → 减载
  if (history.length >= 2 && anyFail && failed(history[1].$2) && last.feel != Feel.easy) {
    final kg = _round(lastKg * 0.9, e);
    return Suggestion(
      kg: kg,
      reps: slot.repsLow,
      trend: Trend.down,
      reason: '连续两次没完成目标，退到 ${fmtKg(kg)}kg 调整一下，下次更容易突破。这是正常的训练节奏。',
    );
  }
  if (last.feel == Feel.hard && anyFail) {
    final kg = _round(lastKg - inc, e);
    return Suggestion(
      kg: kg,
      reps: slot.repsLow,
      trend: Trend.down,
      reason: '上次 ${fmtKg(lastKg)}kg 偏重（$repsText），降到 ${fmtKg(kg)}kg，先把动作做标准。',
    );
  }
  if (last.feel == Feel.easy || (allTop && last.feel != Feel.hard)) {
    final kg = _round(lastKg + inc, e);
    final why = last.feel == Feel.easy ? '上次感觉太轻' : '上次每组都做满 ${last.repsHigh} $unit';
    return Suggestion(
      kg: kg,
      reps: slot.repsLow,
      trend: Trend.up,
      reason: '$why，今天加到 ${fmtKg(kg)}kg，每组 ${slot.repsLow} $unit起！',
    );
  }
  final target = math.min(slot.repsHigh, last.bestReps + 1);
  return Suggestion(
    kg: lastKg,
    reps: math.max(slot.repsLow, target),
    trend: Trend.keep,
    reason: last.feel == Feel.hard
        ? '上次有点吃力（$repsText），保持 ${fmtKg(lastKg)}kg，把每一次做标准。'
        : '保持 ${fmtKg(lastKg)}kg，上次 $repsText，今天争取多做 1~2 $unit。每组做满 ${slot.repsHigh} $unit就加重。',
  );
}

// ═══════════════════════ 肌肉恢复 ═══════════════════════

/// 每个肌群的恢复度 0~1。最近的训练按组数累积疲劳，随时间线性恢复。
Map<Muscle, double> computeRecovery(List<WorkoutRecord> gym, DateTime now) {
  final fatigue = {for (final m in Muscle.values) m: 0.0};
  for (final r in gym) {
    final hours = now.difference(r.date).inMinutes / 60;
    if (hours > 96) continue;
    for (final l in r.logs ?? const <ExerciseLog>[]) {
      final ex = kGymById[l.exerciseId];
      if (ex == null) continue;
      final n = l.doneSets.length.toDouble();
      for (final m in ex.primary) {
        fatigue[m] = fatigue[m]! + n * math.max(0, 1 - hours / m.recoveryHours);
      }
      for (final m in ex.secondary) {
        fatigue[m] = fatigue[m]! + 0.5 * n * math.max(0, 1 - hours / m.recoveryHours);
      }
    }
  }
  return {for (final m in Muscle.values) m: (1 - fatigue[m]! / 6).clamp(0.0, 1.0)};
}

/// 训练日的平均恢复度（只看主要肌群）
double sessionReadiness(WorkoutSession s, Map<Muscle, double> rec) {
  final ms = s.muscles.take(3).toList();
  if (ms.isEmpty) return 1;
  return ms.map((m) => rec[m]!).reduce((a, b) => a + b) / ms.length;
}

Color recoveryColor(double v) => v >= 0.85
    ? const Color(0xFF2EB872)
    : v >= 0.5
    ? const Color(0xFFF5A623)
    : const Color(0xFFE5484D);

// ═══════════════════════ 等级 & 经验 ═══════════════════════

int xpOf(WorkoutRecord r) {
  if (r.isGym) return 50 + 10 * r.doneSets + 30 * r.prs.length;
  if (r.isManual) return math.min(60, r.minutes);
  return 30 + 2 * r.minutes;
}

int computeXp(List<WorkoutRecord> records) {
  final days = records.map((r) => DateTime(r.date.year, r.date.month, r.date.day)).toSet().length;
  return records.fold<int>(0, (s, r) => s + xpOf(r)) + 20 * days;
}

class Level {
  const Level(this.level, this.title, this.floor, this.ceil);

  final int level;
  final String title;
  final int floor;
  final int? ceil;

  double progress(int xp) => ceil == null ? 1 : ((xp - floor) / (ceil! - floor)).clamp(0.0, 1.0);
}

const _levelXp = [0, 200, 600, 1200, 2000, 3200, 4800, 7000, 10000, 15000];
const _levelTitles = ['健身萌新', '铁馆新人', '动作学徒', '渐入佳境', '汗水行者', '力量进阶', '自律达人', '钢铁战士', '健身大师', '传奇'];

Level levelFor(int xp) {
  var i = 0;
  while (i + 1 < _levelXp.length && xp >= _levelXp[i + 1]) {
    i++;
  }
  return Level(i + 1, _levelTitles[i], _levelXp[i], i + 1 < _levelXp.length ? _levelXp[i + 1] : null);
}

// ═══════════════════════ 成就 ═══════════════════════

class Achievement {
  const Achievement(this.id, this.title, this.desc, this.icon, this.target, this.measure);

  final String id;
  final String title;
  final String desc;
  final IconData icon;
  final int target;
  final int Function(List<WorkoutRecord> r) measure;

  bool unlocked(List<WorkoutRecord> r) => measure(r) >= target;
}

/// 历史最长连续打卡天数
int longestStreak(List<WorkoutRecord> records) {
  // 用 UTC 日期计算相差天数，避免夏令时切换当天不是 24 小时
  final days = records.map((r) => DateTime.utc(r.date.year, r.date.month, r.date.day)).toSet().toList()..sort();
  var best = 0, cur = 0;
  DateTime? prev;
  for (final d in days) {
    cur = prev != null && d.difference(prev).inDays == 1 ? cur + 1 : 1;
    best = math.max(best, cur);
    prev = d;
  }
  return best;
}

int _gymCount(List<WorkoutRecord> r) => r.where((e) => e.isGym).length;
int _prCount(List<WorkoutRecord> r) => r.fold(0, (s, e) => s + e.prs.length);
int _sets(List<WorkoutRecord> r) => r.fold(0, (s, e) => s + e.doneSets);
int _variety(List<WorkoutRecord> r) => {
  for (final e in r)
    for (final l in e.logs ?? const <ExerciseLog>[]) l.exerciseId,
}.length;
int _recoveryDays(List<WorkoutRecord> r) => r.where((e) => kPlanById[e.kind]?.category == PlanCategory.stretch).length;

final List<Achievement> kAchievements = [
  Achievement('first', '第一次撸铁', '完成第一次健身房训练', Icons.flag, 1, _gymCount),
  Achievement('streak3', '三天不断', '连续打卡 3 天', Icons.local_fire_department, 3, longestStreak),
  Achievement('streak7', '一周全勤', '连续打卡 7 天', Icons.whatshot, 7, longestStreak),
  Achievement('streak30', '习惯养成', '连续打卡 30 天', Icons.military_tech, 30, longestStreak),
  Achievement('pr1', '破纪录', '刷新一次个人最佳', Icons.trending_up, 1, _prCount),
  Achievement('pr10', '越来越强', '累计刷新 10 次个人最佳', Icons.rocket_launch, 10, _prCount),
  Achievement('gym10', '常客', '完成 10 次健身房训练', Icons.fitness_center, 10, _gymCount),
  Achievement('sets100', '百组达成', '累计完成 100 组', Icons.done_all, 100, _sets),
  Achievement('variety', '动作收藏家', '练过 10 种不同的动作', Icons.category, 10, _variety),
  Achievement(
    'ton',
    '十吨俱乐部',
    '累计训练容量 10 吨',
    Icons.scale,
    10000,
    (r) => r.fold<double>(0, (s, e) => s + e.volume).round(),
  ),
  Achievement('recover', '会休息才会进步', '完成 3 次恢复日拉伸', Icons.spa, 3, _recoveryDays),
  Achievement('early', '早起的鸟儿', '早上 8 点前完成一次训练', Icons.wb_twilight, 1, (r) => r.where((e) => e.date.hour < 8).length),
];
