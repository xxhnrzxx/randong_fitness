import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coach.dart';
import 'gym_data.dart';
import 'gym_models.dart';
import 'models.dart';
import 'sound.dart';

/// 日期工具
DateTime dayOf(DateTime d) => DateTime(d.year, d.month, d.day);

DateTime startOfWeek(DateTime d) => DateTime(d.year, d.month, d.day - (d.weekday - 1));

/// 按日历日加减（不受夏令时影响）
DateTime addDays(DateTime d, int n) => DateTime(d.year, d.month, d.day + n);

bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

const List<String> kWeekdayShort = ['一', '二', '三', '四', '五', '六', '日'];

String formatDateCn(DateTime d) => '${d.month}月${d.day}日 星期${kWeekdayShort[d.weekday - 1]}';

String formatDuration(int seconds) {
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}

String formatMinutes(int seconds) {
  final m = (seconds / 60).round();
  if (m < 60) return '$m 分钟';
  return '${m ~/ 60} 小时 ${m % 60} 分';
}

/// 全局状态 + 本地持久化
class AppStore extends ChangeNotifier {
  static const _kRecords = 'records_v1';
  static const _kWeights = 'weights_v1';
  static const _kProfile = 'profile_v1';
  static const _kCustomProgram = 'custom_program_v1';
  static const _kSessionDraft = 'session_v1';

  SharedPreferences? _prefs;

  List<WorkoutRecord> records = [];
  List<WeightEntry> weights = [];

  /// 进行中的训练存档（当天的才保留，见 load）
  SessionDraft? sessionDraft;
  String nickname = '健身达人';
  double heightCm = 170;
  int weeklyGoal = 3;

  // —— 训练档案（新手引导时填写）——
  bool onboarded = false;
  Goal goal = Goal.muscle;
  Experience experience = Experience.beginner;
  PushupLevel pushup = PushupLevel.some;
  SplitType split = SplitType.auto;

  /// 训练计划轮换到第几个训练日
  int nextSession = 0;

  // —— 声音设置 ——
  bool soundOn = true;
  bool voiceOn = true;
  bool tapOn = true;

  // —— 打卡提醒（本地通知，见 reminder.dart）——
  bool reminderOn = false;
  int reminderHour = 20;
  int reminderMinute = 30;

  Future<void> load() async {
    final p = _prefs = await SharedPreferences.getInstance();
    try {
      final r = p.getString(_kRecords);
      if (r != null) {
        records = (jsonDecode(r) as List).map((e) => WorkoutRecord.fromJson(e as Map<String, dynamic>)).toList();
      }
      final w = p.getString(_kWeights);
      if (w != null) {
        weights = (jsonDecode(w) as List).map((e) => WeightEntry.fromJson(e as Map<String, dynamic>)).toList();
      }
      final pr = p.getString(_kProfile);
      if (pr != null) {
        final m = jsonDecode(pr) as Map<String, dynamic>;
        nickname = m['nickname'] as String? ?? nickname;
        heightCm = (m['height'] as num?)?.toDouble() ?? heightCm;
        weeklyGoal = m['weeklyGoal'] as int? ?? weeklyGoal;
        onboarded = m['onboarded'] as bool? ?? false;
        goal = Goal.values[m['goal'] as int? ?? 0];
        experience = Experience.values[m['exp'] as int? ?? 0];
        pushup = PushupLevel.values[m['pushup'] as int? ?? 1];
        nextSession = m['next'] as int? ?? 0;
        split = SplitType.values[m['split'] as int? ?? 0];
        soundOn = m['sound'] as bool? ?? true;
        voiceOn = m['voice'] as bool? ?? true;
        tapOn = m['tap'] as bool? ?? true;
        reminderOn = m['reminder'] as bool? ?? false;
        reminderHour = m['remH'] as int? ?? 20;
        reminderMinute = m['remM'] as int? ?? 30;
      }
      final cp = p.getString(_kCustomProgram);
      if (cp != null) {
        final prog = Program.fromJson(jsonDecode(cp) as Map<String, dynamic>);
        if (prog.sessions.isNotEmpty) _custom = prog;
      }
      final sd = p.getString(_kSessionDraft);
      if (sd != null) {
        final draft = SessionDraft.fromJson(jsonDecode(sd) as Map<String, dynamic>);
        // 只恢复当天的训练：昨天的存档直接清掉，不弹恢复卡打扰用户
        if (draft != null && sameDay(draft.start, DateTime.now())) {
          sessionDraft = draft;
        } else {
          await p.remove(_kSessionDraft);
        }
      }
    } catch (_) {
      // 数据损坏时回退到默认值，不阻塞启动
    }
    _syncAudio();
    _sort();
    notifyListeners();
  }

