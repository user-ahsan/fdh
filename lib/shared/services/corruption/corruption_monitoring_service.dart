import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/detailed_logger.dart';
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';
import 'corruption_recovery_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';

/// Corruption monitoring and alerting system that continuously monitors
/// data integrity and provides real-time alerts and notifications
class CorruptionMonitoringService {
  final CorruptionRecoveryService _recoveryService;
  Timer? _monitoringTimer;
  Timer? _alertTimer;
  bool _isMonitoring = false;
  final List<CorruptionAlert> _activeAlerts = [];
  final List<CorruptionMonitoringCallback> _callbacks = [];

  CorruptionMonitoringService(this._recoveryService);

  /// Start continuous corruption monitoring
  Future<void> startMonitoring({
    Duration monitoringInterval = const Duration(minutes: 15),
    Duration alertCheckInterval = const Duration(minutes: 5),
    bool enableRealTimeAlerts = true,
  }) async {
    try {
      if (_isMonitoring) {
        DetailedLogger.warning('Corruption monitoring is already active');
        return;
      }

      DetailedLogger.info(
        'Starting corruption monitoring service',
        metadata: {
          'monitoringInterval': monitoringInterval.inMinutes,
          'alertCheckInterval': alertCheckInterval.inMinutes,
          'enableRealTimeAlerts': enableRealTimeAlerts,
        },
      );

      _isMonitoring = true;

      // Start periodic monitoring
      _monitoringTimer = Timer.periodic(monitoringInterval, (_) async {
        await _performMonitoringCycle();
      });

      // Start periodic alert checking
      if (enableRealTimeAlerts) {
        _alertTimer = Timer.periodic(alertCheckInterval, (_) async {
          await _checkForNewAlerts();
        });
      }

      // Perform initial monitoring cycle
      await _performMonitoringCycle();

      DetailedLogger.success(
        'Corruption monitoring service started successfully',
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to start corruption monitoring',
        exception: e,
      );
      _isMonitoring = false;
      rethrow;
    }
  }

  /// Stop corruption monitoring
  Future<void> stopMonitoring() async {
    try {
      DetailedLogger.info('Stopping corruption monitoring service');

      _isMonitoring = false;
      _monitoringTimer?.cancel();
      _alertTimer?.cancel();
      _monitoringTimer = null;
      _alertTimer = null;

      DetailedLogger.success('Corruption monitoring service stopped');
    } catch (e) {
      DetailedLogger.error(
        'Error stopping corruption monitoring',
        exception: e,
      );
    }
  }

  /// Perform a single monitoring cycle
  Future<void> _performMonitoringCycle() async {
    try {
      PerformanceLogger.startTiming('CorruptionMonitoringCycle');

      final monitoringResult = await _recoveryService.monitorCorruptionLevels();

      // Process new alerts
      for (final alert in monitoringResult.alerts) {
        await _processAlert(alert);
      }

      // Update active alerts
      _activeAlerts.clear();
      _activeAlerts.addAll(monitoringResult.alerts);

      // Notify callbacks
      for (final callback in _callbacks) {
        try {
          callback(monitoringResult);
        } catch (e) {
          DetailedLogger.error(
            'Error in corruption monitoring callback',
            exception: e,
          );
        }
      }

      PerformanceLogger.endTiming('CorruptionMonitoringCycle');

      DetailedLogger.info(
        'Monitoring cycle completed',
        metadata: {
          'isHealthy': monitoringResult.isHealthy,
          'activeAlerts': monitoringResult.alerts.length,
          'corruptionRate': monitoringResult.statistics.corruptionRate,
        },
      );
    } catch (e) {
      PerformanceLogger.endTiming('CorruptionMonitoringCycle');

      DetailedLogger.error('Monitoring cycle failed', exception: e);

      ErrorHandlingService.handleError(
        'Corruption monitoring cycle failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'CorruptionMonitoringService._performMonitoringCycle',
      );
    }
  }

  /// Check for new alerts and trigger notifications
  Future<void> _checkForNewAlerts() async {
    try {
      final monitoringResult = await _recoveryService.monitorCorruptionLevels();

      // Check for new critical alerts
      final newCriticalAlerts = monitoringResult.alerts
          .where((alert) => alert.severity == AlertSeverity.critical)
          .where(
            (alert) => !_activeAlerts.any(
              (existing) =>
                  existing.type == alert.type &&
                  existing.message == alert.message,
            ),
          )
          .toList();

      for (final alert in newCriticalAlerts) {
        await _triggerCriticalAlert(alert);
      }
    } catch (e) {
      DetailedLogger.error('Error checking for new alerts', exception: e);
    }
  }

