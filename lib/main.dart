import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'pages/library_page.dart';
import 'pages/onboarding_page.dart';
import 'pages/profile_page.dart';
import 'pages/stats_page.dart';
import 'pages/today_page.dart';
import 'reminder.dart';
import 'sound.dart';
import 'store.dart';

const kBrand = Color(0xFFFF5A36);

Future<void> main() async {
  // 让按钮点击音走 App 自己的按键音（见 sound.dart）
  AppBinding.ensureInitialized();
  final store = AppStore();
  await store.load();
  // 不阻塞启动：音频初始化失败也只是没有声音
  CoachAudio.init();
  // 打卡提醒：初始化后挂上数据监听（数据变化时自动对账排期），并先对账一次
  await ReminderService.init();
  ReminderService.attach(store);
  ReminderService.sync(store);
  runApp(FitnessApp(store: store));
}

ThemeData buildTheme(Brightness b) {
  var cs = ColorScheme.fromSeed(seedColor: kBrand, brightness: b, dynamicSchemeVariant: DynamicSchemeVariant.fidelity);
  // 浅色模式下 M3 会把主色压暗成砖红色，这里改回品牌橙
  // fidelity 方案的 primaryContainer 和主色几乎一样，橙色图标放上去看不清，改成浅/深色调
  cs = b == Brightness.light
      ? cs.copyWith(
          primary: const Color(0xFFF0491F),
          onPrimary: Colors.white,
          primaryContainer: const Color(0xFFFFE1D6),
          onPrimaryContainer: const Color(0xFF5A1800),
        )
      : cs.copyWith(primaryContainer: const Color(0xFF5E2312), onPrimaryContainer: const Color(0xFFFFDBCF));
  return ThemeData(
    colorScheme: cs,
    useMaterial3: true,
    // 用打包的中文字体（pubspec fonts 声明），避免 Web 版依赖 Google Fonts 回退字体
    fontFamily: 'NotoSansCJK',
    scaffoldBackgroundColor: cs.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: cs.surface,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: cs.onSurface),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: cs.surfaceContainerLow,
      indicatorColor: cs.primaryContainer,
      labelTextStyle: WidgetStateProperty.resolveWith(
        (s) =>
            TextStyle(fontSize: 12, fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

class FitnessApp extends StatelessWidget {
  const FitnessApp({super.key, required this.store});

  final AppStore store;

  @override
  Widget build(BuildContext context) {
    return StoreScope(
      store: store,
      child: MaterialApp(
        title: '燃动健身',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(Brightness.light),
        darkTheme: buildTheme(Brightness.dark),
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const _Root(),
      ),
    );
  }
}

/// 第一次打开先做新手引导
class _Root extends StatelessWidget {
  const _Root();

  @override
  Widget build(BuildContext context) {
    final onboarded = StoreScope.of(context).onboarded;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 400),
      child: onboarded ? const HomeShell() : const OnboardingPage(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: IndexedStack(
          index: _index,
          children: [
            TodayPage(onNavigate: _go),
            const LibraryPage(),
            const StatsPage(),
            const ProfilePage(),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.today_outlined), selectedIcon: Icon(Icons.today), label: '今天'),
            NavigationDestination(
              icon: Icon(Icons.fitness_center_outlined),
              selectedIcon: Icon(Icons.fitness_center),
              label: '动作库',
            ),
            NavigationDestination(
              icon: Icon(Icons.insert_chart_outlined),
              selectedIcon: Icon(Icons.insert_chart),
              label: '数据',
            ),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: '我的'),
          ],
        ),
      ),
    );
  }
}
