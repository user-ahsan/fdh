import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'app_database.dart';
import '../../../../shared/services/core/detailed_logger.dart';

/// Handles legacy schema migrations and self-healing logic
/// Separated from AppDatabase to keep the main database file clean
class SchemaMigrations {
  /// Migrate garments from the legacy separate table to the JSON column in orders
  /// This is required for users upgrading from versions < 13
  static Future<void> migrateGarmentsToOrdersColumn(Migrator m, AppDatabase db) async {
    try {
      DetailedLogger.db('Starting migration: Garments table to JSON column');
      
      // We need to execute raw SQL because the Garments table class is removed
      final result = await db.customSelect(
        'SELECT * FROM garments',
        readsFrom: {},
      ).get();

      if (result.isEmpty) {
        DetailedLogger.db('No legacy garments found to migrate');
        return;
      }

      // Group garments by order_id
      final garmentsByOrder = <String, List<Map<String, dynamic>>>{};
      
      for (final row in result) {
        final data = row.data;
        final orderId = data['order_id'] as String;
        
        if (!garmentsByOrder.containsKey(orderId)) {
          garmentsByOrder[orderId] = [];
        }
        
        // Convert legacy columns to new JSON structure
        garmentsByOrder[orderId]!.add({
          'id': data['id'],
          'type_id': data['type'] ?? 'unknown', // Map old 'type' string to type_id
          'quantity': data['quantity'] ?? 1,
          'notes': data['notes'],
          'rate': data['price'] ?? 0.0, // Map old 'price' to rate
        });
      }

      // Update orders with JSON data
      for (final entry in garmentsByOrder.entries) {
        final orderId = entry.key;
        final garmentsJson = entry.value;
        
        // We use a raw update to avoid issues with the DAO or strict types during migration
        await db.customUpdate(
          'UPDATE orders SET garments = ? WHERE id = ?',
          variables: [
            Variable.withString(db.typeMapping.mapToSqlVariable(garmentsJson).toString()),
            Variable.withString(orderId),
          ],
          updates: {db.orders},
        );
      }
      
      DetailedLogger.success('Successfully migrated garments for ${garmentsByOrder.length} orders');
      
      // Optional: Drop the old table after successful migration
      // await m.dropTable(garments); 
      
    } catch (e) {
      DetailedLogger.error('Failed to migrate garments', exception: e);
      // Don't rethrow, let the migration continue (data might be accessible via other means)
    }
  }

  /// Self-healing mechanism to fix schema drift (missing columns/tables)
  /// This runs at startup to ensure the SQLite file matches the code definition
  static Future<void> runSelfHealMigrations(AppDatabase db) async {
    try {
      // Check for critical columns in orders table
      final columns = await db.customSelect(
        "PRAGMA table_info(orders)",
        readsFrom: {},
      ).get();
      
      final columnNames = columns.map((row) => row.data['name'] as String).toSet();
      
      // Check for 'garments' column (JSON)
      if (!columnNames.contains('garments')) {
        DetailedLogger.warning('Self-Heal: Adding missing "garments" column to orders');
        await db.customStatement('ALTER TABLE orders ADD COLUMN garments TEXT');
      }
      
      // Check for 'measurements' column (JSON)
      if (!columnNames.contains('measurements')) {
        DetailedLogger.warning('Self-Heal: Adding missing "measurements" column to orders');
        await db.customStatement('ALTER TABLE orders ADD COLUMN measurements TEXT');
      }
      
      // Check for 'remote_id' column
      if (!columnNames.contains('remote_id')) {
        DetailedLogger.warning('Self-Heal: Adding missing "remote_id" column to orders');
        await db.customStatement('ALTER TABLE orders ADD COLUMN remote_id TEXT');
      }

    } catch (e) {
      DetailedLogger.error('Self-healing migration failed', exception: e);
    }
  }
  }

  /// Create performance indexes for better query performance
  static Future<void> createIndexes(Migrator m) async {
    try {
      // Index on orders.updated_at for faster sorting in getAllOrders
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_updated_at ON orders(updated_at)',
      );

      // Index on orders.status for faster filtering in getActiveOrders
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status)',
      );

      // Index on orders.deleted for faster filtering
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_deleted ON orders(deleted)',
      );

      // Index on orders.sync_status for faster filtering in sync operations
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_sync_status ON orders(sync_status)',
      );

      // Index on orders.delivery_date for faster filtering in active orders
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_delivery_date ON orders(delivery_date)',
      );

      // Index on orders.customer_name for faster search
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_customer_name ON orders(customer_name)',
      );

      // Index on orders.order_number for faster search
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_order_number ON orders(order_number)',
      );

      // Index on garments.order_id for faster joins
      // Note: Garments table is removed, but keeping index creation for safety if table exists
      // await m.issueCustomQuery(
      //   'CREATE INDEX IF NOT EXISTS idx_garments_order_id ON garments(order_id)',
      // );

      // Index on attachments.order_id for faster joins
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_attachments_order_id ON attachments(order_id)',
      );

      // Index on sync_logs.order_id for faster sync operations
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_sync_logs_order_id ON sync_logs(order_id)',
      );

      // Index on audit_logs.entity_id for faster audit queries
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_audit_logs_entity_id ON audit_logs(entity_id)',
      );

      // Index on audit_logs.created_at for faster audit queries
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at)',
      );

      // Index on notification_logs.order_id for faster notification queries
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_notification_logs_order_id ON notification_logs(order_id)',
      );

      // Index on network_operations_queue.status for faster queue operations
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_network_queue_status ON network_operations_queue(status)',
      );

      // Index on network_operations_queue.priority for faster queue operations
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_network_queue_priority ON network_operations_queue(priority)',
      );

      // Composite index for orders queries that filter by status and sort by updated_at
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_status_updated_at ON orders(status, updated_at)',
      );

      // Composite index for orders queries that filter by deleted and sort by updated_at
      await m.issueCustomQuery(
        'CREATE INDEX IF NOT EXISTS idx_orders_deleted_updated_at ON orders(deleted, updated_at)',
      );

      DetailedLogger.db('Performance indexes created successfully');
    } catch (e) {
      DetailedLogger.error('Error creating indexes', exception: e);
      // Don't throw - indexes are optimization, not critical functionality
    }
  }
}