  void _syncAudio() {
    CoachAudio.soundOn = soundOn;
    CoachAudio.voiceOn = voiceOn;
    CoachAudio.tapOn = tapOn;
  }

  void _sort() {
    records.sort((a, b) => b.date.compareTo(a.date));
    weights.sort((a, b) => a.date.compareTo(b.date));
  }

  /// 个人资料 + 设置的序列化（存档与导出备份共用同一份格式）
  Map<String, dynamic> _profileJson() => {
    'nickname': nickname,
    'height': heightCm,
    'weeklyGoal': weeklyGoal,
    'onboarded': onboarded,
    'goal': goal.index,
    'exp': experience.index,
    'pushup': pushup.index,
    'next': nextSession,
    'split': split.index,
    'sound': soundOn,
    'voice': voiceOn,
    'tap': tapOn,
    'reminder': reminderOn,
    'remH': reminderHour,
    'remM': reminderMinute,
  };

  Future<void> _save() async {
    final p = _prefs;
    if (p == null) return;
    await p.setString(_kRecords, jsonEncode(records.map((e) => e.toJson()).toList()));
    await p.setString(_kWeights, jsonEncode(weights.map((e) => e.toJson()).toList()));
    await p.setString(_kProfile, jsonEncode(_profileJson()));
    final c = _custom;
    if (c == null) {
      await p.remove(_kCustomProgram);
    } else {
      await p.setString(_kCustomProgram, jsonEncode(c.toJson()));
    }
  }

  void _commit() {
    _sort();
    notifyListeners();
    _save();
  }

  // —— 训练记录 ——
  void addRecord(WorkoutRecord r) {
    records.add(r);
    _commit();
  }

  void removeRecord(String id) {
    records.removeWhere((e) => e.id == id);
    _commit();
  }

  void restoreRecord(WorkoutRecord r) => addRecord(r);

  // —— 体重 ——
  /// 同一天只保留最后一次
  void addWeight(double kg, [DateTime? date]) {
    final d = date ?? DateTime.now();
    weights.removeWhere((e) => sameDay(e.date, d));
    weights.add(WeightEntry(d, kg));
    _commit();
  }

  double? get latestWeight => weights.isEmpty ? null : weights.last.kg;

  /// 用于热量估算
  double get weightForCalc => latestWeight ?? 60;

  double? get bmi {
    final w = latestWeight;
    if (w == null || heightCm <= 0) return null;
    final h = heightCm / 100;
    return w / (h * h);
  }

  // —— 个人资料 ——
  void updateProfile({
    String? nickname,
    double? heightCm,
    int? weeklyGoal,
    Goal? goal,
    Experience? experience,
    PushupLevel? pushup,
    SplitType? split,
    bool? onboarded,
  }) {
    if (nickname != null) this.nickname = nickname;
    if (heightCm != null) this.heightCm = heightCm;
    if (weeklyGoal != null) this.weeklyGoal = weeklyGoal;
    if (goal != null) this.goal = goal;
    if (experience != null) this.experience = experience;
    if (pushup != null) this.pushup = pushup;
    if (split != null) this.split = split;
    if (onboarded != null) this.onboarded = onboarded;
    // 重新定制计划会覆盖自己编辑过的计划
    if (goal != null || experience != null || weeklyGoal != null || split != null) _custom = null;
    _program = null;
    if (nextSession >= program.sessions.length) nextSession = 0;
    _commit();
  }

