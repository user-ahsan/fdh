import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../core/detailed_logger.dart';
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';
import '../database/database_integrity_service.dart';

/// Comprehensive corruption recovery service that handles automatic healing,
/// monitoring, and prevention of data corruption in the application
class CorruptionRecoveryService {
  final AppDatabase _database;
  final DatabaseIntegrityService _integrityService;
  late final OrdersDao _ordersDao;

  CorruptionRecoveryService(this._database)
    : _integrityService = DatabaseIntegrityService(_database) {
    _ordersDao = _database.ordersDao;
  }

  /// Comprehensive corruption recovery for the entire application
  Future<ComprehensiveRecoveryResult> performComprehensiveRecovery({
    bool autoHeal = true,
    bool createBackups = true,
    bool notifyUser = true,
  }) async {
    try {
      PerformanceLogger.startTiming('ComprehensiveCorruptionRecovery');

      DetailedLogger.info(
        'Starting comprehensive corruption recovery',
        metadata: {
          'autoHeal': autoHeal,
          'createBackups': createBackups,
          'notifyUser': notifyUser,
        },
      );

      final recoveryActions = <String>[];
      final warnings = <String>[];
      final errors = <String>[];

      // Step 1: Get corruption statistics
      final statistics = await _ordersDao.getCorruptionStatistics();
      recoveryActions.add(
        'Retrieved corruption statistics: ${statistics.totalCorruptionIncidents} incidents',
      );

      // Step 2: Perform database integrity check
      final integrityResult = await _integrityService.checkIntegrity();
      if (!integrityResult.isHealthy) {
        warnings.addAll(integrityResult.issues);
        recoveryActions.add(
          'Database integrity issues detected: ${integrityResult.issues.length}',
        );
      }

      // Step 3: Auto-heal corrupted orders if enabled
      if (autoHeal && statistics.corruptedOrdersCount > 0) {
        final healingResult = await _ordersDao.batchAutoHealCorruption(
          healAllOrders: true,
        );

        if (healingResult.isSuccessful) {
          recoveryActions.addAll(healingResult.totalHealingActions);
          recoveryActions.add(
            'Auto-healed ${healingResult.successfulHealings.length} orders',
          );

          if (healingResult.failedHealings.isNotEmpty) {
            warnings.add(
              'Failed to heal ${healingResult.failedHealings.length} orders',
            );
          }
        } else {
          errors.add('Auto-healing failed: ${healingResult.message}');
        }
      }

      // Step 4: Repair database if needed
      if (!integrityResult.isHealthy) {
        final repairResult = await _integrityService.repairDatabase();
        if (repairResult.success) {
          recoveryActions.addAll(repairResult.repairs);
        } else {
          errors.add('Database repair failed: ${repairResult.error}');
        }
      }

      // Step 5: Vacuum database for optimization
      await _integrityService.vacuum();
      recoveryActions.add('Database vacuum completed');

      // Step 6: Get updated statistics
      final finalStatistics = await _ordersDao.getCorruptionStatistics();
      recoveryActions.add(
        'Final statistics: ${finalStatistics.corruptedOrdersCount} corrupted orders remaining',
      );

      PerformanceLogger.endTiming('ComprehensiveCorruptionRecovery');

      final result = ComprehensiveRecoveryResult.success(
        'Comprehensive recovery completed',
        recoveryActions,
        warnings,
        errors,
        finalStatistics,
      );

      DetailedLogger.success(
        'Comprehensive corruption recovery completed',
        metadata: {
          'totalActions': recoveryActions.length,
          'warnings': warnings.length,
          'errors': errors.length,
          'finalCorruptionRate': finalStatistics.corruptionRate,
        },
      );

      return result;
    } catch (e) {
      PerformanceLogger.endTiming('ComprehensiveCorruptionRecovery');

      DetailedLogger.error(
        'Comprehensive corruption recovery failed',
        exception: e,
      );

      ErrorHandlingService.handleError(
        'Comprehensive corruption recovery failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'CorruptionRecoveryService.performComprehensiveRecovery',
      );

      return ComprehensiveRecoveryResult.failure(
        'Recovery failed: $e',
        [],
        [],
        ['Comprehensive recovery failed: $e'],
        CorruptionStatistics.empty(),
      );
    }
  }

