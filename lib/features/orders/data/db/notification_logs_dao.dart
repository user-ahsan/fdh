import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import 'app_database.dart';
import 'drift_tables.dart';

part 'notification_logs_dao.g.dart';

@DriftAccessor(tables: [NotificationLogs, Orders])
class NotificationLogsDao extends DatabaseAccessor<AppDatabase>
    with _$NotificationLogsDaoMixin {
  NotificationLogsDao(AppDatabase db) : super(db);

  Future<void> insertLog(NotificationLogsCompanion log) async {
    await into(notificationLogs).insert(log);
  }

  Future<void> markAsDelivered(String id) async {
    await (update(notificationLogs)..where((t) => t.id.equals(id))).write(
      NotificationLogsCompanion(
        wasDelivered: const Value(true),
        deliveredAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<void> markAsTapped(String id) async {
    await (update(notificationLogs)..where((t) => t.id.equals(id))).write(
      NotificationLogsCompanion(
        wasTapped: const Value(true),
        tappedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Stream<List<NotificationLogWithOrder>> watchAllLogs() {
    final query = select(notificationLogs).join([
      leftOuterJoin(orders, orders.id.equalsExp(notificationLogs.orderId)),
    ])..orderBy([OrderingTerm.desc(notificationLogs.scheduledAt)]);

    return query.watch().map((rows) {
      return rows.map((row) {
        final log = row.readTable(notificationLogs);
        final order = row.readTableOrNull(orders);
        return NotificationLogWithOrder(log: log, order: order);
      }).toList();
    });
  }

  Future<List<NotificationLogWithOrder>> getAllLogs() async {
    final query = select(notificationLogs).join([
      leftOuterJoin(orders, orders.id.equalsExp(notificationLogs.orderId)),
    ])..orderBy([OrderingTerm.desc(notificationLogs.scheduledAt)]);

    final rows = await query.get();
    return rows.map((row) {
      final log = row.readTable(notificationLogs);
      final order = row.readTableOrNull(orders);
      return NotificationLogWithOrder(log: log, order: order);
    }).toList();
  }

  Future<void> deleteLogsForOrder(String orderId) async {
    await (delete(
      notificationLogs,
    )..where((t) => t.orderId.equals(orderId))).go();
  }

  Future<void> deleteLog(String id) async {
    await (delete(notificationLogs)..where((t) => t.id.equals(id))).go();
  }

  Future<NotificationLog> createLog({
    required String orderId,
    required int notificationId,
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    final id = const Uuid().v4();
    final companion = NotificationLogsCompanion(
      id: Value(id),
      orderId: Value(orderId),
      notificationId: Value(notificationId),
      title: Value(title),
      body: Value(body),
      scheduledAt: Value(scheduledAt),
      createdAt: Value(DateTime.now().toUtc()),
    );

    await insertLog(companion);

    return (select(
      notificationLogs,
    )..where((t) => t.id.equals(id))).getSingle();
  }
}

class NotificationLogWithOrder {
  final NotificationLog log;
  final Order? order;

  const NotificationLogWithOrder({required this.log, this.order});
}
