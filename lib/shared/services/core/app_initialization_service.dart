import 'error_handling_service.dart';
import 'performance_logger.dart';
import 'detailed_logger.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/garment_type.dart';
import '../../providers/corruption_notifier.dart';
import 'settings_service.dart';
import 'sync_engine.dart';

class AppInitializationService {
  static final AppInitializationService _instance =
      AppInitializationService._internal();
  factory AppInitializationService() => _instance;
  AppInitializationService._internal();

  late AppDatabase _database;

  // Sync remote settings in background (non-blocking)
  void _syncRemoteSettingsInBackground() {
    // Fire and forget - don't await to avoid blocking startup
    SettingsService.pullFromRemote(skipFileDownloads: true).catchError((e) {
      print('[AppInitializationService] Background settings sync failed: $e');
      // Don't throw - app continues with local data
    });
  }

  // Check for and download cloud files in background (non-blocking)
  void _checkAndDownloadCloudFilesInBackground() {
    // Check if current local paths are cloud URLs that need downloading
    if (SettingsService.businessLogo.startsWith('http') ||
        SettingsService.pdfHeaderPath.startsWith('http')) {
      print('[AppInitializationService] Starting background file downloads');

      // Fire and forget - don't await to avoid blocking startup
      SettingsService.pullFilesFromRemote().catchError((e) {
        print('[AppInitializationService] Background file sync failed: $e');
        // Don't throw - app continues with cloud URLs as placeholders
      });
    }
  }

