import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'reminder_notification_service.dart';
import '../../../features/orders/data/db/notification_logs_dao.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../providers/providers.dart';

final reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((ref) {
      return ReminderNotificationService();
    });

final notificationLogsDaoProvider = Provider<NotificationLogsDao>((ref) {
  return ref.watch(databaseProvider).notificationLogsDao;
});

final ordersDaoProvider = Provider<OrdersDao>((ref) {
  return ref.watch(databaseProvider).ordersDao;
});

final notificationsStreamProvider =
    StreamProvider<List<NotificationLogWithOrder>>((ref) {
      return ref.watch(notificationLogsDaoProvider).watchAllLogs();
    });

final pendingNotificationsCountProvider = Provider<int>((ref) {
  final asyncLogs = ref.watch(notificationsStreamProvider);
  return asyncLogs.when(
    data: (logs) =>
        logs.where((log) => !log.log.wasDelivered && !log.log.wasTapped).length,
    loading: () => 0,
    error: (_, __) => 0,
  );
});
