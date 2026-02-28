import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../../../shared/services/core/performance_logger.dart';
import 'drift_tables.dart';
import 'header_dao.dart';
import 'notification_logs_dao.dart';
import 'open_connection.dart';
import 'orders_dao.dart';
import 'schema_migrations.dart';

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
    onCreate: (m) async {
      await m.createAll();
      await SchemaMigrations.createIndexes(m);
    },
    onUpgrade: (m, from, to) async {
      // Handle schema migrations here
      if (from < 2) {
        // Add missing timestamps to garments table (SQLite: default must be constant)
        await m.issueCustomQuery(
          'ALTER TABLE garments ADD COLUMN created_at INTEGER',
        );
        await m.issueCustomQuery(
          "UPDATE garments SET created_at = (strftime('%s','now') * 1000) WHERE created_at IS NULL",
        );
        await m.issueCustomQuery(
          'ALTER TABLE garments ADD COLUMN updated_at INTEGER',
        );
        await m.issueCustomQuery(
          "UPDATE garments SET updated_at = (strftime('%s','now') * 1000) WHERE updated_at IS NULL",
        );
      }
      if (from < 3) {
        // Add missing columns to attachments table for image support
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN thumbnail_path TEXT',
        );
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN thumbnail_size INTEGER',
        );
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN thumbnail_uploaded INTEGER DEFAULT 0',
        );
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN thumbnail_remote_url TEXT',
        );
        await m.issueCustomQuery(
          "ALTER TABLE attachments ADD COLUMN sync_status TEXT DEFAULT 'pending'",
        );
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN error_message TEXT',
        );
        await m.issueCustomQuery(
          'ALTER TABLE attachments ADD COLUMN retry_count INTEGER DEFAULT 0',
        );
      }
      if (from < 4) {
        // Move measurements from garments to orders table
        await m.issueCustomQuery(
          'ALTER TABLE orders ADD COLUMN measurements TEXT',
        );
        // Note: Existing orders will have null measurements, which is fine
        // Existing garment measurements are not migrated as they're now order-level
      }
      if (from < 5) {
        // Add reminder columns to orders table
        await m.issueCustomQuery(
          'ALTER TABLE orders ADD COLUMN reminder_enabled INTEGER DEFAULT 0',
        );
        await m.issueCustomQuery(
          'ALTER TABLE orders ADD COLUMN reminder_days_before_delivery INTEGER DEFAULT 1',
        );
        await m.issueCustomQuery(
          "ALTER TABLE orders ADD COLUMN reminder_time TEXT DEFAULT '12:00'",
        );
        await m.issueCustomQuery(
          'ALTER TABLE orders ADD COLUMN notification_id INTEGER',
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
          'ALTER TABLE garments ADD COLUMN rate REAL DEFAULT 0',
        );
      }
      if (from < 8) {
        // Migration 8: Add measurements and garmentType columns to garments table
        // NOTE: This migration is now obsolete as garments are stored as JSON in orders.garments
        // Keeping for historical reference but no longer executed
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
            'ALTER TABLE orders ADD COLUMN measurements TEXT',
          );
        }

        // NOTE: Garments table migrations removed as garments are now stored as JSON in orders.garments
        // The garments table is no longer used in the current schema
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
        await SchemaMigrations.createIndexes(m); // Moved from original onUpgrade
      }
      if (from < 13) {
        // Migrate garments from separate table to orders.garments column
        await SchemaMigrations.migrateGarmentsToOrdersColumn(m, this);
      }
    },
    beforeOpen: (details) async {
      Future.microtask(() async {
        try {
          await SchemaMigrations.runSelfHealMigrations(this);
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

  // Clear all data from all tables
  // Clear all data from all tables
  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(orders).go();
      await delete(attachments).go();
      await delete(syncLogs).go();
      await delete(headerCells).go();
      await delete(headerTemplates).go();
      await delete(networkOperationsQueue).go();
      await delete(notificationLogs).go();
      await delete(auditLogs).go();
    });
  }
}