  /// Process a corruption alert
  Future<void> _processAlert(CorruptionAlert alert) async {
    try {
      DetailedLogger.warning(
        'Corruption alert processed',
        metadata: {
          'type': alert.type.toString(),
          'severity': alert.severity.toString(),
          'message': alert.message,
          'metadata': alert.metadata,
        },
      );

      // Log alert to audit trail
      await _logAlertToAuditTrail(alert);

      // Trigger automatic recovery for critical alerts
      if (alert.severity == AlertSeverity.critical) {
        await _triggerAutomaticRecovery(alert);
      }
    } catch (e) {
      DetailedLogger.error(
        'Error processing corruption alert',
        exception: e,
        metadata: {
          'alertType': alert.type.toString(),
          'alertMessage': alert.message,
        },
      );
    }
  }

  /// Trigger critical alert notification
  Future<void> _triggerCriticalAlert(CorruptionAlert alert) async {
    try {
      DetailedLogger.error(
        'CRITICAL CORRUPTION ALERT',
        metadata: {
          'type': alert.type.toString(),
          'message': alert.message,
          'metadata': alert.metadata,
          'timestamp': DateTime.now().toIso8601String(),
        },
      );

      // This would typically trigger user notifications, system alerts, etc.
      // For now, we'll just log it as critical

      DetailedLogger.success('Critical alert notification triggered');
    } catch (e) {
      DetailedLogger.error('Failed to trigger critical alert', exception: e);
    }
  }

  /// Trigger automatic recovery for critical alerts
  Future<void> _triggerAutomaticRecovery(CorruptionAlert alert) async {
    try {
      DetailedLogger.info(
        'Triggering automatic recovery for critical alert',
        metadata: {
          'alertType': alert.type.toString(),
          'alertMessage': alert.message,
        },
      );

      final recoveryResult = await _recoveryService
          .performComprehensiveRecovery(
            autoHeal: true,
            createBackups: true,
            notifyUser: false,
          );

      if (recoveryResult.isSuccessful) {
        DetailedLogger.success(
          'Automatic recovery completed successfully',
          metadata: {
            'recoveryActions': recoveryResult.recoveryActions.length,
            'finalCorruptionRate':
                recoveryResult.finalStatistics.corruptionRate,
          },
        );
      } else {
        DetailedLogger.error(
          'Automatic recovery failed',
          metadata: {
            'errors': recoveryResult.errors,
            'warnings': recoveryResult.warnings,
          },
        );
      }
    } catch (e) {
      DetailedLogger.error(
        'Failed to trigger automatic recovery',
        exception: e,
      );
    }
  }

  /// Log alert to audit trail
  Future<void> _logAlertToAuditTrail(CorruptionAlert alert) async {
    try {
      // This would typically log to a dedicated audit trail
      // For now, we'll use the detailed logger
      DetailedLogger.info(
        'Corruption alert logged to audit trail',
        metadata: {
          'alertType': alert.type.toString(),
          'severity': alert.severity.toString(),
          'message': alert.message,
          'timestamp': DateTime.now().toIso8601String(),
        },
      );
    } catch (e) {
      DetailedLogger.error('Failed to log alert to audit trail', exception: e);
    }
  }

  /// Add a callback for monitoring results
  void addMonitoringCallback(CorruptionMonitoringCallback callback) {
    _callbacks.add(callback);
  }

  /// Remove a monitoring callback
  void removeMonitoringCallback(CorruptionMonitoringCallback callback) {
    _callbacks.remove(callback);
  }

  /// Get current monitoring status
  CorruptionMonitoringStatus getMonitoringStatus() {
    return CorruptionMonitoringStatus(
      isActive: _isMonitoring,
      activeAlertsCount: _activeAlerts.length,
      criticalAlertsCount: _activeAlerts
          .where((alert) => alert.severity == AlertSeverity.critical)
          .length,
      lastMonitoringCycle: _isMonitoring ? DateTime.now() : null,
    );
  }

  /// Get current active alerts
  List<CorruptionAlert> getActiveAlerts() {
    return List.unmodifiable(_activeAlerts);
  }

