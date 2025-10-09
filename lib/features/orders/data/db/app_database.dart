import 'package:drift/drift.dart';
import 'open_connection.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'drift_tables.dart';
import 'orders_dao.dart';
import 'header_dao.dart';
import '../../../../shared/services/core/performance_logger.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Orders,
    Garments,
    Attachments,
    SyncLogs,
    HeaderTemplates,
    HeaderCells,
  ],
  daos: [OrdersDao, HeaderDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(openConnection());

  AppDatabase._internal() : super(openConnection());

  @override
  int get schemaVersion => 9;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (Migrator m) async {
      await m.createAll();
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

    Future.microtask(() async {
      try {
        PerformanceLogger.startTiming('Database.selfHealMigrations');
        await _instance!._runSelfHealMigrations();
        PerformanceLogger.endTiming('Database.selfHealMigrations');
      } catch (e) {
        PerformanceLogger.endTiming(
          'Database.selfHealMigrations',
          context: 'deferred',
        );
        if (kDebugMode) {
          print('Self-heal migrations deferred: $e');
        }
      }
    });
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

      if (cachedVersion == schemaVersion && migrationsDone) {
        return;
      }

      await _performSelfHealMigrations(prefs);
    } catch (_) {}
  }

  Future<void> _performSelfHealMigrations(SharedPreferences prefs) async {
    try {
      final info = await customSelect('PRAGMA table_info(garments)').get();
      final existingColumns = info
          .map((r) => (r.data['name'] as String).toLowerCase())
          .toSet();

      if (!existingColumns.contains('created_at')) {
        await customStatement(
          "ALTER TABLE garments ADD COLUMN created_at INTEGER",
        );
        await customStatement(
          "UPDATE garments SET created_at = (strftime('%s','now') * 1000) WHERE created_at IS NULL",
        );
      }
      if (!existingColumns.contains('updated_at')) {
        await customStatement(
          "ALTER TABLE garments ADD COLUMN updated_at INTEGER",
        );
        await customStatement(
          "UPDATE garments SET updated_at = (strftime('%s','now') * 1000) WHERE updated_at IS NULL",
        );
      }

      // Check orders table for measurements column
      final ordersInfoSelfHeal = await customSelect(
        'PRAGMA table_info(orders)',
      ).get();
      final ordersColumnsSelfHeal = ordersInfoSelfHeal
          .map((r) => (r.data['name'] as String).toLowerCase())
          .toSet();

      if (!ordersColumnsSelfHeal.contains('measurements')) {
        await customStatement(
          "ALTER TABLE orders ADD COLUMN measurements TEXT",
        );
      }

      // Check attachments table for new columns, add if missing
      final attachmentInfo = await customSelect(
        'PRAGMA table_info(attachments)',
      ).get();
      final attachmentColumns = attachmentInfo
          .map((r) => (r.data['name'] as String).toLowerCase())
          .toSet();

      if (!attachmentColumns.contains('thumbnail_path')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN thumbnail_path TEXT",
        );
      }
      if (!attachmentColumns.contains('thumbnail_size')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN thumbnail_size INTEGER",
        );
      }
      if (!attachmentColumns.contains('thumbnail_uploaded')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN thumbnail_uploaded INTEGER DEFAULT 0",
        );
      }
      if (!attachmentColumns.contains('thumbnail_remote_url')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN thumbnail_remote_url TEXT",
        );
      }
      if (!attachmentColumns.contains('sync_status')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN sync_status TEXT DEFAULT 'pending'",
        );
      }
      if (!attachmentColumns.contains('error_message')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN error_message TEXT",
        );
      }
      if (!attachmentColumns.contains('retry_count')) {
        await customStatement(
          "ALTER TABLE attachments ADD COLUMN retry_count INTEGER DEFAULT 0",
        );
      }

      // Check orders table for reminder columns, add if missing
      final ordersInfo = await customSelect('PRAGMA table_info(orders)').get();
      final ordersColumns = ordersInfo
          .map((r) => (r.data['name'] as String).toLowerCase())
          .toSet();

      if (!ordersColumns.contains('reminder_enabled')) {
        await customStatement(
          "ALTER TABLE orders ADD COLUMN reminder_enabled INTEGER DEFAULT 0",
        );
      }
      if (!ordersColumns.contains('reminder_days_before_delivery')) {
        await customStatement(
          "ALTER TABLE orders ADD COLUMN reminder_days_before_delivery INTEGER DEFAULT 1",
        );
      }
      if (!ordersColumns.contains('reminder_time')) {
        await customStatement(
          "ALTER TABLE orders ADD COLUMN reminder_time TEXT DEFAULT '12:00'",
        );
      }
      if (!ordersColumns.contains('notification_id')) {
        await customStatement(
          "ALTER TABLE orders ADD COLUMN notification_id INTEGER",
        );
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

  // Clear all data from all tables
  Future<void> clearAllData() async {
    await transaction(() async {
      await delete(orders).go();
      await delete(garments).go();
      await delete(attachments).go();
      await delete(syncLogs).go();
      await delete(headerCells).go();
      await delete(headerTemplates).go();
    });
  }
}
