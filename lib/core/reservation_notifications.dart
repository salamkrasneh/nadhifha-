import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

class ReservationNotifications {
  ReservationNotifications._();

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static Future<void>? _initializing;

  static Future<void> _ensureInitialized() => _initializing ??= _initialize();

  static Future<void> _initialize() async {
    timezone_data.initializeTimeZones();
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );
  }

  static Future<bool> scheduleExpiry({
    required int spotId,
    required String title,
    required DateTime expiresAt,
    bool requestPermission = false,
  }) async {
    await _ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    if (pending.any((request) => request.id == spotId)) return true;

    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return false;

    var enabled = await android.areNotificationsEnabled() ?? false;
    if (!enabled && requestPermission) {
      enabled = await android.requestNotificationsPermission() ?? false;
    }
    if (!enabled) return false;

    await _plugin.zonedSchedule(
      id: spotId,
      title: 'انتهت ساعة حجز الموقع',
      body: 'انتهى وقت «$title». كن أسرع بالمبادرة في المرة القادمة.',
      scheduledDate: timezone.TZDateTime.from(expiresAt.toUtc(), timezone.UTC),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'route-reservation-expiry',
          'انتهاء حجز المسار',
          channelDescription: 'تنبيه عند انتهاء مدة الموقع في مسار التنظيف.',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      payload: 'spot:$spotId',
    );
    return true;
  }

  static Future<void> cancel(int spotId) async {
    await _ensureInitialized();
    await _plugin.cancel(id: spotId);
  }
}
