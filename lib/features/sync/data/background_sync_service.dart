import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../shared/services/core/error_handling_service.dart';
import '../../../../shared/services/core/sync_engine.dart';
import '../../orders/data/db/app_database.dart';
import 'sync_service.dart';

class BackgroundSyncService {
  static const String _lastSyncKey = 'last_background_sync';
  static const Duration _syncInterval = Duration(minutes: 15);

  // Mutex to prevent concurrent background syncs
  static bool _syncInProgress = false;

  // Cache initialization state to avoid expensive re-initialization
  static bool _hasInitialized = false;
  static DateTime? _lastInitTime;

  // Startup phase tracking to prevent sync during critical startup
  static bool _isStartupPhase = true;

  // Initialize background sync.
  //
  // No WorkManager is used here. WorkManager failed in testing and
  // does not work universally across platforms. Sync now runs as one
  // Dart service while the app is alive (UnifiedSyncService), driven
  // by a timer, connectivity changes and app lifecycle events. This
  // method only marks the service initialized so existing callers
  // keep working.
  static Future<void> initialize() async {
    // Skip if initialized in last 10 minutes (avoid redundant setup)
    if (_hasInitialized && _lastInitTime != null) {
      final elapsed = DateTime.now().difference(_lastInitTime!);
      if (elapsed.inMinutes < 10) {
        print(
          '[BackgroundSyncService] Skipping re-initialization (recently initialized ${elapsed.inSeconds}s ago)',
        );
        return;
      }
    }
    print(
      '[BackgroundSyncService] Dart sync only, no WorkManager. Sync is driven by UnifiedSyncService (timer, connectivity, lifecycle).',
    );
    _hasInitialized = true;
    _lastInitTime = DateTime.now();
  }

  // Start background sync
  static Future<void> startBackgroundSync() async {
    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) {
        print('[BackgroundSyncService] Background sync disabled, skipping');
        ErrorHandlingService.handleError(
          'Background sync disabled, skipping',
          context: 'BackgroundSyncService.startBackgroundSync',
        );
        return;
      }

      // Try direct sync instantly for Instagram-like responsiveness
      // We do this concurrently so it doesn't block, giving us instant results if app is active
      Future.microtask(performBackgroundSync);

      // No WorkManager backup: sync runs in Dart through
      // UnifiedSyncService while the app is alive.
    } catch (e) {
      print('[BackgroundSyncService] Background sync start failed: $e');
      ErrorHandlingService.handleError(
        'Background sync start failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.startBackgroundSync',
      );
    }
  }

  // Stop background sync. No WorkManager tasks exist any more, so
  // this only stops the in-app periodic sync and clears the last
  // sync time to force a fresh sync on the next start.
  static Future<void> stopBackgroundSync() async {
    try {
      AppLifecycleManager.stopPeriodicSync();

      // Clear last sync time to force fresh sync on next start
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSyncKey);

      print('[BackgroundSyncService] Background sync stopped successfully');
    } catch (e) {
      print('[BackgroundSyncService] Error stopping background sync: $e');
      ErrorHandlingService.handleError(
        'Background sync stop failed: $e',
        exception: e,
        context: 'BackgroundSyncService.stopBackgroundSync',
      );
    }
  }

  // Check if background sync is enabled
  static Future<bool> isBackgroundSyncEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool('background_sync_enabled') ?? true;
  }

  // Enable/disable background sync
  static Future<void> setBackgroundSyncEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('background_sync_enabled', enabled);

    if (enabled) {
      await initialize();
    } else {
      await stopBackgroundSync();
    }
  }

  // Get last sync time
  static Future<DateTime?> getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt(_lastSyncKey);
    return timestamp != null
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : null;
  }

  // Set last sync time
  static Future<void> setLastSyncTime(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncKey, time.millisecondsSinceEpoch);
  }

  // Check if sync is needed
  static Future<bool> isSyncNeeded() async {
    final lastSync = await getLastSyncTime();
    if (lastSync == null) return true;

    final now = DateTime.now();
    return now.difference(lastSync) > _syncInterval;
  }

  // Mark startup phase as complete (call after 5 seconds of app launch)
  static void markStartupComplete() {
    _isStartupPhase = false;
    print(
      '[BackgroundSyncService] Startup phase complete, background sync enabled',
    );
  }

  // Perform sync in background
  static Future<void> performBackgroundSync({bool heavy = false}) async {
    // Check if we're still in startup phase
    if (_isStartupPhase) {
      print('[BackgroundSyncService] Startup phase active, skipping sync');
      return;
    }

    // Check if sync is already in progress
    if (_syncInProgress) {
      print('[BackgroundSyncService] Sync already in progress, skipping');
      return;
    }
    _syncInProgress = true;

    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) return;

      // Check if we're still in startup phase
      if (_isStartupPhase) {
        print('[BackgroundSyncService] Startup phase active, skipping sync');
        return;
      }

      // Check if sync is needed
      if (!await isSyncNeeded()) return;

      // Check connectivity
      final connectivityResults = await Connectivity().checkConnectivity();
      final hasConnection = connectivityResults.any(
        (result) =>
            result == ConnectivityResult.wifi ||
            result == ConnectivityResult.mobile ||
            result == ConnectivityResult.ethernet,
      );
      if (!hasConnection) return;

      // Check if user is authenticated
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        print(
          '[BackgroundSyncService] No authenticated session, skipping sync',
        );
        return;
      }

      // Perform actual sync
      await AppDatabase.ensureInitialized();
      final database = AppDatabase.instance;
      final engine = SyncEngine(database: database, client: Supabase.instance.client);

      await engine.syncAll(syncAttachments: heavy);
      if (heavy) {
        final syncService = SyncService(database.ordersDao, Supabase.instance.client);
        await syncService.uploadPendingAttachments();
      }
      await setLastSyncTime(DateTime.now());

      ErrorHandlingService.handleError(
        'Background sync completed successfully',
        context: 'BackgroundSyncService.performBackgroundSync',
      );
    } catch (e) {
      // Log error but don't throw - background tasks should be resilient
      ErrorHandlingService.handleError(
        'Background sync failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.performBackgroundSync',
      );
    } finally {
      _syncInProgress = false;
    }
  }
}

