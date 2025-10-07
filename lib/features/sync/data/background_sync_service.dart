import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
// import 'package:workmanager/workmanager.dart'; // Temporarily disabled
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
    // Background sync is enabled via AppLifecycleManager and ConnectivityManager
    // triggers (no Workmanager dependency). Nothing to initialize here.
    return;

    // try {
    //   await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);

    //   // Register periodic sync task
    //   await Workmanager().registerPeriodicTask(
    //     _syncTaskName,
    //     _syncTaskName,
    //     frequency: _syncInterval,
    //     constraints: Constraints(
    //       networkType: NetworkType.connected,
    //       requiresBatteryNotLow: true,
    //     ),
    //   );
    // } catch (e) {
    //   // Handle Workmanager initialization errors gracefully
    //   ErrorHandlingService.handleError(
    //     'Workmanager initialization failed: $e',
    //     exception: e,
    //     type: ErrorType.application,
    //     context: 'BackgroundSyncService.initialize',
    //   );
    // }
  }

  // Start background sync
  static Future<void> startBackgroundSync() async {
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

    // try {
    //   await Workmanager().registerOneOffTask(
    //     _syncTaskName,
    //     _syncTaskName,
    //     constraints: Constraints(
    //       networkType: NetworkType.connected,
    //       requiresBatteryNotLow: true,
    //     ),
    //   );
    // } catch (e) {
    //   // Fallback to direct sync if Workmanager fails
    //   ErrorHandlingService.handleError(
    //     'Workmanager task registration failed: $e',
    //     exception: e,
    //     type: ErrorType.application,
    //     context: 'BackgroundSyncService.startBackgroundSync',
    //   );
    //   await performBackgroundSync();
    // }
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

// Background task callback (temporarily disabled)
@pragma('vm:entry-point')
void callbackDispatcher() {
  // Workmanager temporarily disabled
  ErrorHandlingService.handleError(
    'Background task callback disabled (temporarily disabled)',
    type: ErrorType.application,
    context: 'BackgroundSyncService.callbackDispatcher',
  );
  return;

  // Workmanager().executeTask((task, inputData) async {
  //   switch (task) {
  //     case 'syncOrders':
  //       await BackgroundSyncService.performBackgroundSync();
  //       break;
  //     default:
  //       break;
  //   }
  //   return Future.value(true);
  // });
}

// App lifecycle manager for non-Android platforms
class AppLifecycleManager {
  static Timer? _syncTimer;
  static bool _isAppInForeground = true;

  // Initialize app lifecycle management
  static void initialize() {
    // Start periodic sync when app is in foreground
    _startPeriodicSync();
  }

  // Handle app lifecycle changes
  static void handleAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        _isAppInForeground = true;
        _startPeriodicSync();
        break;
      case AppLifecycleState.paused:
      case AppLifecycleState.inactive:
      case AppLifecycleState.detached:
        _isAppInForeground = false;
        _stopPeriodicSync();
        break;
      case AppLifecycleState.hidden:
        // App is hidden but still running
        break;
    }
  }

  // Start periodic sync
  static void _startPeriodicSync() {
    _stopPeriodicSync(); // Stop existing timer

    _syncTimer = Timer.periodic(const Duration(minutes: 15), (timer) async {
      if (_isAppInForeground) {
        await BackgroundSyncService.performBackgroundSync();
      }
    });
  }

  // Stop periodic sync
  static void _stopPeriodicSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // Public method to stop periodic sync
  static void stopPeriodicSync() {
    _stopPeriodicSync();
  }

  // Dispose resources
  static void dispose() {
    _stopPeriodicSync();
  }
}

// Connectivity manager for automatic sync triggering
class ConnectivityManager {
  static StreamSubscription<ConnectivityResult>? _connectivitySubscription;

  // Initialize connectivity monitoring
  static void initialize() {
    try {
      final stream = Connectivity().onConnectivityChanged;
      _connectivitySubscription = stream.listen(
        (ConnectivityResult result) async {
          if (result != ConnectivityResult.none) {
            await BackgroundSyncService.startBackgroundSync();
          }
        },
        onError: (Object err, StackTrace st) async {
          // Cancel and ignore connectivity errors on desktop platforms
          await _connectivitySubscription?.cancel();
          _connectivitySubscription = null;
        },
        cancelOnError: true,
      );
    } catch (_) {
      // Ignore connectivity monitoring failure
      _connectivitySubscription = null;
    }
  }

  // Dispose connectivity monitoring
  static void dispose() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
  }
}
