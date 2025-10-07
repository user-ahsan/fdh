import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class TimezoneHelper {
  static bool _initialized = false;
  static const String pakistanTimeZone = 'Asia/Karachi';
  static const int defaultReminderHour = 14;
  static const int defaultReminderMinute = 0;
  static const int defaultDaysBeforeDelivery = 1;

  static Future<void> initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    _initialized = true;
  }

  static tz.TZDateTime convertToTZDateTime(DateTime dateTime) {
    final location = tz.getLocation(pakistanTimeZone);
    return tz.TZDateTime.from(dateTime, location);
  }

  static tz.TZDateTime scheduleDateTimeFromDeliveryDate({
    required DateTime deliveryDate,
  }) {
    final location = tz.getLocation(pakistanTimeZone);

    final reminderDate = deliveryDate.subtract(
      const Duration(days: defaultDaysBeforeDelivery),
    );

    final scheduledDateTime = tz.TZDateTime(
      location,
      reminderDate.year,
      reminderDate.month,
      reminderDate.day,
      defaultReminderHour,
      defaultReminderMinute,
    );

    return scheduledDateTime;
  }

  static bool isScheduledDateTimeInFuture(tz.TZDateTime scheduledDateTime) {
    final location = tz.getLocation(pakistanTimeZone);
    final now = tz.TZDateTime.now(location);
    return scheduledDateTime.isAfter(now);
  }

  static String formatTime() {
    return '2:00 PM';
  }

  static String getTimeString() {
    return '${defaultReminderHour.toString().padLeft(2, '0')}:${defaultReminderMinute.toString().padLeft(2, '0')}';
  }

  static int getDaysBeforeDelivery() {
    return defaultDaysBeforeDelivery;
  }
}