// WorkManager background callback removed. Sync runs only
// in Dart through UnifiedSyncService while the app is alive.

// App lifecycle manager for non-Android platforms
class AppLifecycleManager {
  // Initialize app lifecycle management
  static void initialize() {
    // Lifecycle tracking only - no periodic sync
  }

  // Handle app lifecycle changes
  static void handleAppLifecycleState(AppLifecycleState state) {
    // No-op: lifecycle tracking without periodic sync
  }

  // Public method to stop periodic sync (kept for API compatibility)
  static void stopPeriodicSync() {
    // No-op: periodic sync removed
  }

  // Dispose resources
  static void dispose() {
    // No resources to dispose
  }
}

// Connectivity manager for automatic sync triggering
class ConnectivityManager {
  static StreamSubscription<List<ConnectivityResult>>?
  _connectivitySubscription;
  static Timer? _debounceTimer;
  static ConnectivityResult? _lastResult;
  static const Duration _debounceDelay = Duration(seconds: 1);

  // Initialize connectivity monitoring
  static void initialize() {
    try {
      final stream = Connectivity().onConnectivityChanged;
      _connectivitySubscription = stream.listen(
        (results) async {
          // Use the first result as the primary connectivity status
          final result = results.isNotEmpty
              ? results.first
              : ConnectivityResult.none;

          // Only trigger sync when transitioning from disconnected to connected
          if (result != ConnectivityResult.none &&
              _lastResult == ConnectivityResult.none) {
            _debounceTimer?.cancel();
            _debounceTimer = Timer(_debounceDelay, () async {
              try {
                await BackgroundSyncService.startBackgroundSync();
              } catch (e) {
                ErrorHandlingService.handleError(
                  'Connectivity-triggered sync failed: $e',
                  exception: e,
                  type: ErrorType.sync,
                  context: 'ConnectivityManager.initialize',
                );
              }
            });
          }
          _lastResult = result;
        },
        onError: (Object err, StackTrace st) async {
          ErrorHandlingService.handleError(
            'Connectivity monitoring error: $err',
            exception: err,
            type: ErrorType.network,
            context: 'ConnectivityManager.initialize',
          );
          // Cancel and ignore connectivity errors on desktop platforms
          await _connectivitySubscription?.cancel();
          _connectivitySubscription = null;
        },
        cancelOnError: true,
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Connectivity manager initialization failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityManager.initialize',
      );
      _connectivitySubscription = null;
    }
  }

  // Dispose connectivity monitoring
  static void dispose() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _lastResult = null;
  }
}
