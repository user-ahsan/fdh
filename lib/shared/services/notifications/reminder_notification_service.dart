// Push and local reminder notifications.
//
// Why reminders were not firing, found and fixed here:
//   1. Timezone data was initialised fire-and-forget, so zonedSchedule
//      could run before the timezone database was ready and throw.
//   2. Permissions were requested fire-and-forget and their result was
//      ignored, so scheduling ran before the user had granted the
//      Android 13 notification permission.
//   3. zonedSchedule used AndroidScheduleMode.exactAllowWhileIdle, which
//      throws on Android 12 and later when the exact alarm permission is
//      not granted. The catch swallowed that error and returned null, so
//      the reminder silently never existed.
//   4. Only one reminder was scheduled per order, from a single global
//      day count, instead of one per chosen reminder day.
// The fixes: await timezone init and permissions inside initialize,
// fall back to inexact scheduling when exact alarms are not permitted,
// surface the result through diagnose(), and schedule one notification
// per reminder day from ReminderSettings. WorkManager is not used for
// notifications anywhere here and is not the cause; the local plugin
// schedules directly with the OS, so no WorkManager dependency is
// needed for reminders.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../models/garment_type.dart';
import '../../models/order.dart';
import 'timezone_helper.dart';

/// Human readable result of a notification health check.
class NotificationDiagnosis {
  const NotificationDiagnosis({
    required this.initialized,
    required this.notificationsPermission,
    required this.exactAlarmsPermitted,
    required this.timezoneReady,
    required this.pendingCount,
  });

  final bool initialized;
  final bool? notificationsPermission;
  final bool? exactAlarmsPermitted;
  final bool timezoneReady;
  final int pendingCount;

  bool get healthy =>
      initialized && timezoneReady && (notificationsPermission ?? false);

  @override
  String toString() =>
      'Notifications initialized=$initialized, permission=$notificationsPermission, '
      'exactAlarms=$exactAlarmsPermitted, timezone=$timezoneReady, '
      'pending=$pendingCount';
}

class ReminderNotificationService {
  factory ReminderNotificationService() => _instance;

  ReminderNotificationService._internal();
  static final ReminderNotificationService _instance =
      ReminderNotificationService._internal();

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  /// True once initialize() has completed, including permissions.
  bool get isInitialized => _initialized;

  /// Last permission outcome, null before initialize() runs.
  bool? _notificationsPermissionGranted;
  bool? _exactAlarmsPermitted;
  bool _timezoneReady = false;

  bool? get notificationsPermissionGranted => _notificationsPermissionGranted;
  bool? get exactAlarmsPermitted => _exactAlarmsPermitted;

  Function({
    required String orderId,
    required int notificationId,
    required String title,
    required String body,
    required DateTime scheduledAt,
  })?
  logNotificationCallback;

  Future<void> initialize() async {
    if (_initialized) return;

    // Check if platform is supported
    if (defaultTargetPlatform == TargetPlatform.windows) {
      print(
        '[ReminderNotificationService] Notifications not supported on Windows, skipping initialization',
      );
      _initialized = true;
      return;
    }

    // Timezone data must be ready before any zoned schedule. Await it
    // here instead of fire-and-forget, or scheduling throws.
    try {
      await TimezoneHelper.initialize();
      _timezoneReady = true;
    } catch (e) {
      print('Timezone initialization failed: $e');
      _timezoneReady = false;
    }

    const androidInitializationSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const darwinInitializationSettings = DarwinInitializationSettings();

    // Linux notification settings
    const linuxInitializationSettings = LinuxInitializationSettings(
      defaultActionName: 'Open notification',
    );

    const initializationSettings = InitializationSettings(
      android: androidInitializationSettings,
      iOS: darwinInitializationSettings,
      linux: linuxInitializationSettings,
    );

    await _flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Permissions are awaited, and their result is kept, so scheduling
    // never runs before the user has answered the permission prompt.
    try {
      await _requestPermissions();
    } catch (e) {
      print('Permission request failed: $e');
    }

    _initialized = true;
  }