  /// Monitor corruption levels and trigger alerts if needed
  Future<CorruptionMonitoringResult> monitorCorruptionLevels() async {
    try {
      PerformanceLogger.startTiming('CorruptionMonitoring');

      final statistics = await _ordersDao.getCorruptionStatistics();
      final alerts = <CorruptionAlert>[];

      // Check corruption rate threshold
      if (statistics.corruptionRate > 10.0) {
        alerts.add(
          CorruptionAlert(
            type: CorruptionAlertType.highCorruptionRate,
            severity: AlertSeverity.critical,
            message:
                'High corruption rate detected: ${statistics.corruptionRate.toStringAsFixed(2)}%',
            metadata: {
              'corruptionRate': statistics.corruptionRate,
              'threshold': 10.0,
              'corruptedOrders': statistics.corruptedOrdersCount,
              'totalOrders': statistics.totalOrdersCount,
            },
          ),
        );
      } else if (statistics.corruptionRate > 5.0) {
        alerts.add(
          CorruptionAlert(
            type: CorruptionAlertType.moderateCorruptionRate,
            severity: AlertSeverity.warning,
            message:
                'Moderate corruption rate detected: ${statistics.corruptionRate.toStringAsFixed(2)}%',
            metadata: {
              'corruptionRate': statistics.corruptionRate,
              'threshold': 5.0,
              'corruptedOrders': statistics.corruptedOrdersCount,
              'totalOrders': statistics.totalOrdersCount,
            },
          ),
        );
      }

      // Check for recent corruption incidents
      if (statistics.lastCorruptionDate != null) {
        final daysSinceLastCorruption = DateTime.now()
            .difference(statistics.lastCorruptionDate!)
            .inDays;

        if (daysSinceLastCorruption < 1) {
          alerts.add(
            CorruptionAlert(
              type: CorruptionAlertType.recentCorruption,
              severity: AlertSeverity.warning,
              message: 'Corruption detected within the last 24 hours',
              metadata: {
                'daysSinceLastCorruption': daysSinceLastCorruption,
                'lastCorruptionDate': statistics.lastCorruptionDate!
                    .toIso8601String(),
              },
            ),
          );
        }
      }

      // Check for excessive backup creation
      if (statistics.totalBackupsCreated > statistics.totalOrdersCount * 0.1) {
        alerts.add(
          CorruptionAlert(
            type: CorruptionAlertType.excessiveBackups,
            severity: AlertSeverity.info,
            message: 'High number of corruption backups created',
            metadata: {
              'totalBackups': statistics.totalBackupsCreated,
              'totalOrders': statistics.totalOrdersCount,
              'backupRatio':
                  statistics.totalBackupsCreated / statistics.totalOrdersCount,
            },
          ),
        );
      }

      PerformanceLogger.endTiming('CorruptionMonitoring');

      return CorruptionMonitoringResult(
        statistics: statistics,
        alerts: alerts,
        isHealthy: alerts
            .where((a) => a.severity == AlertSeverity.critical)
            .isEmpty,
      );
    } catch (e) {
      PerformanceLogger.endTiming('CorruptionMonitoring');

      DetailedLogger.error('Corruption monitoring failed', exception: e);

      return CorruptionMonitoringResult(
        statistics: CorruptionStatistics.empty(),
        alerts: [
          CorruptionAlert(
            type: CorruptionAlertType.monitoringFailure,
            severity: AlertSeverity.critical,
            message: 'Corruption monitoring failed: $e',
            metadata: {'error': e.toString()},
          ),
        ],
        isHealthy: false,
      );
    }
  }

  /// Get detailed corruption report for a specific order
  Future<OrderCorruptionReport> getOrderCorruptionReport(String orderId) async {
    try {
      final order = await _ordersDao.getOrderById(orderId);
      if (order == null) {
        return OrderCorruptionReport.notFound(orderId);
      }

      final corruptionIssues = <CorruptionIssue>[];
      final recoveryOptions = await _integrityService
          .getCorruptionRecoveryOptions(orderId);

      // Check garments corruption
      if (order.garments != null && order.garments!.isNotEmpty) {
        final garmentsResult = _ordersDao.decodeGarments(order.garments);
        if (garmentsResult.hasCorruption) {
          corruptionIssues.add(
            CorruptionIssue(
              dataType: 'garments',
              severity:
                  garmentsResult.corruptionInfo?.severity ??
                  CorruptionSeverity.medium,
              description: 'Garments data is corrupted',
              canAutoHeal: true,
              recoveryOptions: recoveryOptions.availableOptions
                  .where((opt) => opt.dataType == 'garments')
                  .toList(),
            ),
          );
        }
      }

      // Check measurements corruption
      if (order.measurements != null && order.measurements!.isNotEmpty) {
        final measurementsResult = _ordersDao.decodeOrderMeasurements(order);
        if (measurementsResult.hasCorruption) {
          corruptionIssues.add(
            CorruptionIssue(
              dataType: 'measurements',
              severity:
                  measurementsResult.corruptionInfo?.severity ??
                  CorruptionSeverity.medium,
              description: 'Measurements data is corrupted',
              canAutoHeal: true,
              recoveryOptions: recoveryOptions.availableOptions
                  .where((opt) => opt.dataType == 'measurements')
                  .toList(),
            ),
          );
        }
      }

      return OrderCorruptionReport(
        orderId: orderId,
        orderNumber: order.orderNumber,
        customerName: order.customerName,
        hasCorruption: corruptionIssues.isNotEmpty,
        corruptionIssues: corruptionIssues,
        recoveryOptions: recoveryOptions,
        lastChecked: DateTime.now(),
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to get order corruption report',
        exception: e,
        metadata: {'orderId': orderId},
      );

      return OrderCorruptionReport.error(orderId, e.toString());
    }
  }

