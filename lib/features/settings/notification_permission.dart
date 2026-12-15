import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// 通知权限的查询与申请（Android 13+）。
///
/// 这部分仍用 flutter_local_notifications：它只做权限与渠道查询，
/// 不参与排程（排程改走原生 `setAlarmClock`，见 AlarmClockChannel）。
class NotificationPermission {
  /// const 构造：内部按需惰性创建插件实例。
  ///
  /// 不把插件放进字段是为了能 const——页面里每帧重建时不用重复 new。
  const NotificationPermission();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool _inited = false;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >();

  Future<void> _init() async {
    if (_inited) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
    _inited = true;
  }

  /// 当前是否已授权（不弹框）。
  Future<bool> isGranted() async {
    await _init();
    final android = _android;
    if (android == null) return false;
    return await android.areNotificationsEnabled() ?? false;
  }

  /// 申请权限。Android 13+ 才会真正弹系统框。
  Future<bool> request() async {
    await _init();
    final android = _android;
    if (android == null) return false;
    return await android.requestNotificationsPermission() ?? false;
  }
}