  Future<void> clearAll() async {
    records.clear();
    weights.clear();
    nickname = '健身达人';
    heightCm = 170;
    weeklyGoal = 3;
    onboarded = false;
    goal = Goal.muscle;
    experience = Experience.beginner;
    pushup = PushupLevel.some;
    split = SplitType.auto;
    nextSession = 0;
    _program = null;
    _custom = null;
    sessionDraft = null;
    reminderOn = false;
    reminderHour = 20;
    reminderMinute = 30;
    notifyListeners();
    await _prefs?.clear();
  }

  // —— 进行中训练存档 ——
  /// 训练页每次改动后调用：只写存档这一个 key，不动其它数据。
  /// notify 是为了让今日页的恢复卡在返回时立刻出现 / 消失。
  Future<void> saveSessionDraft(SessionDraft draft) async {
    sessionDraft = draft;
    notifyListeners();
    await _prefs?.setString(_kSessionDraft, jsonEncode(draft.toJson()));
  }

  /// 训练正常完成、或用户明确放弃时调用
  Future<void> clearSessionDraft() async {
    if (sessionDraft == null) return;
    sessionDraft = null;
    notifyListeners();
    await _prefs?.remove(_kSessionDraft);
  }

  // —— 打卡提醒设置 ——
  void updateReminder({bool? on, int? hour, int? minute}) {
    if (on != null) reminderOn = on;
    if (hour != null) reminderHour = hour;
    if (minute != null) reminderMinute = minute;
    _commit();
  }

  // —— 数据备份（导出 / 导入）——
  /// 备份格式版本。格式不兼容变更时 +1，旧版 App 会拒绝导入新备份。
  static const int kBackupVersion = 1;

  /// 全部数据打包成一个可 JSON 序列化的备份对象（不含进行中训练存档）。
  Map<String, dynamic> exportData() => {
    'app': 'randong_fitness',
    'version': kBackupVersion,
    'exportedAt': DateTime.now().toIso8601String(),
    'profile': _profileJson(),
    'records': records.map((e) => e.toJson()).toList(),
    'weights': weights.map((e) => e.toJson()).toList(),
    'customProgram': _custom?.toJson(),
  };

  /// 校验备份结构并试解析全部记录，通过返回 null，否则返回给用户看的错误描述。
  static String? checkBackup(Map<String, dynamic> data) {
    if (data['app'] != 'randong_fitness') return '这不是燃动健身的备份文件';
    final v = data['version'];
    if (v is! int) return '备份文件格式不正确（缺少版本号）';
    if (v > kBackupVersion) return '这份备份来自更新版本的燃动健身，请先升级 App 再导入';
    if (data['records'] is! List || data['weights'] is! List || data['profile'] is! Map) {
      return '备份文件不完整，缺少必要数据';
    }
    try {
      for (final e in data['records'] as List) {
        WorkoutRecord.fromJson(e as Map<String, dynamic>);
      }
      for (final e in data['weights'] as List) {
        WeightEntry.fromJson(e as Map<String, dynamic>);
      }
      final cp = data['customProgram'];
      if (cp != null) Program.fromJson(cp as Map<String, dynamic>);
    } catch (_) {
      return '备份数据已损坏，无法导入';
    }
    return null;
  }

