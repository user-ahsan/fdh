import '../../../features/orders/data/db/app_database.dart';
import '../core/error_handling_service.dart';

class DatabaseIntegrityService {
  final AppDatabase _database;

  DatabaseIntegrityService(this._database);

  Future<IntegrityCheckResult> checkIntegrity() async {
    final issues = <String>[];

    try {
      await _database.customSelect('SELECT 1').get();
    } catch (e) {
      issues.add('Database not accessible: $e');
      return IntegrityCheckResult(isHealthy: false, issues: issues);
    }

    try {
      final orphanedGarments = await _database.customSelect('''
        SELECT COUNT(*) as count FROM garments g
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = g.order_id)
      ''').getSingle();

      final orphanCount = orphanedGarments.read<int>('count');
      if (orphanCount > 0) {
        issues.add('Found $orphanCount orphaned garments');
      }

      final orphanedAttachments = await _database.customSelect('''
        SELECT COUNT(*) as count FROM attachments a
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = a.order_id)
      ''').getSingle();

      final orphanAttachmentCount = orphanedAttachments.read<int>('count');
      if (orphanAttachmentCount > 0) {
        issues.add('Found $orphanAttachmentCount orphaned attachments');
      }

      final invalidStatus = await _database.customSelect('''
        SELECT COUNT(*) as count FROM orders
        WHERE sync_status NOT IN ('pending', 'syncing', 'synced', 'failed')
      ''').getSingle();

      final invalidCount = invalidStatus.read<int>('count');
      if (invalidCount > 0) {
        issues.add('Found $invalidCount orders with invalid sync status');
      }

      final futureDates = await _database.customSelect('''
        SELECT COUNT(*) as count FROM orders
        WHERE order_received_at > datetime('now')
      ''').getSingle();

      final futureCount = futureDates.read<int>('count');
      if (futureCount > 0) {
        issues.add('Found $futureCount orders with future received dates');
      }

      return IntegrityCheckResult(isHealthy: issues.isEmpty, issues: issues);
    } catch (e) {
      issues.add('Integrity check failed: $e');
      return IntegrityCheckResult(isHealthy: false, issues: issues);
    }
  }

  Future<RepairResult> repairDatabase() async {
    final repairs = <String>[];

    try {
      await _database.customStatement('''
        DELETE FROM garments
        WHERE NOT EXISTS (SELECT 1 FROM orders WHERE orders.id = garments.order_id)
      ''');
      repairs.add('Removed orphaned garments');

      await _database.customStatement('''
        DELETE FROM attachments
        WHERE NOT EXISTS (SELECT 1 FROM orders WHERE orders.id = attachments.order_id)
      ''');
      repairs.add('Removed orphaned attachments');

      await _database.customStatement('''
        UPDATE orders
        SET sync_status = 'pending'
        WHERE sync_status NOT IN ('pending', 'syncing', 'synced', 'failed')
      ''');
      repairs.add('Fixed invalid sync statuses');

      return RepairResult(success: true, repairs: repairs);
    } catch (e) {
      return RepairResult(
        success: false,
        repairs: repairs,
        error: e.toString(),
      );
    }
  }

  Future<void> vacuum() async {
    try {
      await _database.customStatement('VACUUM');
    } catch (e) {
      ErrorHandlingService.handleError(
        'Database vacuum failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'DatabaseIntegrityService.vacuum',
      );
    }
  }
}

class IntegrityCheckResult {
  final bool isHealthy;
  final List<String> issues;

  IntegrityCheckResult({required this.isHealthy, required this.issues});
}

class RepairResult {
  final bool success;
  final List<String> repairs;
  final String? error;

  RepairResult({required this.success, required this.repairs, this.error});
}
