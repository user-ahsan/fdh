import 'error_handling_service.dart';
import 'performance_logger.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/garment_type.dart';
import '../../models/order.dart' as models;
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
      // Get all garments using this type
      if (_ordersDao == null) return;
      final garments = await _ordersDao!.getGarmentsByType(oldType.id);

      for (final garment in garments) {
        // Convert database garment to model garment
        final modelGarment = models.Garment(
          id: garment.id,
          orderId: garment.orderId,
          type: GarmentType.fromString(garment.type),
          quantity: garment.quantity,
          rate: garment.rate,
          notes: garment.notes,
        );

        // Update the garment with new type
        final updatedGarment = modelGarment.copyWith(type: newType);

        // Convert back to database garment and update
        await _ordersDao!.updateGarment(updatedGarment);
      }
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
      // Get all garments using this type
      if (_ordersDao == null) return;
      final garments = await _ordersDao!.getGarmentsByType(garmentTypeId);

      if (garments.isNotEmpty) {
        // Convert to "Other" type or delete the garments
        final otherType = GarmentType.other;

        for (final garment in garments) {
          // Convert database garment to model garment
          final modelGarment = models.Garment(
            id: garment.id,
            orderId: garment.orderId,
            type: GarmentType.fromString(garment.type),
            quantity: garment.quantity,
            rate: garment.rate,
            notes: garment.notes,
          );

          // Update the garment with "Other" type
          final updatedGarment = modelGarment.copyWith(type: otherType);

          // Convert back to database garment and update
          await _ordersDao!.updateGarment(updatedGarment);
        }
      }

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
