import 'package:flutter/material.dart';

/// 肌群（recoveryHours：完全恢复所需小时数）
enum Muscle {
  chest('胸', 48),
  back('背', 72),
  shoulders('肩', 48),
  biceps('二头', 36),
  triceps('三头', 36),
  core('核心', 36),
  glutes('臀', 72),
  quads('大腿前', 72),
  hamstrings('大腿后', 72),
  calves('小腿', 36);

  const Muscle(this.label, this.recoveryHours);
  final String label;
  final int recoveryHours;
}

/// 器械类型（increment：每次加重的幅度 kg，minKg：最小可用重量）
enum Equip {
  barbell('杠铃', 2.5, 20),
  dumbbell('哑铃', 2, 2),
  machine('器械', 5, 5),
  cable('绳索', 2.5, 2.5),
  bodyweight('自重', 0, 0);

  const Equip(this.label, this.increment, this.minKg);
  final String label;
  final double increment;
  final double minKg;
}

enum Goal {
  muscle('增肌', '增加肌肉、改善体型', Icons.fitness_center),
  fatLoss('减脂塑形', '降低体脂、线条更紧致', Icons.local_fire_department),
  strength('提升力量', '大重量、更强壮', Icons.bolt);

  const Goal(this.label, this.desc, this.icon);
  final String label;
  final String desc;
  final IconData icon;
}

enum Experience {
  beginner('完全新手', '没系统练过，或刚办卡'),
  novice('有点基础', '断断续续练过几个月'),
  trained('有经验', '规律训练半年以上');

  const Experience(this.label, this.desc);
  final String label;
  final String desc;
}

/// 俯卧撑能力：用来估算起始重量（不问性别，更准也更友好）
enum PushupLevel {
  none('一个都做不了', 0.55),
  some('能做 1~10 个', 0.8),
  many('能做 10 个以上', 1.05);

  const PushupLevel(this.label, this.factor);
  final String label;
  final double factor;
}

// ———————————————— 骨架动画 ————————————————

/// 关节
enum J { ankle, knee, hip, neck, head, elbow, wrist, ankleF, kneeF, elbowF, wristF, toe }

/// 动画根节点：哪个关节固定不动
enum Root { feet, hip, hands }

/// 一个关键帧：各肢段的绝对角度（度，数学坐标：0 = 向右/前，90 = 向上）。
/// 侧视图人物面朝右。腿和躯干的方向是"远端 → 近端"（脚踝→膝→髋→颈），
/// 手臂是"近端 → 远端"（肩→肘→腕）。F 结尾为远侧肢体，null 表示与近侧相同。
class Pose {
  const Pose({
    this.shin = 90,
    this.thigh = 90,
    this.torso = 90,
    this.arm = 270,
    this.fore = 270,
    this.shinF,
    this.thighF,
    this.armF,
    this.foreF,
    this.lift = 0,
    this.armLen = 1,
  });

  final double shin, thigh, torso, arm, fore;
  final double? shinF, thighF, armF, foreF;

  /// 根节点抬高（提踵、脚尖着地）
  final double lift;

  /// 大臂投影长度系数：手肘在水平面内前后移动（推胸、划船、下拉）时，
  /// 侧面看到的大臂会变短甚至反向，用 1 → -1 表示"从前方经过肩膀到后方"
  final double armLen;

  static Pose lerp(Pose a, Pose b, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return Pose(
      shin: l(a.shin, b.shin),
      thigh: l(a.thigh, b.thigh),
      torso: l(a.torso, b.torso),
      arm: l(a.arm, b.arm),
      fore: l(a.fore, b.fore),
      shinF: l(a.shinF ?? a.shin, b.shinF ?? b.shin),
      thighF: l(a.thighF ?? a.thigh, b.thighF ?? b.thigh),
      armF: l(a.armF ?? a.arm, b.armF ?? b.arm),
      foreF: l(a.foreF ?? a.fore, b.foreF ?? b.fore),
      lift: l(a.lift, b.lift),
      armLen: l(a.armLen, b.armLen),
    );
  }
}

enum PropKind {
  /// 杠铃片（侧视图看到的圆盘），挂在关节上
  plate,

  /// 哑铃，挂在关节上
  dumbbell,

  /// 把手（绳索/器械），挂在关节上
  handle,

  /// 滚筒垫（腿屈伸/腿弯举），挂在关节上
  roller,

  /// 绳索：从关节连到固定点
  cable,

  /// 平台/踏板：挂在关节上，带角度
  platform,

  /// 固定的垫子/凳面（粗线段）
  pad,

  /// 固定的长凳（矩形）
  bench,

  /// 固定的单杠
  bar,
}

