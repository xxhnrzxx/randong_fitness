import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'store.dart';

/// 每日打卡提醒：到点（默认 20:30）还没训练记录才响。
///
/// 实现方式：排一个「每天重复」的本地通知，触发时间按设置时刻算；
/// 每次数据变化（新增记录、改设置、启动 App）都重新对账——
/// 今天已经练过就把下一次触发推到明天，已经排好的重复通知会被取消重排，
/// 所以实际效果是「没练的那天才会响」。Web 端没有本地通知能力，整体禁用。
class ReminderService {
  static const _id = 7301;
  static const _channelId = 'daily_checkin_reminder';

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _initialized = false;
  static String? _signature;
  static Timer? _debounce;

  /// Web 端不支持本地通知；其余平台都尝试，失败时静默降级为无提醒。
  static bool get supported => !kIsWeb;

  static Future<void> init() async {
    if (!supported || _initialized) return;
    _initialized = true;
    try {
      await _plugin.initialize(
        const InitializationSettings(
          // 用启动图标当通知小图标（应用图标资源一定存在）
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            // 权限不在启动时要，等用户在「我的」页打开开关时再申请
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
          macOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
    } catch (_) {
      // 初始化失败（老系统 / 厂商限制）不影响 App 使用，只是没有提醒
    }
  }

  /// 用户打开提醒开关时调用，走系统权限流程。
  /// 返回 true 表示可以发通知（已授权或系统版本不需要授权）。
  static Future<bool> requestPermission() async {
    if (!supported) return false;
    await init();
    try {
      final android = _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        return await android.requestNotificationsPermission() ?? true;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        return await ios.requestPermissions(alert: true, badge: true, sound: true) ?? true;
      }
      final mac = _plugin.resolvePlatformSpecificImplementation<MacOSFlutterLocalNotificationsPlugin>();
      if (mac != null) {
        return await mac.requestPermissions(alert: true, badge: true, sound: true) ?? true;
      }
    } catch (_) {
      return false;
    }
    return true;
  }

  /// 挂到 store 上：任何数据变化后防抖重新对账排期。
  static void attach(AppStore store) {
    if (!supported) return;
    store.addListener(() {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 2), () => sync(store));
    });
  }

  /// 立即对账（启动、改设置后调用）。排期输入没变时直接跳过，避免频繁调平台接口。
  static Future<void> sync(AppStore store) async {
    if (!supported) return;
    final sig = [
      store.reminderOn,
      store.reminderHour,
      store.reminderMinute,
      store.trainedToday,
      store.streak,
      dayOf(DateTime.now()).toIso8601String(),
    ].join('|');
    if (sig == _signature) return;
    _signature = sig;
    await init();
    try {
      await _plugin.cancel(_id);
      if (!store.reminderOn) return;

      final now = DateTime.now();
      var fire = DateTime(now.year, now.month, now.day, store.reminderHour, store.reminderMinute);
      // 今天已练完，或今天的点已经过了：下一次从明天开始，每天这个点重复
      if (store.trainedToday || !fire.isAfter(now)) {
        fire = DateTime(fire.year, fire.month, fire.day + 1, store.reminderHour, store.reminderMinute);
      }
      final streak = store.streak;
      final body = streak > 0
          ? '今天还没练，别断了连续 $streak 天的好势头，动起来！'
          : '今天还没练，动起来！哪怕只做 10 分钟拉伸也算打卡。';
      await _plugin.zonedSchedule(
        _id,
        '燃动健身 · 打卡提醒',
        body,
        // 以 UTC 位置承载绝对时刻：首次触发时刻精确，
        // 每日重复按同一 UTC 时刻滚动（国内无夏令时，效果与本地时刻一致）
        tz.TZDateTime.from(fire, tz.UTC),
        const NotificationDetails(
          android: AndroidNotificationDetails(
            _channelId,
            '打卡提醒',
            channelDescription: '每天提醒你完成今日训练打卡',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
          macOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // 排期失败静默：下次数据变化会再试，不打扰用户
      _signature = null;
    }
  }
}
