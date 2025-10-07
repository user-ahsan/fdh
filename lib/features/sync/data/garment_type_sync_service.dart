import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/core/settings_service.dart';

class GarmentTypeSyncService {
  static final GarmentTypeSyncService _instance =
      GarmentTypeSyncService._internal();
  factory GarmentTypeSyncService() => _instance;
  GarmentTypeSyncService._internal();

  final SupabaseClient _supabase = Supabase.instance.client;

  Future<Map<String, dynamic>?> _findServerTypeBySlug(
    String slug,
    String ownerId,
  ) async {
    try {
      final res = await _supabase
          .from('garment_types')
          .select('id, slug')
          .eq('slug', slug)
          .eq('owner', ownerId)
          .maybeSingle();
      return res;
    } catch (_) {
      return null;
    }
  }

  Future<String> _generateAvailableSlug(String base, String ownerId) async {
    String candidate = base;
    int i = 2;
    while (true) {
      final exists = await _findServerTypeBySlug(candidate, ownerId);
      if (exists == null) return candidate;
      candidate = '${base}-$i';
      i++;
    }
  }

  Future<bool> _isOnline() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return false;
      await _supabase
          .from('garment_types')
          .select('id')
          .or('is_built_in.eq.true')
          .limit(1);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Sync a single garment type to the database
  Future<GarmentTypeSyncResult> syncGarmentType(GarmentType garmentType) async {
    try {
      // Check authentication
      final session = _supabase.auth.currentSession;
      if (session == null) {
        return GarmentTypeSyncResult(
          success: false,
          error: 'User not authenticated',
          garmentType: garmentType,
        );
      }

      // Prepare payload for Supabase
      final bool idIsUuid = _looksLikeUuid(garmentType.id);
      final String slug = _slugify(
        garmentType.name.isNotEmpty
            ? garmentType.name
            : garmentType.displayName,
      );
      final Map<String, dynamic> payload = {
        'name': garmentType.name,
        'slug': slug,
        'display_name': garmentType.displayName,
        'measurement_fields': garmentType.measurementFields,
        'measurement_labels': garmentType.measurementLabels,
        'is_built_in': garmentType.isBuiltIn,
        'is_active': garmentType.isActive,
        'sort_order': garmentType.sortOrder,
        'owner': session.user.id,
        'created_at': DateTime.now().toIso8601String(),
        'updated_at': DateTime.now().toIso8601String(),
      };
      if (idIsUuid) {
        payload['id'] = garmentType.id;
      } else {
        // If a row with this slug already exists for this owner, update it instead of inserting
        final existing = await _findServerTypeBySlug(slug, session.user.id);
        if (existing != null && existing['id'] is String) {
          payload['id'] = existing['id'];
        }
      }

      // Try RPC first, fallback to direct upsert
      dynamic rpcResp;
      // Skip RPC path for garment types because server may require slug and RPC might not populate it
      rpcResp = null;

      if (rpcResp == null || (rpcResp is List && rpcResp.isEmpty)) {
        try {
          rpcResp = await _supabase
              .from('garment_types')
              .upsert(payload, onConflict: 'id')
              .select();
        } on PostgrestException catch (e) {
          // Handle unique slug conflicts by generating an available slug, then retry once
          if (e.code == '23505' &&
              (e.message.contains('slug') ||
                  e.details?.toString().contains('slug') == true)) {
            final uniqueSlug = await _generateAvailableSlug(
              slug,
              session.user.id,
            );
            payload['slug'] = uniqueSlug;
            rpcResp = await _supabase
                .from('garment_types')
                .upsert(payload, onConflict: 'id')
                .select();
          } else {
            return GarmentTypeSyncResult(
              success: false,
              error: e.toString(),
              garmentType: garmentType,
              errorCode: 'REST_UPSERT_FAILED',
              errorDetails: 'Failed to upsert garment_type',
            );
          }
        } catch (e) {
          return GarmentTypeSyncResult(
            success: false,
            error: e.toString(),
            garmentType: garmentType,
            errorCode: 'REST_UPSERT_FAILED',
            errorDetails: 'Failed to upsert garment_type',
          );
        }
      }

      // Update local garment type with server data if needed
      final serverData = rpcResp is List && rpcResp.isNotEmpty
          ? rpcResp.first
          : (rpcResp is Map ? rpcResp : {});
      final syncedGarmentType = garmentType.copyWith(
        // Keep local data but mark as synced
      );

      return GarmentTypeSyncResult(
        success: true,
        garmentType: syncedGarmentType,
        serverId: serverData['id'],
        syncedAt: DateTime.now(),
      );
    } catch (e) {
      String errorMessage = e.toString();
      String? errorCode;
      String? errorDetails;

      // Parse Supabase-specific errors
      if (e.toString().contains('PostgrestException')) {
        errorCode = 'DATABASE_ERROR';
        errorDetails = 'Database operation failed';
      } else if (e.toString().contains('AuthException')) {
        errorCode = 'AUTH_ERROR';
        errorDetails = 'Authentication failed';
      } else if (e.toString().contains('SocketException') ||
          e.toString().contains('TimeoutException')) {
        errorCode = 'NETWORK_ERROR';
        errorDetails = 'Network connection failed';
      } else {
        errorCode = 'UNKNOWN_ERROR';
        errorDetails = 'An unexpected error occurred';
      }

      return GarmentTypeSyncResult(
        success: false,
        error: errorMessage,
        garmentType: garmentType,
        errorCode: errorCode,
        errorDetails: errorDetails,
      );
    }
  }

