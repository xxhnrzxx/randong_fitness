import 'package:flutter/material.dart';

import 'gym_models.dart';

/// 训练分类
enum PlanCategory {
  burn('燃脂', Icons.local_fire_department),
  strength('力量', Icons.fitness_center),
  core('核心', Icons.adjust),
  stretch('拉伸', Icons.self_improvement);

  const PlanCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// 单个动作
class Exercise {
  const Exercise({required this.id, required this.name, required this.icon, required this.target, required this.tips});

  final String id;
  final String name;
  final IconData icon;

  /// 目标部位
  final String target;

  /// 动作要点
  final List<String> tips;
}

/// 计划中的一步：计时（seconds）或计次（reps）二选一
class PlanStep {
  const PlanStep.timed(this.exerciseId, int this.seconds) : reps = null;
  const PlanStep.reps(this.exerciseId, int this.reps) : seconds = null;

  final String exerciseId;
  final int? seconds;
  final int? reps;

  bool get isTimed => seconds != null;

  /// 用于估算时长：计次动作按每次 3 秒估算
  int get estimatedSeconds => seconds ?? (reps! * 3);

  String get amountLabel => isTimed ? '$seconds 秒' : '× $reps';
}

/// 训练计划
class WorkoutPlan {
  const WorkoutPlan({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.description,
    required this.category,
    required this.level,
    required this.colors,
    required this.met,
    required this.restSeconds,
    required this.steps,
  });

  final String id;
  final String name;
  final String subtitle;
  final String description;
  final PlanCategory category;

  /// 1 入门 / 2 中级 / 3 进阶
  final int level;
  final List<Color> colors;

  /// 代谢当量，用于估算热量
  final double met;
  final int restSeconds;
  final List<PlanStep> steps;

  String get levelLabel => const ['入门', '中级', '进阶'][level - 1];

  int get estimatedSeconds {
    final work = steps.fold<int>(0, (s, e) => s + e.estimatedSeconds);
    return work + restSeconds * (steps.length - 1);
  }

  int get estimatedMinutes => (estimatedSeconds / 60).round().clamp(1, 999);

  int estimatedKcal(double weightKg) => calcKcal(met: met, weightKg: weightKg, seconds: estimatedSeconds);

  LinearGradient get gradient => LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight);
}

/// 热量估算：kcal = MET × 体重(kg) × 小时
int calcKcal({required double met, required double weightKg, required int seconds}) {
  return (met * weightKg * seconds / 3600).round();
}

/// 一条训练记录
class WorkoutRecord {
  WorkoutRecord({
    required this.id,
    required this.date,
    required this.title,
    required this.kind,
    required this.durationSeconds,
    required this.kcal,
    this.exercises = 0,
    this.logs,
    this.prs = const [],
    this.sessionName,
  });

  final String id;
  final DateTime date;
  final String title;

  /// 计划 id，或手动记录的活动类型 key（manual:xxx）
  final String kind;
  final int durationSeconds;
  final int kcal;
  final int exercises;

  /// 健身房训练的逐组记录（居家跟练 / 手动记录为 null）
  final List<ExerciseLog>? logs;

  /// 本次刷新个人最佳的动作 id
  final List<String> prs;

  /// 健身房训练日名称，如"推"、"上肢 A"
  final String? sessionName;

  bool get isManual => kind.startsWith('manual:');

  bool get isGym => kind == 'gym';

  int get doneSets => logs?.fold<int>(0, (s, l) => s + l.doneSets.length) ?? 0;

  double get volume => logs?.fold<double>(0, (s, l) => s + l.volume) ?? 0;

  int get minutes => (durationSeconds / 60).round();

  Map<String, dynamic> toJson() => {
    'id': id,
    'date': date.toIso8601String(),
    'title': title,
    'kind': kind,
    'dur': durationSeconds,
    'kcal': kcal,
    'ex': exercises,
    if (logs != null) 'logs': logs!.map((e) => e.toJson()).toList(),
    if (prs.isNotEmpty) 'prs': prs,
    if (sessionName != null) 'sn': sessionName,
  };

  factory WorkoutRecord.fromJson(Map<String, dynamic> j) => WorkoutRecord(
    id: j['id'] as String,
    date: DateTime.parse(j['date'] as String),
    title: j['title'] as String,
    kind: j['kind'] as String,
    durationSeconds: j['dur'] as int,
    kcal: j['kcal'] as int,
    exercises: (j['ex'] as int?) ?? 0,
    logs: (j['logs'] as List?)?.map((e) => ExerciseLog.fromJson(e as Map<String, dynamic>)).toList(),
    prs: (j['prs'] as List?)?.cast<String>() ?? const [],
    sessionName: j['sn'] as String?,
  );
}

/// 体重记录
class WeightEntry {
  WeightEntry(this.date, this.kg);

  final DateTime date;
  final double kg;

  Map<String, dynamic> toJson() => {'date': date.toIso8601String(), 'kg': kg};

  factory WeightEntry.fromJson(Map<String, dynamic> j) =>
      WeightEntry(DateTime.parse(j['date'] as String), (j['kg'] as num).toDouble());
}

/// 手动记录的运动类型
class ActivityType {
  const ActivityType(this.key, this.name, this.icon, this.met);

  final String key;
  final String name;
  final IconData icon;
  final double met;
}
