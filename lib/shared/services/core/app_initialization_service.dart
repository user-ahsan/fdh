import 'error_handling_service.dart';
import 'performance_logger.dart';
import 'detailed_logger.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/garment_type.dart';
import 'settings_service.dart';
import 'sync_engine.dart';

class AppInitializationService {
  static final AppInitializationService _instance =
      AppInitializationService._internal();
  factory AppInitializationService() => _instance;
  AppInitializationService._internal();

  AppDatabase? _database;
  OrdersDao? _ordersDao;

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
  Future<void> initialize() async {
    try {
      PerformanceLogger.startTiming('AppInitialization.total');

      _database = AppDatabase.instance;
      _ordersDao = _database!.ordersDao;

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
}
