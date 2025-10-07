import 'dart:convert';
import 'error_handling_service.dart';

import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/widgets.dart';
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

    // Garment types — built-ins first, then owner-scoped
    await testQuery(
      'garment_types (built-ins)',
      supabase
          .from('garment_types')
          .select('id,name')
          .or('is_built_in.eq.true,is_builtin.eq.true'),
    );
    if (userId != null) {
      await testQuery(
        'garment_types (owner)',
        supabase.from('garment_types').select('id,name').eq('owner', userId),
      );
    }

    // Orders — owner scoped
    if (userId != null) {
      await testQuery(
        'orders (owner)',
        supabase.from('orders').select('id').eq('owner', userId),
      );
    }

    // user_settings / app_settings — owner scoped
    if (userId != null) {
      await testQuery(
        'user_settings (owner)',
        supabase.from('user_settings').select('id').eq('owner', userId),
      );
      await testQuery(
        'app_settings (owner)',
        supabase.from('app_settings').select('id').eq('owner', userId),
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
      final garments = await _ordersDao!.getGarmentsByType(oldType.id);

      for (final garment in garments) {
        // Update measurements to match new type
        final updatedMeasurements = <String, String>{};

        // Parse existing measurements from JSON
        Map<String, String> existingMeasurements = {};
        if (garment.measurements != null && garment.measurements!.isNotEmpty) {
          try {
            existingMeasurements = Map<String, String>.from(
              jsonDecode(garment.measurements!),
            );
          } catch (e) {
            // If parsing fails, start with empty map
            existingMeasurements = {};
          }
        }

        // Keep existing measurements that are still valid
        for (final field in newType.measurementFields) {
          if (existingMeasurements.containsKey(field)) {
            updatedMeasurements[field] = existingMeasurements[field]!;
          } else {
            // Add default value for new fields
            updatedMeasurements[field] = '';
          }
        }

        // Update the garment with new type and cleaned measurements
        final updatedGarment = Garment(
          id: garment.id,
          orderId: garment.orderId,
          type: newType.toJson().toString(),
          quantity: garment.quantity,
          measurements: jsonEncode(updatedMeasurements),
          notes: garment.notes,
          createdAt: garment.createdAt,
          updatedAt: garment.updatedAt,
        );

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
      final garments = await _ordersDao!.getGarmentsByType(garmentTypeId);

      if (garments.isNotEmpty) {
        // Convert to "Other" type or delete the garments
        final otherType = GarmentType.other;

        for (final garment in garments) {
          final updatedGarment = Garment(
            id: garment.id,
            orderId: garment.orderId,
            type: otherType.toJson().toString(),
            quantity: garment.quantity,
            measurements: jsonEncode(<String, String>{}), // Clear measurements
            notes: garment.notes,
            createdAt: garment.createdAt,
            updatedAt: garment.updatedAt,
          );

          await _ordersDao!.updateGarment(updatedGarment);
        }
      }

      // Remove from local settings
      final allTypes = SettingsService.getAllGarmentTypes();
      final customTypes = allTypes.where((type) => !type.isBuiltIn).toList();
      customTypes.removeWhere((type) => type.id == garmentTypeId);
      SettingsService.setCustomGarmentTypes(customTypes);

      // Also remove from Supabase
      try {
        await Supabase.instance.client
            .from('garment_types')
            .delete()
            .eq('id', garmentTypeId);
      } catch (e) {
        ErrorHandlingService.handleError(
          'Error deleting garment type from Supabase: $e',
          exception: e,
          type: ErrorType.sync,
          context: 'AppInitializationService.deleteGarmentType',
        );
      }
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
