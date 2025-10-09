import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import '../../models/order.dart';
import 'timezone_helper.dart';

class ReminderNotificationService {
  static final ReminderNotificationService _instance =
      ReminderNotificationService._internal();

  factory ReminderNotificationService() => _instance;

  ReminderNotificationService._internal();

  final FlutterLocalNotificationsPlugin _flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;

    await TimezoneHelper.initialize();

    const androidInitializationSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    const darwinInitializationSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initializationSettings = InitializationSettings(
      android: androidInitializationSettings,
      iOS: darwinInitializationSettings,
    );

    await _flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    await _requestPermissions();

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
      // Ensure the service is initialized before scheduling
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

      await _scheduleNotification(
        id: notificationId,
        title: 'Order Reminder',
        body:
            'Order ${order.orderNumber} for ${order.customerName} is due tomorrow (${_formatDate(order.deliveryDate)})',
        scheduledDateTime: scheduledDateTime,
        payload: order.id,
      );

      return notificationId;
    } catch (e) {
      // Log the error but don't throw - reminders are not critical
      print('Failed to schedule order reminder: $e');
      return null;
    }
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
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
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
