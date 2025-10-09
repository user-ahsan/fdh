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

      final syncFutures = <Future<void>>[];

      syncFutures.add(
        Future(() async {
          PerformanceLogger.startTiming('AppInitialization.settingsSync');
          await SettingsService.pullFromRemote();
          PerformanceLogger.endTiming('AppInitialization.settingsSync');
        }).catchError((e) {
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
        }),
      );

      syncFutures.add(
        Future(() async {
          PerformanceLogger.startTiming('AppInitialization.dataSync');
          final engine = SyncEngine(
            database: _database,
            client: Supabase.instance.client,
          );
          await engine.syncAll();
          PerformanceLogger.endTiming('AppInitialization.dataSync');
        }).catchError((e) {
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
        }),
      );

      await Future.wait(syncFutures, eagerError: false);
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
