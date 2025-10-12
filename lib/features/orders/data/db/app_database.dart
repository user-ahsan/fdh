import 'package:drift/drift.dart';
import 'open_connection.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drift_tables.dart';
import 'orders_dao.dart';
import 'header_dao.dart';
import 'notification_logs_dao.dart';
import '../../../../shared/services/core/performance_logger.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Orders,
    Attachments,
    SyncLogs,
    HeaderTemplates,
    HeaderCells,
    NetworkOperationsQueue,
    NotificationLogs,
    AuditLogs,
  ],
  daos: [OrdersDao, HeaderDao, NotificationLogsDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  AppDatabase._internal() : super(openConnection());

  @override
  int get schemaVersion => 13;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
      await _createIndexes(m);
    },
    onUpgrade: (Migrator m, int from, int to) async {
      // Handle schema migrations here
      if (from < 2) {
        // Add missing timestamps to garments table (SQLite: default must be constant)
        await m.issueCustomQuery(
          "ALTER TABLE garments ADD COLUMN created_at INTEGER",
        );
        await m.issueCustomQuery(
          "UPDATE garments SET created_at = (strftime('%s','now') * 1000) WHERE created_at IS NULL",
        );
        await m.issueCustomQuery(
          "ALTER TABLE garments ADD COLUMN updated_at INTEGER",
        );
        await m.issueCustomQuery(
          "UPDATE garments SET updated_at = (strftime('%s','now') * 1000) WHERE updated_at IS NULL",
        );
      }
      if (from < 3) {
        // Add missing columns to attachments table for image support
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN thumbnail_path TEXT",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN thumbnail_size INTEGER",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN thumbnail_uploaded INTEGER DEFAULT 0",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN thumbnail_remote_url TEXT",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN sync_status TEXT DEFAULT 'pending'",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN error_message TEXT",
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN retry_count INTEGER DEFAULT 0",
        );
      }
      if (from < 4) {
        // Move measurements from garments to orders table
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN measurements TEXT",
        );
        // Note: Existing orders will have null measurements, which is fine
        // Existing garment measurements are not migrated as they're now order-level
      }
      if (from < 5) {
        // Add reminder columns to orders table
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN reminder_enabled INTEGER DEFAULT 0",
        );
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN reminder_days_before_delivery INTEGER DEFAULT 1",
        );
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN reminder_time TEXT DEFAULT '12:00'",
        );
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN notification_id INTEGER",
        );
      }
      if (from < 6) {
        // Add header templates and cells tables
        await m.createTable(headerTemplates);
        await m.createTable(headerCells);
      }
      if (from < 7) {
        // Add rate column to garments table
        await m.issueCustomQuery(
          "ALTER TABLE garments ADD COLUMN rate REAL DEFAULT 0",
        );
      }
      if (from < 8) {
        // Add measurements and garmentType columns to garments table
        // Check if columns exist first to avoid duplicate column errors
        final db = m.database;
        final result = await db
            .customSelect('PRAGMA table_info(garments)')
            .get();
        final existingColumns = result
            .map((row) => row.data['name'] as String)
            .toSet();

        if (!existingColumns.contains('measurements')) {
          await m.issueCustomQuery(
            "ALTER TABLE garments ADD COLUMN measurements TEXT",
          );
        }
        if (!existingColumns.contains('garment_type')) {
          await m.issueCustomQuery(
            "ALTER TABLE garments ADD COLUMN garment_type TEXT",
          );
        }
      }
      if (from < 9) {
        // Migration to ensure local DB matches latest backend structure
        // Add any missing columns that might cause sync errors
        final db = m.database;

        // Check orders table structure
        final ordersResult = await db
            .customSelect('PRAGMA table_info(orders)')
            .get();
        final ordersColumns = ordersResult
            .map((row) => row.data['name'] as String)
            .toSet();

        // Ensure all required fields exist for sync compatibility
        if (!ordersColumns.contains('measurements')) {
          await m.issueCustomQuery(
            "ALTER TABLE orders ADD COLUMN measurements TEXT",
          );
        }

        // Check garments table structure
        final garmentsResult = await db
            .customSelect('PRAGMA table_info(garments)')
            .get();
        final garmentsColumns = garmentsResult
            .map((row) => row.data['name'] as String)
            .toSet();

        // Ensure garments table has all required fields
        if (!garmentsColumns.contains('measurements')) {
          await m.issueCustomQuery(
            "ALTER TABLE garments ADD COLUMN measurements TEXT",
          );
        }
        if (!garmentsColumns.contains('garment_type')) {
          await m.issueCustomQuery(
            "ALTER TABLE garments ADD COLUMN garment_type TEXT",
          );
        }
        if (!garmentsColumns.contains('rate')) {
          await m.issueCustomQuery(
            "ALTER TABLE garments ADD COLUMN rate REAL DEFAULT 0",
          );
        }
      }
      if (from < 10) {
        // Add network operations queue table for resilient sync
        // Note: Run 'dart run build_runner build' to generate the code
        await m.createTable($NetworkOperationsQueueTable(attachedDatabase));
      }
      if (from < 11) {
        // Add notification logs table for tracking notification history
        await m.createTable($NotificationLogsTable(attachedDatabase));
      }
      if (from < 12) {
        // Add performance indexes for better query performance
        await _createIndexes(m);
      }
      if (from < 13) {
        // Migrate garments from separate table to orders.garments JSONB column
        await _migrateGarmentsToOrdersColumn(m);
      }
    },
    beforeOpen: (details) async {
      Future.microtask(() async {
        try {
          await _runSelfHealMigrations();
        } catch (_) {}
      });
    },
  );

  // Singleton pattern
  static AppDatabase? _instance;
  static AppDatabase get instance => _instance ??= AppDatabase._internal();

  static Future<void> ensureInitialized() async {
    PerformanceLogger.startTiming('Database.initialize');
    _instance ??= AppDatabase._internal();
    PerformanceLogger.endTiming('Database.initialize');
  }

  // Safe execute wrapper for error handling
  Future<T> safeExecute<T>(Future<T> Function() operation) async {
    try {
      return await operation();
    } catch (e) {
      // Log error but don't crash the app
      if (kDebugMode) {
        print('Database error: $e');
      }
      rethrow;
    }
  }

  // Close database connection
  @override
  Future<void> close() async {
    try {
      await super.close();
    } catch (e) {
      if (kDebugMode) {
        print('Database close error: $e');
      }
    }
  }

  // Recreate the connection
  static Future<void> resetInstance() async {
    if (_instance != null) {
      await _instance!.close();
      _instance = null;
    }
  }

  Future<void> _runSelfHealMigrations() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedVersion = prefs.getInt('_db_schema_version_cached');
      final migrationsDone = prefs.getBool('_db_self_heal_done') ?? false;
      final lastCheck = prefs.getInt('_db_last_heal_check');
      final now = DateTime.now().millisecondsSinceEpoch;

      if (cachedVersion == schemaVersion &&
          migrationsDone &&
          lastCheck != null &&
          (now - lastCheck) < const Duration(hours: 24).inMilliseconds) {
        return;
      }

      await _performSelfHealMigrations(prefs);
      await prefs.setInt('_db_last_heal_check', now);
    } catch (_) {}
  }

  Future<void> _performSelfHealMigrations(SharedPreferences prefs) async {
    try {
      final tables = ['garments', 'orders', 'attachments'];
      final allColumnInfo = <String, Set<String>>{};

      for (final table in tables) {
        final info = await customSelect('PRAGMA table_info($table)').get();
        allColumnInfo[table] = info
            .map((r) => (r.data['name'] as String).toLowerCase())
            .toSet();
      }

      final garmentsColumns = allColumnInfo['garments']!;
      final ordersColumns = allColumnInfo['orders']!;
      final attachmentColumns = allColumnInfo['attachments']!;

      final migrations = <Future<void>>[];

      if (!garmentsColumns.contains('created_at')) {
        migrations.add(
          customStatement(
            "ALTER TABLE garments ADD COLUMN created_at INTEGER",
          ).then(
            (_) => customStatement(
              "UPDATE garments SET created_at = (strftime('%s','now') * 1000) WHERE created_at IS NULL",
            ),
          ),
        );
      }
      if (!garmentsColumns.contains('updated_at')) {
        migrations.add(
          customStatement(
            "ALTER TABLE garments ADD COLUMN updated_at INTEGER",
          ).then(
            (_) => customStatement(
              "UPDATE garments SET updated_at = (strftime('%s','now') * 1000) WHERE updated_at IS NULL",
            ),
          ),
        );
      }

      if (!ordersColumns.contains('measurements')) {
        migrations.add(
          customStatement("ALTER TABLE orders ADD COLUMN measurements TEXT"),
        );
      }
      if (!ordersColumns.contains('reminder_enabled')) {
        migrations.add(
          customStatement(
            "ALTER TABLE orders ADD COLUMN reminder_enabled INTEGER DEFAULT 0",
          ),
        );
      }
      if (!ordersColumns.contains('reminder_days_before_delivery')) {
        migrations.add(
          customStatement(
            "ALTER TABLE orders ADD COLUMN reminder_days_before_delivery INTEGER DEFAULT 1",
          ),
        );
      }
      if (!ordersColumns.contains('reminder_time')) {
        migrations.add(
          customStatement(
            "ALTER TABLE orders ADD COLUMN reminder_time TEXT DEFAULT '12:00'",
          ),
        );
      }
      if (!ordersColumns.contains('notification_id')) {
        migrations.add(
          customStatement(
            "ALTER TABLE orders ADD COLUMN notification_id INTEGER",
          ),
        );
      }
      if (!ordersColumns.contains('garments')) {
        migrations.add(
          customStatement(
            "ALTER TABLE orders ADD COLUMN garments TEXT DEFAULT '[]'",
          ),
        );
      }

      if (!attachmentColumns.contains('thumbnail_path')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN thumbnail_path TEXT",
          ),
        );
      }
      if (!attachmentColumns.contains('thumbnail_size')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN thumbnail_size INTEGER",
          ),
        );
      }
      if (!attachmentColumns.contains('thumbnail_uploaded')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN thumbnail_uploaded INTEGER DEFAULT 0",
          ),
        );
      }
      if (!attachmentColumns.contains('thumbnail_remote_url')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN thumbnail_remote_url TEXT",
          ),
        );
      }
      if (!attachmentColumns.contains('sync_status')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN sync_status TEXT DEFAULT 'pending'",
          ),
        );
      }
      if (!attachmentColumns.contains('error_message')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN error_message TEXT",
          ),
        );
      }
      if (!attachmentColumns.contains('retry_count')) {
        migrations.add(
          customStatement(
            "ALTER TABLE attachments ADD COLUMN retry_count INTEGER DEFAULT 0",
          ),
        );
      }

      if (migrations.isNotEmpty) {
        await Future.wait(migrations, eagerError: false);
      }

      await prefs.setInt('_db_schema_version_cached', schemaVersion);
      await prefs.setBool('_db_self_heal_done', true);
    } catch (e) {
      if (kDebugMode) {
        print('Self-heal migration error: $e');
      }
    }
  }

  // Public wrapper so services can ensure schema before critical writes
  Future<void> ensureSchemaUpToDate() async {
    await _runSelfHealMigrations();
  }

  // Migrate garments from separate table to orders.garments column
  Future<void> _migrateGarmentsToOrdersColumn(Migrator m) async {
    try {
      // First, add the garments column to orders table
      await m.issueCustomQuery(
        "ALTER TABLE orders ADD COLUMN garments TEXT DEFAULT '[]'",
      );

      // Check if garments table exists before migrating
      final db = m.database;
      final tableExists = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='table' AND name='garments'",
          )
          .get();

      if (tableExists.isNotEmpty) {
        // Migrate existing garments data to orders.garments column
        await m.issueCustomQuery('''
          UPDATE orders SET garments = COALESCE((
            SELECT json_group_array(
              json_object(
                'id', g.id,
                'type', g.type,
                'garmentType', g.garment_type,
                'measurements', g.measurements,
                'quantity', g.quantity,
                'rate', g.rate,
                'notes', g.notes,
                'createdAt', g.created_at,
                'updatedAt', g.updated_at
              )
            )
            FROM garments g
            WHERE g.order_id = orders.id
          ), '[]')
        ''');

        // Drop the garments table after migration
        await m.issueCustomQuery("DROP TABLE garments");
      }

      if (kDebugMode) {
        print(
          '[Migration] Successfully migrated garments to orders.garments column',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        print('[Migration] Error migrating garments: $e');
      }
      // Don't rethrow - migration should continue even if this fails
    }
  }

  // Create performance indexes for better query performance
  Future<void> _createIndexes(dynamic db) async {
    try {
      // Index on orders.updated_at for faster sorting in getAllOrders
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_updated_at ON orders(updated_at)',
      );

      // Index on orders.status for faster filtering in getActiveOrders
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_status ON orders(status)',
      );

      // Index on orders.deleted for faster filtering
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_deleted ON orders(deleted)',
      );

      // Index on orders.sync_status for faster filtering in sync operations
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_sync_status ON orders(sync_status)',
      );

      // Index on orders.delivery_date for faster filtering in active orders
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_delivery_date ON orders(delivery_date)',
      );

      // Index on orders.customer_name for faster search
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_customer_name ON orders(customer_name)',
      );

      // Index on orders.order_number for faster search
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_order_number ON orders(order_number)',
      );

      // Index on garments.order_id for faster joins
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_garments_order_id ON garments(order_id)',
      );

      // Index on attachments.order_id for faster joins
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_attachments_order_id ON attachments(order_id)',
      );

      // Index on sync_logs.order_id for faster sync operations
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_sync_logs_order_id ON sync_logs(order_id)',
      );

      // Index on audit_logs.entity_id for faster audit queries
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_audit_logs_entity_id ON audit_logs(entity_id)',
      );

      // Index on audit_logs.created_at for faster audit queries
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_audit_logs_created_at ON audit_logs(created_at)',
      );

      // Index on notification_logs.order_id for faster notification queries
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_notification_logs_order_id ON notification_logs(order_id)',
      );

      // Index on network_operations_queue.status for faster queue operations
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_network_queue_status ON network_operations_queue(status)',
      );

      // Index on network_operations_queue.priority for faster queue operations
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_network_queue_priority ON network_operations_queue(priority)',
      );

      // Composite index for orders queries that filter by status and sort by updated_at
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_status_updated_at ON orders(status, updated_at)',
      );

      // Composite index for orders queries that filter by deleted and sort by updated_at
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_orders_deleted_updated_at ON orders(deleted, updated_at)',
      );

      print('[AppDatabase] Performance indexes created successfully');
    } catch (e) {
      print('[AppDatabase] Error creating indexes: $e');
      // Don't throw - indexes are optimization, not critical functionality
    }
  }

  // Clear all data from all tables
  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(orders).go();
      await delete(attachments).go();
      await delete(syncLogs).go();
      await delete(headerCells).go();
      await delete(headerTemplates).go();
    });
  }
}
