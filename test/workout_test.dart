import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:randong_fitness/data.dart';
import 'package:randong_fitness/pages/workout_page.dart';
import 'package:randong_fitness/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppStore> _pumpPlayer(WidgetTester tester, String planId) async {
  SharedPreferences.setMockInitialValues({});
  final store = AppStore();
  await store.load();
  final plan = kPlanById[planId]!;
  await tester.pumpWidget(
    StoreScope(
      store: store,
      child: MaterialApp(
        home: Builder(
          builder: (c) => ElevatedButton(
            onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => WorkoutPage(plan: plan))),
            child: const Text('go'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('go'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return store;
}

void main() {
  testWidgets('double tap on the last "next" saves only one record', (tester) async {
    final store = await _pumpPlayer(tester, 'morning_wake'); // 8 个动作 → 16 个阶段
    // 准备 5 秒 + 第一个动作 30 秒自然完成
    for (var i = 0; i < 36; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('休息一下 · 下一个'), findsOneWidget);

    final next = find.byTooltip('下一个');
    for (var i = 0; i < 13; i++) {
      await tester.tap(next);
      await tester.pump();
    }
    expect(find.text('第 8 / 8 个动作'), findsOneWidget);

    // 同一帧内连点两次
    await tester.tap(next);
    await tester.tap(next);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(store.records.length, 1);
    expect(store.records.single.exercises, 1); // 跳过的动作不计入完成
    expect(find.text('训练已保存'), findsOneWidget);
  });

  testWidgets('skipping every exercise does not save a record', (tester) async {
    final store = await _pumpPlayer(tester, 'core_abs'); // 8 个动作 → 16 个阶段
    final next = find.byTooltip('下一个');
    for (var i = 0; i < 16; i++) {
      await tester.tap(next);
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    expect(store.records, isEmpty);
    expect(find.text('go'), findsOneWidget); // 已返回上一页
  });
}