  /// 用备份整体替换当前数据。先全部解析到临时变量，成功后才落盘，
  /// 失败返回错误描述且不改动现有数据。
  Future<String?> importData(Map<String, dynamic> data) async {
    final err = checkBackup(data);
    if (err != null) return err;
    try {
      final newRecords = (data['records'] as List)
          .map((e) => WorkoutRecord.fromJson(e as Map<String, dynamic>))
          .toList();
      final newWeights = (data['weights'] as List)
          .map((e) => WeightEntry.fromJson(e as Map<String, dynamic>))
          .toList();
      Program? newCustom;
      final cp = data['customProgram'];
      if (cp is Map<String, dynamic>) {
        final prog = Program.fromJson(cp);
        if (prog.sessions.isNotEmpty) newCustom = prog;
      }
      final m = data['profile'] as Map<String, dynamic>;
      int enumAt(num? v, int len) => (v?.toInt() ?? 0).clamp(0, len - 1);
      final pNickname = m['nickname'] as String? ?? '健身达人';
      final pHeight = (m['height'] as num?)?.toDouble() ?? 170.0;
      final pWeeklyGoal = (m['weeklyGoal'] as num?)?.toInt() ?? 3;
      final pOnboarded = m['onboarded'] as bool? ?? false;
      final pGoal = Goal.values[enumAt(m['goal'] as num?, Goal.values.length)];
      final pExperience = Experience.values[enumAt(m['exp'] as num?, Experience.values.length)];
      final pPushup = PushupLevel.values[enumAt(m['pushup'] as num?, PushupLevel.values.length)];
      final pSplit = SplitType.values[enumAt(m['split'] as num?, SplitType.values.length)];
      final pNext = (m['next'] as num?)?.toInt() ?? 0;
      final pSound = m['sound'] as bool? ?? true;
      final pVoice = m['voice'] as bool? ?? true;
      final pTap = m['tap'] as bool? ?? true;
      final pReminder = m['reminder'] as bool? ?? false;
      final pRemH = ((m['remH'] as num?)?.toInt() ?? 20).clamp(0, 23);
      final pRemM = ((m['remM'] as num?)?.toInt() ?? 30).clamp(0, 59);

      records = newRecords;
      weights = newWeights;
      nickname = pNickname;
      heightCm = pHeight;
      weeklyGoal = pWeeklyGoal;
      onboarded = pOnboarded;
      goal = pGoal;
      experience = pExperience;
      pushup = pPushup;
      split = pSplit;
      nextSession = pNext;
      soundOn = pSound;
      voiceOn = pVoice;
      tapOn = pTap;
      reminderOn = pReminder;
      reminderHour = pRemH;
      reminderMinute = pRemM;
      _custom = newCustom;
      _program = null;
      if (nextSession >= program.sessions.length) nextSession = 0;
      // 备份不含进行中训练：旧存档与导入后的计划对不上，一并清掉避免恢复错乱
      sessionDraft = null;
      await _prefs?.remove(_kSessionDraft);
      _syncAudio();
      _commit();
      return null;
    } catch (_) {
      return '导入失败：备份数据无法解析';
    }
  }

  // —— 统计 ——
  List<WorkoutRecord> recordsOn(DateTime day) => records.where((r) => sameDay(r.date, day)).toList();

  List<WorkoutRecord> recordsBetween(DateTime start, DateTime endExclusive) =>
      records.where((r) => !r.date.isBefore(start) && r.date.isBefore(endExclusive)).toList();

  List<WorkoutRecord> get thisWeek {
    final s = startOfWeek(DateTime.now());
    return recordsBetween(s, addDays(s, 7));
  }

  /// 本周训练过的天数
  int get activeDaysThisWeek => thisWeek.map((r) => dayOf(r.date)).toSet().length;

  /// 每天训练秒数（按日期聚合）
  Map<DateTime, int> get secondsByDay {
    final m = <DateTime, int>{};
    for (final r in records) {
      final d = dayOf(r.date);
      m[d] = (m[d] ?? 0) + r.durationSeconds;
    }
    return m;
  }

  /// 连续打卡天数：今天没练则从昨天开始算
  int get streak {
    final days = records.map((r) => dayOf(r.date)).toSet();
    // 按日历日往前推（不用减 24 小时，夏令时切换当天也正确）
    DateTime prev(DateTime x) => DateTime(x.year, x.month, x.day - 1);
    var d = dayOf(DateTime.now());
    if (!days.contains(d)) d = prev(d);
    var n = 0;
    while (days.contains(d)) {
      n++;
      d = prev(d);
    }
    return n;
  }

  bool get trainedToday => records.any((r) => sameDay(r.date, DateTime.now()));

  // —— 健身房训练 ——
  Program? _program;
  Program? _custom;

  /// 根据训练档案生成的分化计划
  Program get generatedProgram => _program ??= buildProgram(goal, experience, weeklyGoal, split);

  /// 当前使用的计划：自己编辑过的优先
  Program get program => _custom ?? generatedProgram;

  bool get hasCustomProgram => _custom != null;

  /// 计划编辑器保存
  void saveCustomProgram(Program p) {
    _custom = p;
    if (nextSession >= p.sessions.length) nextSession = 0;
    _commit();
  }

