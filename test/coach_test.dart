import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:randong_fitness/coach.dart';
import 'package:randong_fitness/gym_data.dart';
import 'package:randong_fitness/gym_models.dart';
import 'package:randong_fitness/models.dart';
import 'package:randong_fitness/sound.dart';

ExerciseLog _log(String id, double kg, List<int> reps, {Feel? feel, int lo = 8, int hi = 12}) => ExerciseLog(
  exerciseId: id,
  sets: [for (final r in reps) SetLog(kg: kg, reps: r, done: true)],
  feel: feel,
  repsLow: lo,
  repsHigh: hi,
);

void main() {
  test('every program combination is valid', () {
    for (final g in Goal.values) {
      for (final e in Experience.values) {
        for (var d = 1; d <= 7; d++) {
          for (final sp in SplitType.values) {
            final p = buildProgram(g, e, d, sp);
            expect(p.sessions, isNotEmpty);
            for (final s in p.sessions) {
              expect(s.slots.length, greaterThanOrEqualTo(4), reason: '${p.name} ${s.name}');
              final ids = s.slots.map((x) => x.exerciseId).toList();
              expect(ids.toSet(), hasLength(ids.length), reason: '${p.name} ${s.name} 有重复动作');
              for (final slot in s.slots) {
                expect(kGymById.containsKey(slot.exerciseId), isTrue, reason: slot.exerciseId);
                expect(slot.repsLow, lessThanOrEqualTo(slot.repsHigh));
              }
            }
          }
        }
      }
    }
    // 新手不会出现杠铃深蹲这类高技术动作
    final beginner = buildProgram(Goal.muscle, Experience.beginner, 4);
    final ids = beginner.sessions.expand((s) => s.slots).map((s) => s.exerciseId);
    expect(ids, isNot(contains('squat')));
  });

  test('三分化 templates train the right muscles', () {
    final bro = buildProgram(Goal.muscle, Experience.novice, 3, SplitType.bro3);
    expect(bro.sessions.map((s) => s.name), ['胸 + 三头', '背 + 二头', '腿 + 肩']);
    expect(bro.sessions[0].muscles.take(2), containsAll([Muscle.chest, Muscle.triceps]));
    expect(bro.sessions[1].muscles.take(2), containsAll([Muscle.back, Muscle.biceps]));
    expect(bro.sessions[2].muscles, containsAll([Muscle.quads, Muscle.shoulders]));

    final ppl = buildProgram(Goal.muscle, Experience.beginner, 6, SplitType.ppl);
    expect(ppl.sessions.map((s) => s.name), ['推', '拉', '腿']);
    expect(buildProgram(Goal.muscle, Experience.novice, 5, SplitType.fiveDay).sessions, hasLength(5));

    // 智能推荐保持原来的规则
    expect(resolveSplit(SplitType.auto, Experience.novice, 3), SplitType.fullBody);
    expect(resolveSplit(SplitType.auto, Experience.beginner, 6), SplitType.upperLower);
    expect(resolveSplit(SplitType.auto, Experience.novice, 5), SplitType.ppl);
  });

  test('program JSON round-trips and drops unknown exercises', () {
    final p = buildProgram(Goal.fatLoss, Experience.novice, 3, SplitType.bro3);
    final json = jsonDecode(jsonEncode(p.toJson())) as Map<String, dynamic>;
    final back = Program.fromJson(json);
    expect(back.name, p.name);
    expect(back.sessions.length, p.sessions.length);
    for (var i = 0; i < p.sessions.length; i++) {
      expect(back.sessions[i].name, p.sessions[i].name);
      expect(back.sessions[i].cardio, p.sessions[i].cardio);
      expect(back.sessions[i].slots.map((s) => s.toJson()), p.sessions[i].slots.map((s) => s.toJson()));
    }
    ((json['sessions'] as List).first['slots'] as List).add({'id': 'gone', 'sets': 3, 'lo': 8, 'hi': 12, 'rest': 60});
    expect(Program.fromJson(json).sessions.first.slots.length, p.sessions.first.slots.length);
  });

  group('suggest', () {
    const slot = PlanSlot(exerciseId: 'bench_press', sets: 3, repsLow: 8, repsHigh: 12, restSeconds: 120);
    final recent = DateTime.now().subtract(const Duration(days: 2));
    Suggestion run(List<(DateTime, ExerciseLog)> h) =>
        suggest(slot: slot, history: h, bodyweight: 70, exp: Experience.novice, pushup: PushupLevel.some);

    test('first time: rounded start weight above the empty bar', () {
      final s = run([]);
      expect(s.trend, Trend.start);
      expect(s.kg % 2.5, 0);
      expect(s.kg, greaterThanOrEqualTo(20));
    });

    test('all sets at the top of the range → add weight', () {
      final s = run([
        (recent, _log('bench_press', 40, [12, 12, 12])),
      ]);
      expect(s.trend, Trend.up);
      expect(s.kg, 42.5);
    });

    test('too easy → add weight even without hitting the top', () {
      expect(
        run([
          (recent, _log('bench_press', 40, [9, 9, 9], feel: Feel.easy)),
        ]).kg,
        42.5,
      );
    });

    test('in range → keep weight, aim for one more rep', () {
      final s = run([
        (recent, _log('bench_press', 40, [10, 9, 8])),
      ]);
      expect(s.trend, Trend.keep);
      expect(s.kg, 40);
      expect(s.reps, 11);
    });

    test('too heavy and missed → drop one step', () {
      final s = run([
        (recent, _log('bench_press', 40, [7, 6, 5], feel: Feel.hard)),
      ]);
      expect(s.trend, Trend.down);
      expect(s.kg, 37.5);
    });

    test('missed twice in a row → deload about 10%', () {
      final s = run([
        (recent, _log('bench_press', 50, [7, 6, 6])),
        (recent.subtract(const Duration(days: 3)), _log('bench_press', 50, [7, 7, 6])),
      ]);
      expect(s.kg, 45);
    });

    test('long break → come back lighter', () {
      final old = DateTime.now().subtract(const Duration(days: 30));
      final s = run([
        (old, _log('bench_press', 50, [12, 12, 12])),
      ]);
      expect(s.trend, Trend.down);
      expect(s.kg, lessThan(50));
    });

    test('bodyweight exercises progress by reps', () {
      const plank = PlanSlot(exerciseId: 'plank', sets: 3, repsLow: 20, repsHigh: 40, restSeconds: 45);
      final s = suggest(
        slot: plank,
        history: [
          (recent, _log('plank', 0, [40, 40, 40], lo: 20, hi: 40)),
        ],
        bodyweight: 70,
        exp: Experience.beginner,
        pushup: PushupLevel.none,
      );
      expect(s.kg, 0);
      expect(s.reps, 45);
    });
  });

  test('recovery drops after training and comes back', () {
    WorkoutRecord rec(DateTime d) => WorkoutRecord(
      id: '1',
      date: d,
      title: '推',
      kind: 'gym',
      durationSeconds: 3600,
      kcal: 300,
      logs: [
        _log('bench_press', 40, [10, 10, 10, 10]),
      ],
    );
    final now = DateTime(2026, 12, 3, 20);
    final fresh = computeRecovery([rec(now.subtract(const Duration(hours: 1)))], now);
    expect(fresh[Muscle.chest]!, lessThan(0.5));
    expect(fresh[Muscle.quads], 1);
    final later = computeRecovery([rec(now.subtract(const Duration(hours: 60)))], now);
    expect(later[Muscle.chest], 1);
  });

  test('levels and streaks', () {
    expect(levelFor(0).level, 1);
    expect(levelFor(199).level, 1);
    expect(levelFor(200).level, 2);
    expect(levelFor(999999).ceil, isNull);
    WorkoutRecord r(DateTime d) =>
        WorkoutRecord(id: '$d', date: d, title: 'x', kind: 'gym', durationSeconds: 60, kcal: 1);
    final d0 = DateTime(2026, 11, 1, 9);
    final records = [
      r(d0),
      r(d0.add(const Duration(days: 1))),
      r(d0.add(const Duration(days: 2, hours: 10))),
      r(d0.add(const Duration(days: 5))),
    ];
    expect(longestStreak(records), 3);
  });

  group('TapSoundMessenger', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    const codec = JSONMethodCodec();
    final click = codec.encodeMethodCall(MethodCall('SystemSound.play', SystemSoundType.click.toString()));
    final other = codec.encodeMethodCall(const MethodCall('HapticFeedback.vibrate'));

    test('plays the app tap sound instead of the system click when enabled', () async {
      final inner = _RecordingMessenger();
      var taps = 0;
      final m = TapSoundMessenger(inner, enabled: () => true, onTap: () => taps++);
      await m.send(SystemChannels.platform.name, click);
      await m.send(SystemChannels.platform.name, other);
      expect(taps, 1);
      expect(inner.sent, hasLength(1)); // 只有非点击消息转发给系统
    });

    test('forwards the click to the system when disabled', () async {
      final inner = _RecordingMessenger();
      var taps = 0;
      final m = TapSoundMessenger(inner, enabled: () => false, onTap: () => taps++);
      await m.send(SystemChannels.platform.name, click);
      expect(taps, 0);
      expect(inner.sent, hasLength(1));
    });
  });
}

class _RecordingMessenger extends BinaryMessenger {
  final sent = <String>[];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    sent.add(channel);
    return Future.value(null);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) {}

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(String channel, ByteData? data, PlatformMessageResponseCallback? callback) async {}
}
