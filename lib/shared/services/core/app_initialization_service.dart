import 'error_handling_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/widgets.dart';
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
      print('🔄 [INIT] Starting app initialization...');

      // 1. Initialize local database (only if not already initialized)
      if (_database == null) {
        print('🗄️ [INIT] Initializing local database...');
        await AppDatabase.ensureInitialized();
        _database = AppDatabase.instance;
        _ordersDao = _database!.ordersDao;
        print('✅ [INIT] Local database initialized');
      } else {
        print('ℹ️ [INIT] Database already initialized, skipping...');
      }

      // 2. Check authentication status
      print('🔍 [INIT] Checking authentication status...');
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        // User not authenticated, skip sync
        print('🚫 [INIT] User not authenticated, skipping data sync');
        return;
      }

      print('✅ [INIT] User authenticated, starting data sync...');
      print('👤 [INIT] User ID: ${session.user.id}');
      print('📧 [INIT] User Email: ${session.user.email}');

      // 2.5. Defer access diagnostics until after first frame to avoid startup jank
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          await _diagnoseSupabaseAccess();
        } catch (e) {
          ErrorHandlingService.handleError(
            'Diagnostics failed: $e',
            exception: e,
            type: ErrorType.application,
            context: 'AppInitializationService._diagnoseSupabaseAccess',
          );
        }
      });

      // 3-5. Full two-way sync via SyncEngine (defer until after first frame)
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        try {
          print('🔁 [INIT] Running full data sync via SyncEngine...');
          final engine = SyncEngine(
            database: _database,
            client: Supabase.instance.client,
          );
          await engine.syncAll();
          print('✅ [INIT] Full data sync completed');
        } catch (e) {
          ErrorHandlingService.handleError(
            'Deferred sync failed: $e',
            exception: e,
            type: ErrorType.sync,
            context: 'AppInitializationService.initialize',
          );
        }
      });

      print('🎉 [INIT] Data sync completed successfully');
    } catch (e) {
      print('❌ [INIT] App initialization error: $e');
      // Log error but don't crash the app
      ErrorHandlingService.handleError(
        'App initialization error: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AppInitializationService.initialize',
      );
    }
  }

  /// Diagnose Supabase access and log precise failures (RLS / schema)
  Future<void> _diagnoseSupabaseAccess() async {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;
    print('🧪 [DIAG] Starting Supabase access diagnostics…');
    print('🧪 [DIAG] Authenticated: ${userId != null}  uid: ${userId ?? '-'}');

    Future<void> testQuery(
      String label,
      PostgrestFilterBuilder<dynamic> builder,
    ) async {
      try {
        final res = await builder.limit(1);
        print('✅ [DIAG] $label OK (${res.length} rows)');
      } on PostgrestException catch (e) {
        print('❌ [DIAG] $label failed | code=${e.code} message=${e.message}');
      } catch (e) {
        print('❌ [DIAG] $label failed | $e');
      }
    }

    // Only test tables that exist in your 3-table structure
    // Orders — owner scoped
    if (userId != null) {
      await testQuery(
        'orders (owner)',
        supabase.from('orders').select('id').eq('owner', userId),
      );
    }

    // user_settings — owner scoped (if table exists)
    if (userId != null) {
      await testQuery(
        'user_settings (owner)',
        supabase.from('user_settings').select('id').eq('owner', userId),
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
