import 'dart:convert';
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

  /// Get corruption recovery options for a specific order
  Future<CorruptionRecoveryOptions> getCorruptionRecoveryOptions(
    String orderId,
  ) async {
    try {
      final ordersDao = _database.ordersDao;
      final backups = await ordersDao.getCorruptionBackups(orderId);

      final recoveryOptions = <CorruptionRecoveryOption>[];

      // Add options based on available backups
      for (final backup in backups) {
        final dataType = backup['dataType'] as String;
        final corruptionType = backup['corruptionType'] as String?;
        final severity = backup['severity'] as String?;
        final corruptedData = backup['corruptedData'] as String?;

        if (corruptedData != null && corruptedData.isNotEmpty) {
          recoveryOptions.add(
            CorruptionRecoveryOption(
              backupId: backup['backupId'] as String,
              dataType: dataType,
              recoveryType: RecoveryType.manualInspection,
              description: 'Review corrupted $dataType data and manually fix',
              corruptedDataPreview: backup['dataPreview'] as String?,
              canAutoRecover: false,
              riskLevel: _getRiskLevel(severity),
            ),
          );

          // For less severe corruption, offer JSON repair attempts
          if (_isRepairableCorruption(corruptionType)) {
            recoveryOptions.add(
              CorruptionRecoveryOption(
                backupId: backup['backupId'] as String,
                dataType: dataType,
                recoveryType: RecoveryType.attemptedRepair,
                description: 'Attempt to repair $dataType JSON automatically',
                corruptedDataPreview: backup['dataPreview'] as String?,
                canAutoRecover: true,
                riskLevel: RiskLevel.medium,
              ),
            );
          }
        }
      }

      return CorruptionRecoveryOptions(
        orderId: orderId,
        availableOptions: recoveryOptions,
        hasCriticalCorruption: backups.any(
          (b) => b['severity'] == 'CorruptionSeverity.critical',
        ),
        totalBackups: backups.length,
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get corruption recovery options: $e',
        exception: e,
        type: ErrorType.database,
        context: 'DatabaseIntegrityService.getCorruptionRecoveryOptions',
        metadata: {'orderId': orderId},
      );
      return CorruptionRecoveryOptions(
        orderId: orderId,
        availableOptions: [],
        hasCriticalCorruption: false,
        totalBackups: 0,
      );
    }
  }

  /// Attempt to recover corrupted data using available backups
  Future<CorruptionRecoveryResult> recoverCorruptedData({
    required String orderId,
    required String backupId,
    required RecoveryType recoveryType,
  }) async {
    try {
      final ordersDao = _database.ordersDao;
      final backups = await ordersDao.getCorruptionBackups(orderId);

      final backupList = backups
          .where((b) => b['backupId'] == backupId)
          .toList();
      if (backupList.isEmpty) {
        throw Exception('Backup not found: $backupId');
      }
      final backup = backupList.first;

      final corruptedData = backup['corruptedData'] as String?;
      if (corruptedData == null || corruptedData.isEmpty) {
        throw Exception('No corrupted data available in backup');
      }

      final dataType = backup['dataType'] as String;

      switch (recoveryType) {
        case RecoveryType.manualInspection:
          // Return the corrupted data for manual review
          return CorruptionRecoveryResult.success(
            recoveredData: corruptedData,
            recoveryType: recoveryType,
            message: 'Corrupted $dataType data retrieved for manual inspection',
          );

        case RecoveryType.attemptedRepair:
          // Attempt to repair the JSON
          final repairResult = await _attemptJsonRepair(
            corruptedData,
            dataType,
          );
          if (repairResult.isSuccessful) {
            return CorruptionRecoveryResult.success(
              recoveredData: repairResult.repairedData!,
              recoveryType: recoveryType,
              message: 'Successfully repaired $dataType JSON',
            );
          } else {
            return CorruptionRecoveryResult.failure(
              error: repairResult.error!,
              recoveryType: recoveryType,
              message: 'Failed to repair $dataType JSON: ${repairResult.error}',
            );
          }

        case RecoveryType.dataRestoration:
          // This would require more complex logic to restore from backup
          throw UnimplementedError('Data restoration not yet implemented');
      }
    } catch (e) {
      return CorruptionRecoveryResult.failure(
        error: e.toString(),
        recoveryType: recoveryType,
        message: 'Recovery operation failed: $e',
      );
    }
  }

  RiskLevel _getRiskLevel(String? severity) {
    switch (severity) {
      case 'CorruptionSeverity.low':
        return RiskLevel.low;
      case 'CorruptionSeverity.medium':
        return RiskLevel.medium;
      case 'CorruptionSeverity.high':
        return RiskLevel.high;
      case 'CorruptionSeverity.critical':
        return RiskLevel.critical;
      default:
        return RiskLevel.medium;
    }
  }

  bool _isRepairableCorruption(String? corruptionType) {
    switch (corruptionType) {
      case 'CorruptionType.invalidValueType':
      case 'CorruptionType.dataTruncated':
        return true;
      default:
        return false;
    }
  }

  Future<JsonRepairResult> _attemptJsonRepair(
    String corruptedData,
    String dataType,
  ) async {
    try {
      // Basic JSON repair attempts
      String repaired = corruptedData;

      // Attempt 1: Fix common JSON issues
      repaired = repaired
          .replaceAll(RegExp(r',\s*}'), '}') // Remove trailing commas
          .replaceAll(
            RegExp(r',\s*]'),
            ']',
          ); // Remove trailing commas in arrays

      // Attempt 2: Try to parse the repaired JSON
      try {
        if (dataType == 'measurements') {
          jsonDecode(repaired);
        } else if (dataType == 'garments') {
          final decoded = jsonDecode(repaired);
          if (decoded is List) {
            // Validate each garment in the array
            for (final item in decoded) {
              if (item is Map<String, dynamic>) {
                // Basic validation - should have required fields
                if (!item.containsKey('id') || !item.containsKey('type')) {
                  throw Exception('Invalid garment structure');
                }
              } else {
                throw Exception('Invalid garment item type');
              }
            }
          } else {
            throw Exception('Garments data is not an array');
          }
        }

        return JsonRepairResult.success(repaired);
      } catch (parseError) {
        return JsonRepairResult.failure('JSON repair failed: $parseError');
      }
    } catch (e) {
      return JsonRepairResult.failure('Repair attempt failed: $e');
    }
  }
}

