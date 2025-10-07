import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'reminder_notification_service.dart';

final reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((ref) {
      return ReminderNotificationService();
    });
