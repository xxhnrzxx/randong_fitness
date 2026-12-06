import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:randong_fitness/coach.dart';
import 'package:randong_fitness/main.dart';
import 'package:randong_fitness/pages/gym_session_page.dart';
import 'package:randong_fitness/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 动作示范动画会无限循环，不能用 pumpAndSettle
Future<void> settle(WidgetTester tester, [int ms = 600]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// 模拟 360×800 的手机屏幕
void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

Future<void> tapText(WidgetTester tester, String text) async {
  final f = find.text(text);
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
}

void main() {
  testWidgets('onboarding builds a plan, then tabs work', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({});
    final store = AppStore();
    await store.load();
    await tester.pumpWidget(FitnessApp(store: store));
    await settle(tester);

    expect(find.text('去健身房不知道练什么？'), findsOneWidget);
    await tapText(tester, '1 分钟定制我的计划');
    await settle(tester);

    // 下一步在选择前不可用
    await tester.tap(find.text('下一步'));
    await settle(tester);
    expect(find.text('你的健身目标是？'), findsOneWidget);

    await tester.tap(find.text('增肌'));
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await settle(tester);
    await tester.tap(find.text('完全新手'));
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await settle(tester);
    await tester.tap(find.text('能做 1~10 个'));
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await settle(tester);
    await tester.tap(find.text('4'));
    await tester.pump();
    await tester.tap(find.text('下一步'));
    await settle(tester);
    // 分化方式：默认智能推荐
    expect(find.text('想怎么分化？'), findsOneWidget);
    expect(find.text('按你的情况会用：上下肢分化'), findsOneWidget);
    await tester.tap(find.text('下一步'));
    await settle(tester);
    await tester.tap(find.text('生成我的计划'));
    await settle(tester);
    expect(find.text('上下肢分化'), findsOneWidget);
    await tapText(tester, '开始我的训练之旅');
    await settle(tester, 1000);

    expect(store.onboarded, isTrue);
    expect(store.weeklyGoal, 4);
    expect(store.latestWeight, 65);
    expect(find.text('开始训练'), findsOneWidget);
    expect(find.text('上肢 A'), findsOneWidget);

    await tester.tap(find.text('动作库').last);
    await settle(tester);
    expect(find.text('杠铃深蹲'), findsWidgets);

    await tester.tap(find.text('我的'));
    await settle(tester);
    expect(find.text('我的训练计划'), findsOneWidget);
  });

  testWidgets('logging sets starts rest timer and saves a gym record', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({});
    final store = AppStore();
    await store.load();
    store.updateProfile(onboarded: true, weeklyGoal: 3);
    final session = store.todaySession;
    await tester.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          home: Builder(
            builder: (c) => ElevatedButton(
              onPressed: () => Navigator.push(c, MaterialPageRoute(builder: (_) => GymSessionPage(session: session))),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await settle(tester);

    // 完成第一组 → 出现组间休息
    await tester.tap(find.byIcon(Icons.check).first);
    await tester.pump();
    expect(find.textContaining('组间休息'), findsOneWidget);
    await tester.tap(find.text('跳过'));
    await tester.pump();
    expect(find.textContaining('组间休息'), findsNothing);

    // 感觉反馈
    await tester.dragUntilVisible(find.text('太轻'), find.byType(ListView).last, const Offset(0, -200));
    await tester.pump();
    await tester.tap(find.text('太轻'));
    await tester.pump();

    await tester.tap(find.text('结束'));
    await settle(tester);
    await tester.tap(find.text('结束并保存'));
    await settle(tester, 1000);

    expect(find.text('训练完成！'), findsOneWidget);
    expect(store.gymRecords, hasLength(1));
    expect(store.gymRecords.first.doneSets, 1);
    // 计划轮换到下一个训练日
    expect(store.nextSession, 1);
  });

  testWidgets('choose 三分化, then edit the plan and it persists', (tester) async {
    phone(tester);
    SharedPreferences.setMockInitialValues({});
    final store = AppStore();
    await store.load();
    await tester.pumpWidget(FitnessApp(store: store));
    await settle(tester);

    await tapText(tester, '1 分钟定制我的计划');
    await settle(tester);
    for (final pick in ['增肌', '有点基础', '能做 1~10 个']) {
      await tester.tap(find.text(pick));
      await tester.pump();
      await tester.tap(find.text('下一步'));
      await settle(tester);
    }
    await tester.tap(find.text('下一步')); // 每周 3 天
    await settle(tester);
    await tapText(tester, '三分化 · 胸/背/腿');
    await tester.pump();
    expect(find.text('胸 + 三头'), findsOneWidget);
    await tester.tap(find.text('下一步'));
    await settle(tester);
    await tester.tap(find.text('生成我的计划'));
    await settle(tester);
    await tapText(tester, '开始我的训练之旅');
    await settle(tester, 1000);
    expect(store.split, SplitType.bro3);
    expect(store.todaySession.name, '胸 + 三头');

    // 我的 → 编辑计划
    await tester.tap(find.text('我的'));
    await settle(tester);
    await tapText(tester, '编辑计划');
    await settle(tester);
    expect(find.text('编辑训练计划'), findsOneWidget);
    final before = store.todaySession.slots.length;

    // 添加一个动作
    await tapText(tester, '添加动作');
    await settle(tester);
    await tester.tap(find.text('胸').last); // 只看练胸的动作
    await tester.pump();
    await tester.tap(find.text('双杠臂屈伸'));
    await tester.pump();
    await tester.tap(find.text('添加 1 个'));
    await settle(tester);

    // 把第一个动作改成 4 组
    await tester.tap(find.text('杠铃卧推'));
    await settle(tester);
    await tester.tap(find.byTooltip('增加组数'));
    await tester.pump();
    await tester.tap(find.text('确定'));
    await settle(tester);

    await tester.tap(find.text('保存'));
    await settle(tester);
    expect(store.hasCustomProgram, isTrue);
    final day = store.todaySession;
    expect(day.slots.length, before + 1);
    expect(day.slots.last.exerciseId, 'dips');
    expect(day.slots.first.sets, 4);

    // 重新加载后还在
    final again = AppStore();
    await again.load();
    expect(again.hasCustomProgram, isTrue);
    expect(again.todaySession.slots.last.exerciseId, 'dips');
    expect(again.todaySession.slots.first.sets, 4);
  });
}