// Additional classes for corruption recovery
enum RecoveryType { manualInspection, attemptedRepair, dataRestoration }

enum RiskLevel { low, medium, high, critical }

class CorruptionRecoveryOption {
  final String backupId;
  final String dataType;
  final RecoveryType recoveryType;
  final String description;
  final String? corruptedDataPreview;
  final bool canAutoRecover;
  final RiskLevel riskLevel;

  CorruptionRecoveryOption({
    required this.backupId,
    required this.dataType,
    required this.recoveryType,
    required this.description,
    this.corruptedDataPreview,
    required this.canAutoRecover,
    required this.riskLevel,
  });

  Map<String, dynamic> toJson() {
    return {
      'backupId': backupId,
      'dataType': dataType,
      'recoveryType': recoveryType.toString(),
      'description': description,
      'corruptedDataPreview': corruptedDataPreview,
      'canAutoRecover': canAutoRecover,
      'riskLevel': riskLevel.toString(),
    };
  }
}

class CorruptionRecoveryOptions {
  final String orderId;
  final List<CorruptionRecoveryOption> availableOptions;
  final bool hasCriticalCorruption;
  final int totalBackups;

  CorruptionRecoveryOptions({
    required this.orderId,
    required this.availableOptions,
    required this.hasCriticalCorruption,
    required this.totalBackups,
  });

  bool get canRecover => availableOptions.isNotEmpty;
  bool get needsUserIntervention =>
      hasCriticalCorruption ||
      !availableOptions.any((opt) => opt.canAutoRecover);
}

class CorruptionRecoveryResult {
  final bool isSuccessful;
  final String? recoveredData;
  final RecoveryType recoveryType;
  final String message;
  final String? error;

  CorruptionRecoveryResult._({
    required this.isSuccessful,
    this.recoveredData,
    required this.recoveryType,
    required this.message,
    this.error,
  });

  factory CorruptionRecoveryResult.success({
    String? recoveredData,
    required RecoveryType recoveryType,
    required String message,
  }) {
    return CorruptionRecoveryResult._(
      isSuccessful: true,
      recoveredData: recoveredData,
      recoveryType: recoveryType,
      message: message,
    );
  }

  factory CorruptionRecoveryResult.failure({
    required String error,
    required RecoveryType recoveryType,
    required String message,
  }) {
    return CorruptionRecoveryResult._(
      isSuccessful: false,
      recoveryType: recoveryType,
      message: message,
      error: error,
    );
  }
}

class JsonRepairResult {
  final bool isSuccessful;
  final String? repairedData;
  final String? error;

  JsonRepairResult._({
    required this.isSuccessful,
    this.repairedData,
    this.error,
  });

  factory JsonRepairResult.success(String repairedData) {
    return JsonRepairResult._(isSuccessful: true, repairedData: repairedData);
  }

  factory JsonRepairResult.failure(String error) {
    return JsonRepairResult._(isSuccessful: false, error: error);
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
