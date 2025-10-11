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

  // Mutex to prevent concurrent background syncs
  static bool _syncInProgress = false;
  static DateTime? _lastSyncAttempt;

  // Cache initialization state to avoid expensive re-initialization
  static bool _hasInitialized = false;
  static DateTime? _lastInitTime;

  // Startup phase tracking to prevent sync during critical startup
  static bool _isStartupPhase = true;

  // Initialize background sync
  static Future<void> initialize() async {
    // Skip if initialized in last 10 minutes (avoid redundant WorkManager setup)
    if (_hasInitialized && _lastInitTime != null) {
      final elapsed = DateTime.now().difference(_lastInitTime!);
      if (elapsed.inMinutes < 10) {
        print(
          '[BackgroundSyncService] Skipping re-initialization (recently initialized ${elapsed.inSeconds}s ago)',
        );
        return;
      }
    }
    try {
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        // Desktop/web: use connectivity-triggered sync only
        print(
          '[BackgroundSyncService] Desktop/web platform detected, using connectivity-triggered sync',
        );
        _hasInitialized = true;
        _lastInitTime = DateTime.now();
        return;
      }

      // Mobile platforms: enable WorkManager
      print(
        '[BackgroundSyncService] Initializing WorkManager for mobile platform',
      );

      // Ensure WorkManager is properly initialized
      await Workmanager().initialize(
        callbackDispatcher,
        isInDebugMode: kDebugMode, // Use debug mode in debug builds
      );

      // Cancel any existing tasks first
      await Workmanager().cancelAll();

      // Register the periodic task with improved constraints
      await Workmanager().registerPeriodicTask(
        'syncOrders',
        'syncOrders',
        frequency: _syncInterval,
        constraints: Constraints(
          networkType: NetworkType.connected,
          requiresBatteryNotLow: true,
          requiresCharging: false, // Allow sync even when not charging
          requiresDeviceIdle: false, // Allow sync when device is in use
        ),
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 1),
        initialDelay: const Duration(
          minutes: 5,
        ), // Increased delay to avoid startup conflicts
      );

      print(
        '[BackgroundSyncService] WorkManager periodic task registered successfully',
      );

      // Also register a one-off task for immediate sync needs
      await Workmanager().registerOneOffTask(
        'immediateSync',
        'immediateSync',
        constraints: Constraints(networkType: NetworkType.connected),
      );

      print(
        '[BackgroundSyncService] WorkManager one-off task registered for immediate sync',
      );

      ErrorHandlingService.handleError(
        'WorkManager initialized successfully',
        type: ErrorType.application,
        context: 'BackgroundSyncService.initialize',
      );

      // Mark as initialized
      _hasInitialized = true;
      _lastInitTime = DateTime.now();
    } catch (e) {
      print('[BackgroundSyncService] WorkManager initialization failed: $e');
      ErrorHandlingService.handleError(
        'WorkManager initialization failed: $e',
        exception: e,
        type: ErrorType.application,
        context: 'BackgroundSyncService.initialize',
      );
      // Fallback to connectivity-triggered sync
      print(
        '[BackgroundSyncService] Falling back to connectivity-triggered sync',
      );
    }
  }

  // Start background sync
  static Future<void> startBackgroundSync() async {
    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) {
        print('[BackgroundSyncService] Background sync disabled, skipping');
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
        print(
          '[BackgroundSyncService] Desktop/web platform, performing direct sync',
        );
        await performBackgroundSync();
        return;
      }

      // Mobile platforms: check if WorkManager is available and working
      try {
        // Try to trigger immediate sync via WorkManager
        await Workmanager().registerOneOffTask(
          'immediateSync_${DateTime.now().millisecondsSinceEpoch}',
          'immediateSync',
          constraints: Constraints(networkType: NetworkType.connected),
        );
        print(
          '[BackgroundSyncService] Triggered immediate sync via WorkManager',
        );
      } catch (workManagerError) {
        print(
          '[BackgroundSyncService] WorkManager not available, falling back to direct sync: $workManagerError',
        );
        // Fallback to direct sync if WorkManager fails
        await performBackgroundSync();
      }
    } catch (e) {
      print('[BackgroundSyncService] Background sync start failed: $e');
      ErrorHandlingService.handleError(
        'Background sync start failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.startBackgroundSync',
      );
      // Always attempt direct sync as fallback
      await performBackgroundSync();
    }
  }

  // Stop background sync
  static Future<void> stopBackgroundSync() async {
    try {
      // Only use Workmanager on mobile platforms
      if (kIsWeb ||
          defaultTargetPlatform == TargetPlatform.windows ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.linux) {
        // For desktop/web, just stop the periodic timer
        print(
          '[BackgroundSyncService] Desktop/web platform, stopping periodic sync',
        );
        AppLifecycleManager.stopPeriodicSync();
        return;
      }

      // Mobile platforms: cancel WorkManager tasks
      print('[BackgroundSyncService] Cancelling WorkManager tasks');

      try {
        await Workmanager().cancelAll();
        print(
          '[BackgroundSyncService] All WorkManager tasks cancelled successfully',
        );
      } catch (e) {
        print('[BackgroundSyncService] Failed to cancel WorkManager tasks: $e');
        ErrorHandlingService.handleError(
          'Workmanager cancel failed: $e',
          exception: e,
          type: ErrorType.application,
          context: 'BackgroundSyncService.stopBackgroundSync',
        );
      }

      // Clear last sync time to force fresh sync on next start
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_lastSyncKey);

      print('[BackgroundSyncService] Background sync stopped successfully');
    } catch (e) {
      print('[BackgroundSyncService] Error stopping background sync: $e');
      ErrorHandlingService.handleError(
        'Background sync stop failed: $e',
        exception: e,
        type: ErrorType.application,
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
  static Future<void> performBackgroundSync() async {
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

    // Debounce - don't sync if last attempt was less than 15 seconds ago
    final now = DateTime.now();
    if (_lastSyncAttempt != null &&
        now.difference(_lastSyncAttempt!) < const Duration(seconds: 15)) {
      print(
        '[BackgroundSyncService] Sync debounced, too soon since last attempt',
      );
      return;
    }

    _syncInProgress = true;
    _lastSyncAttempt = now;

    try {
      // Check if background sync is enabled
      if (!await isBackgroundSyncEnabled()) return;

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
    } finally {
      _syncInProgress = false;
    }
  }
}

// Background task callback
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      print('[BackgroundSyncService] Executing background task: $task');

      // Check if Supabase is already initialized before attempting initialization
      bool supabaseInitialized = false;
      try {
        // Try to access Supabase instance - if it doesn't throw, it's initialized
        final _ = Supabase.instance.client;
        supabaseInitialized = true;
        print('[BackgroundSyncService] Supabase already initialized');
      } catch (_) {
        // Not initialized yet
      }

      // Only initialize if not already done
      if (!supabaseInitialized) {
        try {
          await Supabase.initialize(
            url: 'https://wvyufvouxqhmzaakvaca.supabase.co',
            anonKey:
                'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Ind2eXVmdm91eHFobXphYWt2YWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc5MjI5NDUsImV4cCI6MjA3MzQ5ODk0NX0.yQ15Eb1L-xy6lSLQbIfLhzDLn1xFwIvjshyR7mpNCio',
          );
          print(
            '[BackgroundSyncService] Supabase initialized in background isolate',
          );
        } catch (e) {
          print('[BackgroundSyncService] Supabase initialization failed: $e');
          // Continue anyway - might still work
        }
      }

      // Initialize ErrorHandlingService
      await ErrorHandlingService.initialize();

      switch (task) {
        case 'syncOrders':
          print('[BackgroundSyncService] Executing periodic sync');
          await BackgroundSyncService.performBackgroundSync();
          break;
        case 'immediateSync':
          print('[BackgroundSyncService] Executing immediate sync');
          await BackgroundSyncService.performBackgroundSync();
          break;
        default:
          print('[BackgroundSyncService] Unknown task: $task');
          break;
      }

      print('[BackgroundSyncService] Background task completed successfully');
      return Future.value(true);
    } catch (e) {
      print('[BackgroundSyncService] Background task failed: $e');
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
  static StreamSubscription<List<ConnectivityResult>>?
  _connectivitySubscription;
  static Timer? _debounceTimer;
  static ConnectivityResult? _lastResult;
  static const Duration _debounceDelay = Duration(seconds: 5);

  // Initialize connectivity monitoring
  static void initialize() {
    try {
      final stream = Connectivity().onConnectivityChanged;
      _connectivitySubscription = stream.listen(
        (List<ConnectivityResult> results) async {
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
