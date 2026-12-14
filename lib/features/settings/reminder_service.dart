import 'dart:io';

import 'package:drift/drift.dart' show Variable;
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/db/database.dart';
import 'reminder_settings.dart';

/// 复习提醒的调度（v3.12）。
///
/// ## 设计取舍
///
/// **1. 只在「今天确实有到期卡」时才提醒**
///
/// 无条件每天弹通知最省事，但那是把「该复习了」变成噪音：用户休学两天
/// 就会关掉通知，之后再也不会开。所以每次调度前先查库，没有到期卡就不排。
///
/// 代价是提醒只在「有卡」这个状态**被观察到的那一刻**才被排上。
/// 因此 [reschedule] 必须在这些时机被调用：
///   · 开启提醒 / 改时间
///   · App 启动
///   · 复习完一批之后（到期卡可能清零）
///
/// **2. 用非精确闹钟，不用 exact alarm**
///
/// Android 14 起 SCHEDULE_EXACT_ALARM 默认不授予，要用户去系统设置手动开。
/// 提醒差几分钟无所谓，不值得为此把用户卡在权限页。
/// `AndroidScheduleMode.inexactAllowWhileIdle` 在打盹模式下仍会送达。
///
/// **3. 通知文案带真实数字**
///
/// 「今天有 43 张卡等你复习」比「该复习了」有效得多——用户能据此决定
/// 现在开还是睡前开。
class ReminderService {
  ReminderService(this._db, {FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final AppDatabase _db;
  final FlutterLocalNotificationsPlugin _plugin;

  /// 通知渠道 id。
  ///
  /// **为什么从 review_reminder 改到 `_v2`**：Android 的渠道一旦创建，
  /// importance / 声音 / 震动就**永久锁定**，代码里再改也无效——
  /// 系统以用户可见的设置为准（dumpsys 里能看到 mImportance=3 一直不变）。
  ///
  /// v3.12 第一版用 defaultImportance 建了渠道，真机实测通知是静默的
  /// （只在通知栏躺着，不弹出也不响）。要让它出声，只能**换一个新 id**
  /// 重建渠道。副作用是老渠道会留在系统设置里，用户可能看到两条，
  /// 但它已不再被使用，不会发通知。
  static const _channelId = 'review_reminder_v2';
  static const _channelName = '复习提醒';
  static const _channelDesc = '到了你设定的时间，提醒今天还有多少张卡要复习';

  /// 通知 id 固定一个：同一时间只该有一条提醒，新的覆盖旧的。
  static const _notificationId = 1001;

  bool _inited = false;

  /// 点通知后的跳转动作；由 App 层注入（服务本身不认识路由）。
  VoidCallback? _onTap;

  /// 由 App 层在拿到 router 后设置。
  set onTap(VoidCallback? action) => _onTap = action;

  Future<void> init() async {
    if (_inited) return;
    tzdata.initializeTimeZones();
    // 系统时区名（如 Asia/Shanghai）喂给 timezone，zonedSchedule 才按本地墙钟算。
    // 拿不到就退回 UTC——宁可偏，也不要抛异常把整个提醒功能带崩。
    try {
      final name = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(name.identifier));
    } on Object {
      tz.setLocalLocation(tz.UTC);
    }

    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      // 点通知直接进复习页——点进来还要自己找入口，等于白提醒。
      onDidReceiveNotificationResponse: (response) {
        _onTap?.call();
      },
    );
    _inited = true;
  }

  /// Android 13+ 需要运行时通知权限。返回最终是否拿到。
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    final granted = await android.requestNotificationsPermission();
    return granted ?? false;
  }

  /// 当前是否已授权（用于设置页展示状态，不弹框）。
  Future<bool> hasPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;
    return await android.areNotificationsEnabled() ?? false;
  }

  /// 今天到期（含已逾期）的卡数。口径与卡库一致：
  /// 未删除、未挂起、due <= 现在。
  Future<int> dueTodayCount({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final rows = await _db
        .customSelect(
          'SELECT COUNT(*) AS c FROM cards '
          'WHERE deleted_at IS NULL AND suspended = 0 AND due <= ?',
          variables: [Variable.withInt(at.toUtc().millisecondsSinceEpoch)],
          readsFrom: {_db.cards},
        )
        .get();
    return rows.first.read<int>('c');
  }

  /// 按当前设置重排提醒。返回最终是否排上了。
  ///
  /// 关闭 / 没权限 / 今天没卡 → 取消已有提醒并返回 false。
  /// 这条「没卡就取消」是闭环的关键：不然用户清空了队列，
  /// 晚上还会收到一条「今天有 0 张卡」的荒谬通知。
  Future<bool> reschedule(ReminderSettings settings, {DateTime? now}) async {
    await init();
    await cancel();
    if (!settings.enabled) return false;

    final due = await dueTodayCount(now: now);
    if (due <= 0) return false;

    final at = settings.nextOccurrence(now ?? DateTime.now());
    // v23 起插件 API 全部改成命名参数（老版本是位置参数）。
    await _plugin.zonedSchedule(
      id: _notificationId,
      title: '该复习了',
      body: due == 1 ? '今天还有 1 张卡等你复习' : '今天还有 $due 张卡等你复习',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDesc,
          // 真机实测：用 defaultImportance + defaultPriority 时通知是**静默**的
          // （dumpsys 里 defaults=0x0、sound=null、vibrate=null），
          // 只在通知栏躺着，既不弹出也不响——「提醒」等于没提醒。
          //
          // 提醒本来就该打断一下，所以用 high + 默认提示音。音量仍受用户
          // 系统设置约束（勿扰模式下不会响），这不是绕过系统。
          importance: Importance.high,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          // 同一 id 覆盖，不堆叠；但每天重排时该响还是要响。
          onlyAlertOnce: false,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // 每天同一时刻重复。注意：重复排程只认「下一次」，跨天由系统按 interval 推，
      // 所以文案里的数字会在几天后变旧——这是刻意的取舍：
      // 重新排程需要 App 被唤醒，而「提醒用户打开 App」正是目的本身。
      matchDateTimeComponents: DateTimeComponents.time,
    );
    return true;
  }

  Future<void> cancel() async {
    await _plugin.cancel(id: _notificationId);
  }

  /// 仅供测试：拿不到真实平台实现时跳过调度，只走业务判断。
  static bool get isSupportedPlatform => Platform.isAndroid || Platform.isIOS;
}