  /// 恢复成自动生成的计划
  void resetProgram() {
    _custom = null;
    if (nextSession >= program.sessions.length) nextSession = 0;
    _commit();
  }

  /// 把一个动作加到某个训练日的末尾
  void addToPlan(int sessionIndex, String exerciseId) {
    final p = program;
    final ss = [...p.sessions];
    final s = ss[sessionIndex];
    ss[sessionIndex] = s.copyWith(slots: [...s.slots, defaultSlot(exerciseId, goal, experience)]);
    saveCustomProgram(p.copyWith(sessions: ss));
  }

  void updateSettings({bool? sound, bool? voice, bool? tap}) {
    if (sound != null) soundOn = sound;
    if (voice != null) voiceOn = voice;
    if (tap != null) tapOn = tap;
    _syncAudio();
    _commit();
  }

  WorkoutSession get todaySession => program.sessions[nextSession % program.sessions.length];

  void chooseNextSession(int index) {
    nextSession = index % program.sessions.length;
    _commit();
  }

  List<WorkoutRecord> get gymRecords => records.where((r) => r.isGym).toList();

  /// 某个动作的历史记录，最近的在前
  List<(DateTime, ExerciseLog)> historyOf(String exerciseId) => [
    for (final r in gymRecords)
      for (final l in r.logs ?? const <ExerciseLog>[])
        if (l.exerciseId == exerciseId && l.doneSets.isNotEmpty) (r.date, l),
  ];

  /// 保存一次健身房训练：计算 PR、推进计划轮换
  WorkoutRecord saveGymSession({
    required WorkoutSession session,
    required List<ExerciseLog> logs,
    required int durationSeconds,
    required DateTime start,
  }) {
    final prs = <String>[];
    for (final l in logs) {
      if (l.doneSets.isEmpty) continue;
      final ex = kGymById[l.exerciseId];
      final prev = historyOf(l.exerciseId);
      if (prev.isEmpty) continue;
      final best = ex != null && ex.isBodyweight
          ? prev.fold<int>(0, (m, e) => e.$2.bestReps > m ? e.$2.bestReps : m).toDouble()
          : prev.fold<double>(0, (m, e) => e.$2.bestE1rm > m ? e.$2.bestE1rm : m);
      final now = ex != null && ex.isBodyweight ? l.bestReps.toDouble() : l.bestE1rm;
      if (now > best + 0.01) prs.add(l.exerciseId);
    }
    final done = logs.where((l) => l.doneSets.isNotEmpty).toList();
    final r = WorkoutRecord(
      id: start.microsecondsSinceEpoch.toString(),
      date: start,
      title: session.name,
      sessionName: session.name,
      kind: 'gym',
      durationSeconds: durationSeconds,
      kcal: calcKcal(met: 5.0, weightKg: weightForCalc, seconds: durationSeconds),
      exercises: done.length,
      logs: done,
      prs: prs,
    );
    final idx = program.sessions.indexWhere((s) => s.name == session.name);
    nextSession = (idx < 0 ? nextSession : idx) + 1;
    nextSession %= program.sessions.length;
    addRecord(r);
    return r;
  }

  /// 教练对某个动作本次的重量 / 次数建议
  Suggestion suggestionFor(PlanSlot slot) => suggest(
    slot: slot,
    history: historyOf(slot.exerciseId),
    bodyweight: weightForCalc,
    exp: experience,
    pushup: pushup,
  );

  /// 距离上次训练的天数（没有记录返回 null）
  int? get daysSinceLast => records.isEmpty ? null : dayOf(DateTime.now()).difference(dayOf(records.first.date)).inDays;

  int get totalXp => computeXp(records);

  Map<Muscle, double> get recovery => computeRecovery(gymRecords, DateTime.now());
}

/// 在组件树中提供 AppStore
class StoreScope extends InheritedNotifier<AppStore> {
  const StoreScope({super.key, required AppStore store, required super.child}) : super(notifier: store);

  static AppStore of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<StoreScope>()!.notifier!;

  /// 只读取，不订阅变化（用于回调中）
  static AppStore read(BuildContext context) => context.getInheritedWidgetOfExactType<StoreScope>()!.notifier!;
}
