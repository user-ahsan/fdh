import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../models/order.dart';
import '../../models/garment_type.dart';
import 'timezone_helper.dart';

class ReminderNotificationService {
  static final ReminderNotificationService _instance =
      ReminderNotificationService._internal();

  factory ReminderNotificationService() => _instance;

  ReminderNotificationService._internal();

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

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

    // Initialize timezone in background without blocking
    TimezoneHelper.initialize().catchError((e) {
      print('Timezone initialization failed: $e');
    });

    const androidInitializationSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const darwinInitializationSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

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

    // Request permissions asynchronously without blocking
    _requestPermissions().catchError((e) {
      print('Permission request failed: $e');
    });

    _initialized = true;
  }

  Future<void> _requestPermissions() async {
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      await _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } else if (defaultTargetPlatform == TargetPlatform.android) {
      final androidImplementation = _flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();

      await androidImplementation?.requestNotificationsPermission();
      await androidImplementation?.requestExactAlarmsPermission();
    }
  }

  void _onNotificationTap(NotificationResponse response) {
    final orderId = response.payload;
    if (orderId != null) {
      notificationTapCallback?.call(orderId);
    }
  }

  Function(String orderId)? notificationTapCallback;

  Future<int?> scheduleOrderReminder(Order order) async {
    if (!order.reminderEnabled) {
      return null;
    }

    try {
      if (!_initialized) {
        await initialize();
      }

      final scheduledDateTime = TimezoneHelper.scheduleDateTimeFromDeliveryDate(
        deliveryDate: order.deliveryDate,
      );

      if (!TimezoneHelper.isScheduledDateTimeInFuture(scheduledDateTime)) {
        return null;
      }

      final notificationId = order.id.hashCode.abs();

      final garmentsText = _buildGarmentsText(order.garments);
      final title = 'Order Reminder';
      final body =
          'Order ${order.orderNumber} for ${order.customerName}${garmentsText.isNotEmpty ? ': $garmentsText' : ''} - Due on ${_formatDate(order.deliveryDate)}';

      await _scheduleNotification(
        id: notificationId,
        title: title,
        body: body,
        scheduledDateTime: scheduledDateTime,
        payload: order.id,
      );

      logNotificationCallback?.call(
        orderId: order.id,
        notificationId: notificationId,
        title: title,
        body: body,
        scheduledAt: scheduledDateTime,
      );

      return notificationId;
    } catch (e) {
      print('Failed to schedule order reminder: $e');
      return null;
    }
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

    // Use zonedSchedule for all platforms that support it
    try {
      await _flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        scheduledDateTime,
        notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        payload: payload,
      );
    } catch (e) {
      // Log the error but don't throw - reminders are not critical
      print('Failed to schedule notification: $e');
    }
  }

  Future<void> cancelOrderReminder(String orderId, int? notificationId) async {
    try {
      if (!_initialized) {
        await initialize();
      }
      if (notificationId == null) {
        notificationId = orderId.hashCode.abs();
      }
      await _flutterLocalNotificationsPlugin.cancel(notificationId);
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

  Future<List<PendingNotificationRequest>> getPendingNotifications() async {
    return await _flutterLocalNotificationsPlugin.pendingNotificationRequests();
  }

  String _formatDate(DateTime date) {
    return '${date.month}/${date.day}/${date.year}';
  }
}