  /// Initialize the app with proper data synchronization
  Future<void> initialize(WidgetRef ref) async {
    try {
      PerformanceLogger.startTiming('AppInitialization.total');

      _database = AppDatabase.instance;

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        PerformanceLogger.endTiming(
          'AppInitialization.total',
          context: 'no session',
        );
        return;
      }

      PerformanceLogger.startTiming('AppInitialization.settingsSync');
      try {
        // OFFLINE-FIRST: Initialize with local settings immediately
        // Remote sync happens in background and enhances local data

        // Pull remote settings in background (don't block UI)
        _syncRemoteSettingsInBackground();

        // Check for cloud files that need downloading (also in background)
        _checkAndDownloadCloudFilesInBackground();

        PerformanceLogger.endTiming('AppInitialization.settingsSync');
      } catch (e) {
        PerformanceLogger.endTiming(
          'AppInitialization.settingsSync',
          context: 'failed',
        );
        ErrorHandlingService.handleError(
          'Settings sync failed: $e',
          exception: e,
          type: ErrorType.sync,
          context: 'AppInitializationService.initialize.settingsSync',
        );
      }

      PerformanceLogger.startTiming('AppInitialization.dataSync');
      try {
        final engine = SyncEngine(
          database: _database,
          client: Supabase.instance.client,
        );
        await engine.syncAll();
        PerformanceLogger.endTiming('AppInitialization.dataSync');
      } catch (e) {
        PerformanceLogger.endTiming(
          'AppInitialization.dataSync',
          context: 'failed',
        );
        ErrorHandlingService.handleError(
          'Background sync failed: $e',
          exception: e,
          type: ErrorType.sync,
          context: 'AppInitializationService.initialize',
        );
      }

      PerformanceLogger.startTiming('AppInitialization.integrityCheck');
      try {
        // Run integrity checks after sync to detect any data corruption
        await _runIntegrityChecks(ref);
        PerformanceLogger.endTiming('AppInitialization.integrityCheck');
      } catch (e) {
        PerformanceLogger.endTiming(
          'AppInitialization.integrityCheck',
          context: 'failed',
        );
        ErrorHandlingService.handleError(
          'Integrity check failed: $e',
          exception: e,
          type: ErrorType.application,
          context: 'AppInitializationService.initialize.integrityCheck',
        );
      }
      PerformanceLogger.endTiming(
        'AppInitialization.total',
        context: 'completed',
      );
    } catch (e) {
      PerformanceLogger.endTiming('AppInitialization.total', context: 'error');
      ErrorHandlingService.handleError(
        'App initialization error: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AppInitializationService.initialize',
      );
    }
  }

  /// Handle garment type changes and update existing garments
  Future<void> handleGarmentTypeChange(
    GarmentType oldType,
    GarmentType newType,
  ) async {
    try {
      // With new structure, garments are embedded in orders
      // We would need to get all orders and update garments within them
      // For now, this is a no-op since garment types are handled differently
      // TODO: Implement order-based garment type updates if needed
      DetailedLogger.info(
        'Garment type change handled (no-op with new structure)',
        metadata: {'oldType': oldType.id, 'newType': newType.id},
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Error handling garment type change: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AppInitializationService.handleGarmentTypeChange',
      );
    }
  }

  /// Delete garment type and handle existing garments
  Future<void> deleteGarmentType(String garmentTypeId) async {
    try {
      // With new structure, garments are embedded in orders
      // We would need to get all orders and update garments within them
      // For now, this is a no-op since garment types are handled differently
      // TODO: Implement order-based garment type deletion if needed
      DetailedLogger.info(
        'Garment type deletion handled (no-op with new structure)',
        metadata: {'garmentTypeId': garmentTypeId},
      );

      // Remove from local settings
      final allTypes = SettingsService.getAllGarmentTypes();
      final customTypes = allTypes.where((type) => !type.isBuiltIn).toList();
      customTypes.removeWhere((type) => type.id == garmentTypeId);
      SettingsService.setCustomGarmentTypes(customTypes);

      // Note: No Supabase sync needed - using built-in garment types only
    } catch (e) {
      ErrorHandlingService.handleError(
        'Error deleting garment type: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AppInitializationService.deleteGarmentType',
      );
    }
  }

  /// Run comprehensive integrity checks to detect data corruption
  Future<void> _runIntegrityChecks(WidgetRef ref) async {
    try {
      DetailedLogger.info('Starting comprehensive data integrity checks');

      final ordersDao = _database.ordersDao;
      int totalCorruptionIncidents = 0;
      int criticalCorruptionIncidents = 0;
      final corruptedOrderIds = <String>[];

      // Check all orders for corruption
      final allOrders = await ordersDao.getAllOrders();

      for (final order in allOrders) {
        bool hasCorruption = false;
        bool hasCriticalCorruption = false;

        // Check garments corruption
        if (order.garments != null && order.garments!.isNotEmpty) {
          final garmentsResult = ordersDao.decodeGarments(order.garments);
          if (garmentsResult.hasCorruption &&
              garmentsResult.corruptionInfo != null) {
            hasCorruption = true;
            if (garmentsResult.corruptionInfo!.severity ==
                CorruptionSeverity.critical) {
              hasCriticalCorruption = true;
            }
          }
        }

        // Check measurements corruption
        if (order.measurements != null && order.measurements!.isNotEmpty) {
          final measurementsResult = ordersDao.decodeOrderMeasurements(order);
          if (measurementsResult.hasCorruption &&
              measurementsResult.corruptionInfo != null) {
            hasCorruption = true;
            if (measurementsResult.corruptionInfo!.severity ==
                CorruptionSeverity.critical) {
              hasCriticalCorruption = true;
            }

            _registerCorruptionIncident(
              ref,
              order.id,
              order.orderNumber,
              'Invalid measurements data detected',
            );
          }
        }

        if (hasCorruption) {
          totalCorruptionIncidents++;
          corruptedOrderIds.add(order.id);

          if (hasCriticalCorruption) {
            criticalCorruptionIncidents++;
          }

          DetailedLogger.warning(
            'Data corruption detected in order ${order.orderNumber}',
            metadata: {
              'orderId': order.id,
              'orderNumber': order.orderNumber,
              'customerName': order.customerName,
              'hasCriticalCorruption': hasCriticalCorruption,
            },
          );
        }
      }

      // Log summary of integrity check results
      if (totalCorruptionIncidents > 0) {
        DetailedLogger.warning(
          'Data integrity check completed - corruption detected',
          metadata: {
            'totalCorruptionIncidents': totalCorruptionIncidents,
            'criticalCorruptionIncidents': criticalCorruptionIncidents,
            'corruptedOrderIds': corruptedOrderIds,
            'totalOrdersChecked': allOrders.length,
            'corruptionRate':
                (totalCorruptionIncidents / allOrders.length * 100)
                    .toStringAsFixed(2) +
                '%',
          },
        );

        // If critical corruption found, this is a serious issue
        if (criticalCorruptionIncidents > 0) {
          ErrorHandlingService.handleError(
            'Critical data corruption detected in $criticalCorruptionIncidents orders',
            type: ErrorType.database,
            context: 'AppInitializationService.integrityCheck',
            metadata: {
              'criticalCorruptionIncidents': criticalCorruptionIncidents,
              'corruptedOrderIds': corruptedOrderIds,
              'totalOrdersChecked': allOrders.length,
            },
          );
        }
      } else {
        DetailedLogger.info(
          'Data integrity check completed - no corruption detected',
          metadata: {'totalOrdersChecked': allOrders.length},
        );
      }

      // Check for orphaned corruption backups
      final recentCorruptionLogs = await ordersDao.getAuditLogs(
        operationType: 'corruption_detected',
        fromDate: DateTime.now().subtract(const Duration(days: 7)),
      );

      if (recentCorruptionLogs.isNotEmpty) {
        DetailedLogger.info(
          'Recent corruption incidents found in audit logs',
          metadata: {
            'recentIncidents': recentCorruptionLogs.length,
            'last7Days': true,
          },
        );

        // Trigger automatic corruption recovery if recent incidents found
        await _triggerAutomaticCorruptionRecovery(
          ref,
          recentCorruptionLogs.length,
        );
      }
    } catch (e) {
      DetailedLogger.error(
        'Integrity check failed: $e',
        exception: e,
        metadata: {'context': 'comprehensive_integrity_check'},
      );
      rethrow;
    }
  }

  /// Trigger automatic corruption recovery during app initialization
  Future<void> _triggerAutomaticCorruptionRecovery(
    WidgetRef ref,
    int recentIncidentsCount,
  ) async {
    try {
      DetailedLogger.info(
        'Triggering automatic corruption recovery during initialization',
        metadata: {'recentIncidents': recentIncidentsCount},
      );

      final ordersDao = _database.ordersDao;

      // Get corruption statistics to determine if recovery is needed
      final statistics = await ordersDao.getCorruptionStatistics();

      if (statistics.corruptedOrdersCount > 0) {
        DetailedLogger.info(
          'Found corrupted orders, starting automatic healing',
          metadata: {
            'corruptedOrdersCount': statistics.corruptedOrdersCount,
            'corruptionRate': statistics.corruptionRate,
          },
        );

        // Perform batch auto-healing
        final healingResult = await ordersDao.batchAutoHealCorruption(
          healAllOrders: true,
        );

        if (healingResult.isSuccessful) {
          DetailedLogger.success(
            'Automatic corruption recovery completed successfully',
            metadata: {
              'healedOrders': healingResult.successfulHealings.length,
              'failedHealings': healingResult.failedHealings.length,
              'totalActions': healingResult.totalHealingActions.length,
            },
          );

          // Register successful recovery incidents
          for (final orderId in healingResult.successfulHealings) {
            _registerCorruptionIncident(
              ref,
              orderId,
              'Unknown', // Order number not available in batch result
              'Automatic corruption recovery completed during app initialization',
            );
          }
        } else {
          DetailedLogger.error(
            'Automatic corruption recovery failed',
            metadata: {
              'error': healingResult.message,
              'failedOrders': healingResult.failedHealings.length,
            },
          );
        }
      } else {
        DetailedLogger.info('No corrupted orders found, skipping recovery');
      }
    } catch (e) {
      DetailedLogger.error(
        'Failed to trigger automatic corruption recovery',
        exception: e,
        metadata: {'recentIncidents': recentIncidentsCount},
      );

      ErrorHandlingService.handleError(
        'Automatic corruption recovery failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'AppInitializationService._triggerAutomaticCorruptionRecovery',
      );
    }
  }

  void _registerCorruptionIncident(
    WidgetRef ref,
    String orderId,
    String orderNumber,
    String issueDescription,
  ) {
    final incident = CorruptionIncident(
      orderId: orderId,
      orderNumber: orderNumber,
      issueDescription: issueDescription,
      resolution: 'Auto-fixed: Corrupted data cleared and set to null',
      detectedAt: DateTime.now(),
      wasAutoHealed: true,
    );
    ref.read(corruptionNotifierProvider.notifier).addIncident(incident);
  }
}