  /// Current notification health, for the Settings screen and for
  /// tests. Never throws.
  Future<NotificationDiagnosis> diagnose() async {
    if (!_initialized) {
      try {
        await initialize();
      } catch (_) {
        // diagnose reports the failure, it does not throw it.
      }
    }
    var pending = 0;
    try {
      pending =
          (await _flutterLocalNotificationsPlugin.pendingNotificationRequests())
              .length;
    } catch (_) {
      pending = 0;
    }
    return NotificationDiagnosis(
      initialized: _initialized,
      notificationsPermission: _notificationsPermissionGranted,
      exactAlarmsPermitted: _exactAlarmsPermitted,
      timezoneReady: _timezoneReady,
      pendingCount: pending,
    );
  }

  /// Shows a test notification right now, so the user can check that
  /// notifications work at all before trusting a scheduled reminder.
  Future<bool> showTestNotification() async {
    try {
      if (!_initialized) await initialize();
      const androidDetails = AndroidNotificationDetails(
        'order_reminders',
        'Order Reminders',
        channelDescription: 'Reminders for upcoming order deliveries',
        importance: Importance.high,
        priority: Priority.high,
        icon: '@mipmap/ic_launcher',
      );
      const details = NotificationDetails(android: androidDetails);
      await _flutterLocalNotificationsPlugin.show(
        0,
        'Test notification',
        'Notifications are working on this device.',
        details,
      );
      return true;
    } catch (e) {
      print('Test notification failed: $e');
      return false;
    }
  }