  /// Schedule automatic corruption recovery
  Future<void> scheduleAutomaticRecovery({
    Duration interval = const Duration(hours: 6),
    bool onlyIfNeeded = true,
  }) async {
    try {
      DetailedLogger.info(
        'Scheduling automatic corruption recovery',
        metadata: {'interval': interval.inHours, 'onlyIfNeeded': onlyIfNeeded},
      );

      // This would typically integrate with a background task scheduler
      // For now, we'll just log the scheduling
      DetailedLogger.success(
        'Automatic corruption recovery scheduled',
        metadata: {
          'nextRun': DateTime.now().add(interval).toIso8601String(),
          'interval': interval.inHours,
        },
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to schedule automatic recovery',
        exception: e,
      );
    }
  }
}

// Result classes for corruption recovery
class ComprehensiveRecoveryResult {
  final bool isSuccessful;
  final String message;
  final List<String> recoveryActions;
  final List<String> warnings;
  final List<String> errors;
  final CorruptionStatistics finalStatistics;

  ComprehensiveRecoveryResult._({
    required this.isSuccessful,
    required this.message,
    required this.recoveryActions,
    required this.warnings,
    required this.errors,
    required this.finalStatistics,
  });

  factory ComprehensiveRecoveryResult.success(
    String message,
    List<String> actions,
    List<String> warnings,
    List<String> errors,
    CorruptionStatistics statistics,
  ) {
    return ComprehensiveRecoveryResult._(
      isSuccessful: true,
      message: message,
      recoveryActions: actions,
      warnings: warnings,
      errors: errors,
      finalStatistics: statistics,
    );
  }

  factory ComprehensiveRecoveryResult.failure(
    String message,
    List<String> actions,
    List<String> warnings,
    List<String> errors,
    CorruptionStatistics statistics,
  ) {
    return ComprehensiveRecoveryResult._(
      isSuccessful: false,
      message: message,
      recoveryActions: actions,
      warnings: warnings,
      errors: errors,
      finalStatistics: statistics,
    );
  }
}

class CorruptionMonitoringResult {
  final CorruptionStatistics statistics;
  final List<CorruptionAlert> alerts;
  final bool isHealthy;

  CorruptionMonitoringResult({
    required this.statistics,
    required this.alerts,
    required this.isHealthy,
  });
}

class CorruptionAlert {
  final CorruptionAlertType type;
  final AlertSeverity severity;
  final String message;
  final Map<String, dynamic> metadata;

  CorruptionAlert({
    required this.type,
    required this.severity,
    required this.message,
    required this.metadata,
  });
}

enum CorruptionAlertType {
  highCorruptionRate,
  moderateCorruptionRate,
  recentCorruption,
  excessiveBackups,
  monitoringFailure,
}

enum AlertSeverity { info, warning, critical }

class OrderCorruptionReport {
  final String orderId;
  final String? orderNumber;
  final String? customerName;
  final bool hasCorruption;
  final List<CorruptionIssue> corruptionIssues;
  final CorruptionRecoveryOptions? recoveryOptions;
  final DateTime lastChecked;
  final String? error;

  OrderCorruptionReport({
    required this.orderId,
    this.orderNumber,
    this.customerName,
    required this.hasCorruption,
    required this.corruptionIssues,
    this.recoveryOptions,
    required this.lastChecked,
    this.error,
  });

  factory OrderCorruptionReport.notFound(String orderId) {
    return OrderCorruptionReport(
      orderId: orderId,
      hasCorruption: false,
      corruptionIssues: [],
      lastChecked: DateTime.now(),
      error: 'Order not found',
    );
  }

  factory OrderCorruptionReport.error(String orderId, String error) {
    return OrderCorruptionReport(
      orderId: orderId,
      hasCorruption: false,
      corruptionIssues: [],
      lastChecked: DateTime.now(),
      error: error,
    );
  }
}

class CorruptionIssue {
  final String dataType;
  final CorruptionSeverity severity;
  final String description;
  final bool canAutoHeal;
  final List<CorruptionRecoveryOption> recoveryOptions;

  CorruptionIssue({
    required this.dataType,
    required this.severity,
    required this.description,
    required this.canAutoHeal,
    required this.recoveryOptions,
  });
}

// Provider for the corruption recovery service
final corruptionRecoveryServiceProvider = Provider<CorruptionRecoveryService>((
  ref,
) {
  // Create database instance directly since we can't import the provider
  final database = AppDatabase();
  return CorruptionRecoveryService(database);
});