  /// Delete garment type on server
  Future<GarmentTypeSyncResult> deleteGarmentType(String garmentTypeId) async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) {
        return GarmentTypeSyncResult(
          success: false,
          error: 'User not authenticated',
          garmentType: GarmentType.other,
        );
      }
      // If offline, just report failure; ConnectivityService will retry via bulk sync
      if (!await _isOnline()) {
        return GarmentTypeSyncResult(
          success: false,
          error: 'Offline',
          garmentType: GarmentType.other,
          errorCode: 'NETWORK_ERROR',
        );
      }
      final bool idIsUuid = _looksLikeUuid(garmentTypeId);
      final query = _supabase.from('garment_types').delete();
      if (idIsUuid) {
        await query.eq('id', garmentTypeId).eq('owner', session.user.id);
      } else {
        // Fallback: delete by name for non-uuid ids
        final local = SettingsService.getAllGarmentTypes().firstWhere(
          (t) => t.id == garmentTypeId,
          orElse: () => GarmentType.other,
        );
        await query.eq('name', local.name).eq('owner', session.user.id);
      }

      return GarmentTypeSyncResult(
        success: true,
        garmentType: GarmentType.other,
      );
    } catch (e) {
      return GarmentTypeSyncResult(
        success: false,
        error: e.toString(),
        garmentType: GarmentType.other,
      );
    }
  }

  /// Sync all custom garment types to the database
  Future<List<GarmentTypeSyncResult>> syncAllCustomGarmentTypes() async {
    final customGarmentTypes = SettingsService.getAllGarmentTypes()
        .where((gt) => !gt.isBuiltIn)
        .toList();

    final results = <GarmentTypeSyncResult>[];

    for (final garmentType in customGarmentTypes) {
      final result = await syncGarmentType(garmentType);
      results.add(result);
    }

    return results;
  }

  /// Check sync status of a garment type
  Future<GarmentTypeSyncStatus> getGarmentTypeSyncStatus(
    String garmentTypeId,
  ) async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) {
        return GarmentTypeSyncStatus.notAuthenticated;
      }

      // First check if we can connect to the database
      try {
        await _supabase.from('garment_types').select('id').limit(1);
      } catch (e) {
        // Database connection failed
        return GarmentTypeSyncStatus.error;
      }

      final bool idIsUuid = _looksLikeUuid(garmentTypeId);
      final sel = _supabase.from('garment_types').select('id, updated_at');
      Map<String, dynamic>? response;
      if (idIsUuid) {
        response = await sel
            .eq('id', garmentTypeId)
            .eq('owner', session.user.id)
            .maybeSingle();
      } else {
        final local = SettingsService.getAllGarmentTypes().firstWhere(
          (t) => t.id == garmentTypeId,
          orElse: () => GarmentType.other,
        );
        response = await sel
            .eq('name', local.name)
            .eq('owner', session.user.id)
            .maybeSingle();
      }

      if (response == null) {
        return GarmentTypeSyncStatus.notSynced;
      }

      return GarmentTypeSyncStatus.synced;
    } catch (e) {
      print('Error checking sync status: $e');
      return GarmentTypeSyncStatus.error;
    }
  }

  /// Get sync status for all custom garment types
  Future<Map<String, GarmentTypeSyncStatus>>
  getAllGarmentTypeSyncStatuses() async {
    final customGarmentTypes = SettingsService.getAllGarmentTypes()
        .where((gt) => !gt.isBuiltIn)
        .toList();

    final statuses = <String, GarmentTypeSyncStatus>{};

    for (final garmentType in customGarmentTypes) {
      final status = await getGarmentTypeSyncStatus(garmentType.id);
      statuses[garmentType.id] = status;
    }

    return statuses;
  }
}