class Prop {
  const Prop.plate(this.joint) : kind = PropKind.plate, a = null, b = null, angle = 0;
  const Prop.dumbbell(this.joint) : kind = PropKind.dumbbell, a = null, b = null, angle = 0;
  const Prop.handle(this.joint) : kind = PropKind.handle, a = null, b = null, angle = 0;
  const Prop.roller(this.joint) : kind = PropKind.roller, a = null, b = null, angle = 0;
  const Prop.cable(this.joint, Offset anchor) : kind = PropKind.cable, a = anchor, b = null, angle = 0;
  const Prop.platform(this.joint, this.angle) : kind = PropKind.platform, a = null, b = null;
  const Prop.pad(Offset from, Offset to) : kind = PropKind.pad, joint = null, a = from, b = to, angle = 0;

  /// 长凳：a = 左上角，b = 右下角（y 向上）
  const Prop.bench(Offset topLeft, Offset bottomRight)
    : kind = PropKind.bench,
      joint = null,
      a = topLeft,
      b = bottomRight,
      angle = 0;
  const Prop.bar(Offset at) : kind = PropKind.bar, joint = null, a = at, b = null, angle = 0;

  final PropKind kind;
  final J? joint;
  final Offset? a;
  final Offset? b;
  final double angle;
}

class ExerciseAnim {
  const ExerciseAnim({
    required this.a,
    required this.b,
    this.root = Root.feet,
    this.props = const [],
    this.front = false,
    this.floor = true,
    this.toB = '',
    this.toA = '',
  });

  /// 起始姿势 / 动作终点
  final Pose a, b;
  final Root root;
  final List<Prop> props;

  /// 正面视角（侧平举、推举这类侧面看不清的动作）
  final bool front;
  final bool floor;

  /// 从 A 到 B、从 B 回到 A 时显示的提示（动作 + 呼吸）
  final String toB, toA;
}

/// 常见错误
class Mistake {
  const Mistake(this.wrong, this.fix);
  final String wrong;
  final String fix;
}

/// 健身房动作
class GymExercise {
  const GymExercise({
    required this.id,
    required this.name,
    required this.equip,
    required this.primary,
    this.secondary = const [],
    required this.steps,
    required this.mistakes,
    required this.cue,
    required this.anim,
    this.compound = false,
    this.startRatio = 0,
    this.timed = false,
    this.searchKeyword,
  });

  final String id;
  final String name;
  final Equip equip;
  final List<Muscle> primary;
  final List<Muscle> secondary;
  final List<String> steps;
  final List<Mistake> mistakes;

  /// 一句话核心要点（训练时显示）
  final String cue;
  final ExerciseAnim anim;

  /// 复合动作（多关节）：组间休息更长
  final bool compound;

  /// 起始重量 ≈ 体重 × startRatio（哑铃为单只重量）
  final double startRatio;

  /// 计时动作（reps 表示秒数）
  final bool timed;
  final String? searchKeyword;

  bool get isBodyweight => equip == Equip.bodyweight;
  String get unit => timed ? '秒' : '次';
  String get weightNote => equip == Equip.dumbbell ? '（单只）' : '';
  String get videoKeyword => searchKeyword ?? '$name 标准动作 教学';
}

// ———————————————— 训练记录 ————————————————

class SetLog {
  SetLog({required this.kg, required this.reps, this.done = false});

  double kg;
  int reps;
  bool done;

  /// Epley 公式估算 1RM
  double get e1rm => kg <= 0 ? 0 : kg * (1 + reps / 30);

  Map<String, dynamic> toJson() => {'kg': kg, 'r': reps, 'd': done};

  factory SetLog.fromJson(Map<String, dynamic> j) =>
      SetLog(kg: (j['kg'] as num).toDouble(), reps: j['r'] as int, done: j['d'] as bool? ?? true);
}

enum Feel {
  easy('太轻'),
  ok('刚好'),
  hard('太重');

  const Feel(this.label);
  final String label;
}

class ExerciseLog {
  ExerciseLog({required this.exerciseId, required this.sets, this.feel, this.repsLow = 8, this.repsHigh = 12});

  final String exerciseId;
  final List<SetLog> sets;
  Feel? feel;
  final int repsLow;
  final int repsHigh;

  List<SetLog> get doneSets => sets.where((s) => s.done).toList();

  double get volume => doneSets.fold(0.0, (s, e) => s + e.kg * e.reps);

  double get bestE1rm => doneSets.fold(0.0, (m, e) => e.e1rm > m ? e.e1rm : m);

  double get topKg => doneSets.fold(0.0, (m, e) => e.kg > m ? e.kg : m);

  int get bestReps => doneSets.fold(0, (m, e) => e.reps > m ? e.reps : m);

  Map<String, dynamic> toJson() => {
    'id': exerciseId,
    's': sets.map((e) => e.toJson()).toList(),
    if (feel != null) 'f': feel!.index,
    'lo': repsLow,
    'hi': repsHigh,
  };

  factory ExerciseLog.fromJson(Map<String, dynamic> j) => ExerciseLog(
    exerciseId: j['id'] as String,
    sets: (j['s'] as List).map((e) => SetLog.fromJson(e as Map<String, dynamic>)).toList(),
    feel: j['f'] == null ? null : Feel.values[j['f'] as int],
    repsLow: j['lo'] as int? ?? 8,
    repsHigh: j['hi'] as int? ?? 12,
  );
}
