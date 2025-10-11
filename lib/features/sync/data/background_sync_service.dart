import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:workmanager/workmanager.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../orders/data/db/app_database.dart';
import 'sync_service.dart';
import '../../../../shared/services/core/error_handling_service.dart';

class BackgroundSyncService {
  static const String _lastSyncKey = 'last_background_sync';
  static const Duration _syncInterval = Duration(minutes: 15);

  // Initialize background sync
  static Future<void> initialize() async {
    try {
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        // Desktop/web: use connectivity-triggered sync only
        return;
      }

      // Mobile platforms: enable WorkManager
      await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

      await Workmanager().registerPeriodicTask(
        'syncOrders',
        'syncOrders',
        frequency: _syncInterval,
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresBatteryNotLow: true,
        ),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 1),
      );

      ErrorHandlingService.handleError(
        'WorkManager initialized successfully',
        type: ErrorType.application,
        context: 'BackgroundSyncService.initialize',
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'WorkManager initialization failed: $e',
        exception: e,
        type: ErrorType.application,
        context: 'BackgroundSyncService.initialize',
      );
    }
  }

  // Start background sync
  static Future<void> startBackgroundSync() async {
    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) {
        ErrorHandlingService.handleError(
          'Background sync disabled, skipping',
          type: ErrorType.application,
          context: 'BackgroundSyncService.startBackgroundSync',
        );
        return;
      }

      // Only use Workmanager on mobile platforms
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        // For desktop/web, just perform sync directly
        await performBackgroundSync();
        return;
      }

      // Workmanager temporarily disabled - perform direct sync
      await performBackgroundSync();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Background sync start failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.startBackgroundSync',
      );
    }
  }

  // Stop background sync
  static Future<void> stopBackgroundSync() async {
    // Only use Workmanager on mobile platforms
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux) {
      // For desktop/web, just stop the periodic timer
      AppLifecycleManager.stopPeriodicSync();
      return;
    }

    // Workmanager temporarily disabled
    ErrorHandlingService.handleError(
      'Background sync stop skipped (temporarily disabled)',
      type: ErrorType.application,
      context: 'BackgroundSyncService.stopBackgroundSync',
    );

    // try {
    //   await Workmanager().cancelAll();
    // } catch (e) {
    //   ErrorHandlingService.handleError(
    //     'Workmanager cancel failed: $e',
    //     exception: e,
    //     type: ErrorType.application,
    //     context: 'BackgroundSyncService.stopBackgroundSync',
    //   );
    // }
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

  // Perform sync in background
  static Future<void> performBackgroundSync() async {
    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) return;

      // Check if sync is needed
      if (!await isSyncNeeded()) return;

      // Check connectivity
      final connectivityResult = await Connectivity().checkConnectivity();
      if (connectivityResult == ConnectivityResult.none) return;

      // Check if user is authenticated
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return;

      // Perform actual sync
      await AppDatabase.ensureInitialized();
      final database = AppDatabase.instance;
      final ordersDao = database.ordersDao;
      final syncService = SyncService(ordersDao, Supabase.instance.client);

      await syncService.syncPendingOrders();
      await setLastSyncTime(DateTime.now());

      ErrorHandlingService.handleError(
        'Background sync completed successfully',
        type: ErrorType.application,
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
    }
  }
}

// Background task callback
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      switch (task) {
        case 'syncOrders':
          await BackgroundSyncService.performBackgroundSync();
          break;
        default:
          break;
      }
      return Future.value(true);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Background task failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.callbackDispatcher',
      );
      return Future.value(false);
    }
  });
}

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
  static StreamSubscription<ConnectivityResult>? _connectivitySubscription;
  static Timer? _debounceTimer;
  static ConnectivityResult? _lastResult;
  static const Duration _debounceDelay = Duration(seconds: 5);

  // Initialize connectivity monitoring
  static void initialize() {
    try {
      final stream = Connectivity().onConnectivityChanged;
      _connectivitySubscription = stream.listen(
        (ConnectivityResult result) async {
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