bool _looksLikeUuid(String? value) {
  if (value == null) return false;
  final re = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-5][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
  );
  return re.hasMatch(value);
}

String _slugify(String input) {
  final s = input
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
  return s.isEmpty ? 'garment-type' : s;
}

class GarmentTypeSyncResult {
  final bool success;
  final String? error;
  final GarmentType garmentType;
  final String? serverId;
  final DateTime? syncedAt;
  final String? errorCode;
  final String? errorDetails;

  GarmentTypeSyncResult({
    required this.success,
    this.error,
    required this.garmentType,
    this.serverId,
    this.syncedAt,
    this.errorCode,
    this.errorDetails,
  });

  String get displayError {
    if (error == null) return '';
    if (errorCode != null) {
      return '$error (Code: $errorCode)';
    }
    return error!;
  }
}

enum GarmentTypeSyncStatus {
  synced,
  notSynced,
  notAuthenticated,
  error,
  syncing,
}

extension GarmentTypeSyncStatusExtension on GarmentTypeSyncStatus {
  String get displayName {
    switch (this) {
      case GarmentTypeSyncStatus.synced:
        return 'Synced';
      case GarmentTypeSyncStatus.notSynced:
        return 'Not Synced';
      case GarmentTypeSyncStatus.notAuthenticated:
        return 'Not Authenticated';
      case GarmentTypeSyncStatus.error:
        return 'Sync Error';
      case GarmentTypeSyncStatus.syncing:
        return 'Syncing...';
    }
  }

  String get icon {
    switch (this) {
      case GarmentTypeSyncStatus.synced:
        return '✓';
      case GarmentTypeSyncStatus.notSynced:
        return '⚠';
      case GarmentTypeSyncStatus.notAuthenticated:
        return '🔒';
      case GarmentTypeSyncStatus.error:
        return '❌';
      case GarmentTypeSyncStatus.syncing:
        return '⏳';
    }
  }

  Color get color {
    switch (this) {
      case GarmentTypeSyncStatus.synced:
        return Colors.green;
      case GarmentTypeSyncStatus.notSynced:
        return Colors.orange;
      case GarmentTypeSyncStatus.notAuthenticated:
        return Colors.grey;
      case GarmentTypeSyncStatus.error:
        return Colors.red;
      case GarmentTypeSyncStatus.syncing:
        return Colors.blue;
    }
  }
}