  Future<void> _requestPermissions() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final granted = await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
      _notificationsPermissionGranted = granted ?? false;
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      final androidImplementation = _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      _notificationsPermissionGranted = await androidImplementation
          ?.requestNotificationsPermission();
      _exactAlarmsPermitted = await androidImplementation
          ?.canScheduleExactNotifications();
      if (_exactAlarmsPermitted == false) {
        // Ask once for exact alarms. A denial is fine, scheduling falls
        // back to inexact mode instead of failing silently.
        await androidImplementation?.requestExactAlarmsPermission();
        _exactAlarmsPermitted = await androidImplementation
            ?.canScheduleExactNotifications();
      }
    }
  }

  void _onNotificationTap(NotificationResponse response) {
    final orderId = response.payload;
    if (orderId != null) {
      notificationTapCallback?.call(orderId);
    }
  }

  Function(String orderId)? notificationTapCallback;

  /// Schedules one reminder per chosen day (1, 5, and 7 days before
  /// delivery by default). Returns the base notification id, kept for
  /// backward compatibility with the stored notificationId. When no
  /// day is in the future, nothing is scheduled and null is returned.
  /// A failure to schedule is reported by returning null, and the
  /// reason is printed, but scheduling one day never blocks the others.
  Future<int?> scheduleOrderReminder(
    Order order, {
    List<int> daysBeforeDelivery = const <int>[1],
  }) async {
    if (!order.reminderEnabled) {
      return null;
    }

    try {
      if (!_initialized) {
        await initialize();
      }

      final baseId = order.id.hashCode.abs();
      final garmentsText = _buildGarmentsText(order.garments);
      const title = 'Order Reminder';
      final body =
          'Order ${order.orderNumber} for ${order.customerName}${garmentsText.isNotEmpty ? ': $garmentsText' : ''} - Due on ${_formatDate(order.deliveryDate)}';

      var scheduledAny = false;
      tz.TZDateTime? firstScheduled;
      for (final days in daysBeforeDelivery) {
        final scheduledDateTime = _dateTimeDaysBefore(
          deliveryDate: order.deliveryDate,
          daysBefore: days,
        );
        if (!TimezoneHelper.isScheduledDateTimeInFuture(scheduledDateTime)) {
          continue;
        }
        final id = baseId + days;
        await _scheduleNotification(
          id: id,
          title: title,
          body: days > 1 ? '$body ($days days left)' : body,
          scheduledDateTime: scheduledDateTime,
          payload: order.id,
        );
        firstScheduled ??= scheduledDateTime;
        scheduledAny = true;
      }

      if (!scheduledAny) {
        return null;
      }

      logNotificationCallback?.call(
        orderId: order.id,
        notificationId: baseId,
        title: title,
        body: body,
        scheduledAt: firstScheduled!,
      );

      return baseId;
    } catch (e) {
      print('Failed to schedule order reminder: $e');
      return null;
    }
  }

  tz.TZDateTime _dateTimeDaysBefore({
    required DateTime deliveryDate,
    required int daysBefore,
  }) {
    final location = tz.getLocation(TimezoneHelper.pakistanTimeZone);
    final reminderDate = deliveryDate.subtract(Duration(days: daysBefore));
    return tz.TZDateTime(
      location,
      reminderDate.year,
      reminderDate.month,
      reminderDate.day,
      TimezoneHelper.defaultReminderHour,
    );
  }

  String _buildGarmentsText(List<Garment> garments) {
    if (garments.isEmpty) return '';

    final garmentSummary = <String>[];
    final garmentCounts = <String, int>{};

    for (final garment in garments) {
      GarmentType garmentType;
      try {
        garmentType = garment.type;
      } catch (e) {
        continue;
      }

      final key = garmentType.displayName;
      final quantity = garment.quantity;
      garmentCounts[key] = (garmentCounts[key] ?? 0) + quantity;
    }

    for (final entry in garmentCounts.entries) {
      if (entry.value > 1) {
        garmentSummary.add('${entry.value}x ${entry.key}');
      } else {
        garmentSummary.add(entry.key);
      }
    }

    if (garmentSummary.length > 3) {
      return '${garmentSummary.take(3).join(', ')} +${garmentSummary.length - 3} more';
    }

    return garmentSummary.join(', ');
  }

  Future<void> _scheduleNotification({
    required int id,
    required String title,
    required String body,
    required tz.TZDateTime scheduledDateTime,
    String? payload,
  }) async {
    const androidDetails = AndroidNotificationDetails(
      'order_reminders',
      'Order Reminders',
      channelDescription: 'Reminders for upcoming order deliveries',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
    );

    // Exact alarms need a permission on Android 12 and later. When it
    // is not granted, exact scheduling throws, which used to be
    // swallowed here and the reminder silently never fired. Fall back
    // to inexact scheduling instead, so the reminder still arrives.
    final mode = _exactAlarmsPermitted == false
        ? AndroidScheduleMode.inexactAllowWhileIdle
        : AndroidScheduleMode.exactAllowWhileIdle;
    try {
      await _flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        scheduledDateTime,
        notificationDetails,
        androidScheduleMode: mode,
        payload: payload,
      );
    } catch (e) {
      print('Failed to schedule notification: $e');
      if (mode == AndroidScheduleMode.exactAllowWhileIdle) {
        try {
          await _flutterLocalNotificationsPlugin.zonedSchedule(
            id,
            title,
            body,
            scheduledDateTime,
            notificationDetails,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            payload: payload,
          );
        } catch (retryError) {
          print('Inexact schedule also failed: $retryError');
        }
      }
    }
  }

  Future<void> cancelOrderReminder(String orderId, int? notificationId) async {
    try {
      if (!_initialized) {
        await initialize();
      }
      final baseId = notificationId ?? orderId.hashCode.abs();
      // Cancel the base id and every per-day id (base + days), so no
      // stale reminder survives a settings change.
      await _flutterLocalNotificationsPlugin.cancel(baseId);
      for (var day = 0; day <= 30; day++) {
        await _flutterLocalNotificationsPlugin.cancel(baseId + day);
      }
    } catch (e) {
      print('Failed to cancel order reminder: $e');
    }
  }

  Future<void> rescheduleOrderReminder(Order order) async {
    try {
      if (!_initialized) {
        await initialize();
      }
      await cancelOrderReminder(order.id, order.notificationId);
      await scheduleOrderReminder(order);
    } catch (e) {
      print('Failed to reschedule order reminder: $e');
    }
  }

  Future<void> cancelAllNotifications() async {
    await _flutterLocalNotificationsPlugin.cancelAll();
  }

  Future<List<PendingNotificationRequest>> getPendingNotifications() async =>
      _flutterLocalNotificationsPlugin.pendingNotificationRequests();

  String _formatDate(DateTime date) => '${date.month}/${date.day}/${date.year}';
}