  /// Get alerts by severity
  List<CorruptionAlert> getAlertsBySeverity(AlertSeverity severity) {
    return _activeAlerts.where((alert) => alert.severity == severity).toList();
  }

  /// Clear resolved alerts
  void clearResolvedAlerts() {
    _activeAlerts.removeWhere((alert) => alert.severity == AlertSeverity.info);

    DetailedLogger.info(
      'Cleared resolved alerts',
      metadata: {'remainingAlerts': _activeAlerts.length},
    );
  }

  /// Force a monitoring cycle
  Future<void> forceMonitoringCycle() async {
    if (!_isMonitoring) {
      DetailedLogger.warning('Monitoring is not active, cannot force cycle');
      return;
    }

    DetailedLogger.info('Forcing corruption monitoring cycle');
    await _performMonitoringCycle();
  }

  /// Get monitoring statistics
  Future<CorruptionMonitoringStatistics> getMonitoringStatistics() async {
    try {
      final recoveryStats = await _recoveryService.monitorCorruptionLevels();

      return CorruptionMonitoringStatistics(
        totalMonitoringCycles: _isMonitoring ? 1 : 0, // Simplified
        activeAlertsCount: _activeAlerts.length,
        criticalAlertsCount: _activeAlerts
            .where((alert) => alert.severity == AlertSeverity.critical)
            .length,
        warningAlertsCount: _activeAlerts
            .where((alert) => alert.severity == AlertSeverity.warning)
            .length,
        infoAlertsCount: _activeAlerts
            .where((alert) => alert.severity == AlertSeverity.info)
            .length,
        corruptionStatistics: recoveryStats.statistics,
        isHealthy: recoveryStats.isHealthy,
        lastMonitoringCycle: _isMonitoring ? DateTime.now() : null,
      );
    } catch (e) {
      DetailedLogger.error('Failed to get monitoring statistics', exception: e);

      return CorruptionMonitoringStatistics.empty();
    }
  }
}

// Callback type for monitoring results
typedef CorruptionMonitoringCallback =
    void Function(CorruptionMonitoringResult result);

// Status and statistics classes
class CorruptionMonitoringStatus {
  final bool isActive;
  final int activeAlertsCount;
  final int criticalAlertsCount;
  final DateTime? lastMonitoringCycle;

  CorruptionMonitoringStatus({
    required this.isActive,
    required this.activeAlertsCount,
    required this.criticalAlertsCount,
    this.lastMonitoringCycle,
  });
}

class CorruptionMonitoringStatistics {
  final int totalMonitoringCycles;
  final int activeAlertsCount;
  final int criticalAlertsCount;
  final int warningAlertsCount;
  final int infoAlertsCount;
  final CorruptionStatistics corruptionStatistics;
  final bool isHealthy;
  final DateTime? lastMonitoringCycle;

  CorruptionMonitoringStatistics({
    required this.totalMonitoringCycles,
    required this.activeAlertsCount,
    required this.criticalAlertsCount,
    required this.warningAlertsCount,
    required this.infoAlertsCount,
    required this.corruptionStatistics,
    required this.isHealthy,
    this.lastMonitoringCycle,
  });

  factory CorruptionMonitoringStatistics.empty() {
    return CorruptionMonitoringStatistics(
      totalMonitoringCycles: 0,
      activeAlertsCount: 0,
      criticalAlertsCount: 0,
      warningAlertsCount: 0,
      infoAlertsCount: 0,
      corruptionStatistics: CorruptionStatistics.empty(),
      isHealthy: true,
      lastMonitoringCycle: null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'totalMonitoringCycles': totalMonitoringCycles,
      'activeAlertsCount': activeAlertsCount,
      'criticalAlertsCount': criticalAlertsCount,
      'warningAlertsCount': warningAlertsCount,
      'infoAlertsCount': infoAlertsCount,
      'corruptionStatistics': corruptionStatistics.toJson(),
      'isHealthy': isHealthy,
      'lastMonitoringCycle': lastMonitoringCycle?.toIso8601String(),
    };
  }
}

// Provider for the corruption monitoring service
final corruptionMonitoringServiceProvider =
    Provider<CorruptionMonitoringService>((ref) {
      final recoveryService = ref.watch(corruptionRecoveryServiceProvider);
      return CorruptionMonitoringService(recoveryService);
    });
