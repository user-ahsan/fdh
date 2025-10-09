import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/app_database.dart';
import 'sync_engine.dart';
import 'error_handling_service.dart';
import 'settings_service.dart';
import 'performance_logger.dart';

class ConnectivityService {
  static StreamSubscription<ConnectivityResult>? _connectivitySubscription;
  static Timer? _syncTimer;
  static Timer? _pollTimer; // fallback polling when stream fails
  static bool _isConnected = true;
  static bool _reachabilityOk = true;
  static DateTime? _lastConnectionTime;
  static DateTime? _lastDisconnectionTime;
  static Timer? _debounce;
  static bool _syncInProgress = false;
  static DateTime? _lastSyncAt;
  static final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();
  static Stream<bool> get connectionStream => _connectionController.stream;

  // Initialize connectivity monitoring
  static Future<void> initialize() async {
    try {
      developer.log(
        'Initializing connectivity monitoring...',
        name: 'Connectivity',
      );

      // Check initial connectivity
      final initialResult = await Connectivity().checkConnectivity();
      _isConnected = initialResult != ConnectivityResult.none;
      // Validate with reachability probe
      _reachabilityOk = await _probeReachability();
      if (!_isConnected && _reachabilityOk) {
        _isConnected = true;
      }
      _lastConnectionTime = _isConnected ? DateTime.now() : null;
      _connectionController.add(_isConnected);

      developer.log(
        'Initial connectivity: ${_isConnected ? 'CONNECTED' : 'DISCONNECTED'}',
        name: 'Connectivity',
      );
      developer.log('Connection result: $initialResult', name: 'Connectivity');

      // Start monitoring connectivity changes (guard platform exceptions)
      try {
        final stream = Connectivity().onConnectivityChanged;
        _connectivitySubscription = stream
            .handleError((Object err, StackTrace st) async {
              // Handle platform errors gracefully (e.g., EventChannel activation failure)
              developer.log(
                'Connectivity stream error (handleError): $err',
                name: 'Connectivity',
                error: err,
                stackTrace: st,
              );
              ErrorHandlingService.handleError(
                'Connectivity stream error: $err',
                exception: err,
                type: ErrorType.network,
                context: 'ConnectivityService.initialize.handleError',
              );
              await _connectivitySubscription?.cancel();
              _connectivitySubscription = null;
              _startPollingConnectivity();
              _isConnected = true;
              _connectionController.add(_isConnected);
            })
            .listen(
              (result) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 350), () async {
                  await _handleConnectivityChange(result);
                });
              },
              onError: (Object err, StackTrace st) async {
                // Handle platform errors gracefully (e.g., Windows EventChannel StartListen)
                developer.log(
                  'Connectivity listen error: $err',
                  name: 'Connectivity',
                  error: err,
                  stackTrace: st,
                );
                ErrorHandlingService.handleError(
                  'Connectivity listen error: $err',
                  exception: err,
                  type: ErrorType.network,
                  context: 'ConnectivityService.initialize.listen',
                );
                await _connectivitySubscription?.cancel();
                _connectivitySubscription = null;
                // Fall back to assuming connected and keep periodic sync
                _isConnected = true;
                _connectionController.add(_isConnected);
                // Start polling fallback to avoid further EventChannel usage
                _startPollingConnectivity();
              },
              cancelOnError: true,
            );
        developer.log(
          'Started listening to connectivity changes',
          name: 'Connectivity',
        );
      } on PlatformException catch (e, st) {
        developer.log(
          'Connectivity listen PlatformException: $e',
          name: 'Connectivity',
          error: e,
          stackTrace: st,
          level: 1000,
        );
        ErrorHandlingService.handleError(
          'Connectivity listen PlatformException: $e',
          exception: e,
          type: ErrorType.network,
          context: 'ConnectivityService.initialize',
        );
        // Assume connected and proceed with periodic sync on desktop
        _isConnected = true;
        _connectionController.add(_isConnected);
        _startPollingConnectivity();
      }

      // Start periodic sync when connected
      _startPeriodicSync();
      developer.log(
        'Connectivity service initialized successfully',
        name: 'Connectivity',
      );
    } catch (e) {
      developer.log(
        'Connectivity initialization failed: $e',
        name: 'Connectivity',
        level: 1000,
      );
      // Handle connectivity initialization errors gracefully
      ErrorHandlingService.handleError(
        'Connectivity initialization failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityService.initialize',
      );
      // Assume connected for desktop/web platforms
      _isConnected = true;
      _lastConnectionTime = DateTime.now();
      _startPeriodicSync();
      developer.log(
        'Assuming connected for desktop/web platform',
        name: 'Connectivity',
      );
    }
  }

  // Handle connectivity changes
  static Future<void> _handleConnectivityChange(
    ConnectivityResult result,
  ) async {
    final wasConnected = _isConnected;
    _isConnected = result != ConnectivityResult.none;
    // Cross-check with reachability
    _reachabilityOk = await _probeReachability();
    if (!_isConnected && _reachabilityOk) {
      _isConnected = true;
    }
    _connectionController.add(_isConnected);

    if (!wasConnected && _isConnected) {
      // Connection restored
      _lastConnectionTime = DateTime.now();
      _onConnectionRestored();
    } else if (wasConnected && !_isConnected) {
      // Connection lost
      _lastDisconnectionTime = DateTime.now();
      _onConnectionLost();
    }
  }

  static Future<bool> _probeReachability() async {
    try {
      // Try a lightweight Supabase ping by calling rpc with a non-existent no-op and catch quickly
      await Supabase.instance.client
          .from('orders')
          .select('id')
          .limit(1)
          .maybeSingle();
      return true;
    } catch (_) {
      try {
        // As fallback, check Google DNS (won't add http package; rely on Supabase only per project rules)
        await Supabase.instance.client.auth.getUser();
        return true;
      } catch (_) {
        return false;
      }
    }
  }

  // Handle connection restored
  static Future<void> _onConnectionRestored() async {
    try {
      // Trigger immediate sync
      await _performSync();

      // Restart periodic sync
      _startPeriodicSync();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Error on connection restored: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityService._onConnectionRestored',
      );
    }
  }

  // Handle connection lost
  static void _onConnectionLost() {
    // Stop periodic sync to save battery
    _stopPeriodicSync();
  }

  // Start periodic sync
  static void _startPeriodicSync() {
    developer.log('Starting periodic sync timer...', name: 'Connectivity');
    _stopPeriodicSync(); // Stop existing timer

    // Respect user settings
    final bool enabled = SettingsService.autoSyncEnabled;
    final int minutes = SettingsService.syncIntervalMinutes;
    if (!enabled) {
      developer.log('Auto sync disabled by settings', name: 'Connectivity');
      return;
    }
    final int clamped = minutes < 1 ? 1 : minutes;

    _syncTimer = Timer.periodic(Duration(minutes: clamped), (timer) async {
      if (_isConnected) {
        developer.log('Periodic sync triggered', name: 'Connectivity');
        await _performSync();
      } else {
        developer.log(
          'Skipping periodic sync - not connected',
          name: 'Connectivity',
        );
      }
    });
    developer.log(
      'Periodic sync timer started ($clamped minute intervals)',
      name: 'Connectivity',
    );
  }

  // Stop periodic sync
  static void _stopPeriodicSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  // Start polling connectivity as a fallback when EventChannel stream fails
  static void _startPollingConnectivity() {
    developer.log(
      'Starting polling fallback for connectivity',
      name: 'Connectivity',
    );
    _stopPollingConnectivity();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      try {
        final result = await Connectivity().checkConnectivity();
        await _handleConnectivityChange(result);
      } catch (e, st) {
        developer.log(
          'Polling connectivity failed: $e',
          name: 'Connectivity',
          stackTrace: st,
        );
      }
    });
  }

  static void _stopPollingConnectivity() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  // Perform sync
  static Future<void> _performSync() async {
    PerformanceLogger.startTiming('connectivitySync');

    try {
      // Prevent overlapping syncs and add short cooldown
      final now = DateTime.now();
      if (_syncInProgress) {
        developer.log(
          'Sync skipped: already in progress',
          name: 'Connectivity',
        );
        PerformanceLogger.endTiming(
          'connectivitySync',
          context: 'already in progress',
        );
        return;
      }
      if (_lastSyncAt != null && now.difference(_lastSyncAt!).inMinutes < 2) {
        developer.log('Sync skipped: cooldown active', name: 'Connectivity');
        PerformanceLogger.endTiming(
          'connectivitySync',
          context: 'cooldown active',
        );
        return;
      }
      _syncInProgress = true;
      developer.log('Starting sync process...', name: 'Connectivity');

      // Check if user is authenticated
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        developer.log(
          'User not authenticated, skipping sync',
          name: 'Connectivity',
        );
        PerformanceLogger.endTiming(
          'connectivitySync',
          context: 'not authenticated',
        );
        return;
      }

      developer.log(
        'User authenticated, proceeding with sync',
        name: 'Connectivity',
      );

      // Check if sync is needed
      final syncNeeded = await _isSyncNeeded();
      developer.log('Sync needed: $syncNeeded', name: 'Connectivity');
      if (!syncNeeded) {
        developer.log('No sync needed, skipping', name: 'Connectivity');
        PerformanceLogger.endTiming('connectivitySync', context: 'not needed');
        return;
      }

      // Initialize database and services
      PerformanceLogger.startTiming('databaseInit');
      developer.log(
        'Initializing database and services...',
        name: 'Connectivity',
      );
      await AppDatabase.ensureInitialized();
      final database = AppDatabase.instance;
      PerformanceLogger.endTiming('databaseInit');
      developer.log('Database and services initialized', name: 'Connectivity');

      // Perform full two-way sync via SyncEngine (single-flight inside engine)
      developer.log('Performing sync...', name: 'Connectivity');
      final engine = SyncEngine(
        database: database,
        client: Supabase.instance.client,
      );
      await engine.syncAll();
      developer.log('Sync completed', name: 'Connectivity');

      // Update last sync time
      developer.log('Updating last sync time...', name: 'Connectivity');
      await _setLastSyncTime(DateTime.now());
      developer.log('Last sync time updated', name: 'Connectivity');

      // Don't close database - keep connection alive for app usage
      developer.log(
        'Sync completed, keeping database connection alive',
        name: 'Connectivity',
      );

      PerformanceLogger.endTiming(
        'connectivitySync',
        context: 'completed successfully',
      );
    } catch (e) {
      developer.log('Sync failed: $e', name: 'Connectivity', level: 1000);
      ErrorHandlingService.handleError(
        'Connectivity sync failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'ConnectivityService._performSync',
      );
      PerformanceLogger.endTiming('connectivitySync', context: 'failed: $e');
    } finally {
      _lastSyncAt = DateTime.now();
      _syncInProgress = false;
    }
  }

  // Check if sync is needed
  static Future<bool> _isSyncNeeded() async {
    final lastSync = await _getLastSyncTime();
    if (lastSync == null) return true;

    final now = DateTime.now();
    final int minutes = SettingsService.syncIntervalMinutes;
    final int clamped = minutes < 1 ? 1 : minutes;
    return now.difference(lastSync) > Duration(minutes: clamped);
  }

  // Public: re-apply settings (called after settings change)
  static void applySettings() {
    _startPeriodicSync();
  }

  // Get last sync time
  static Future<DateTime?> _getLastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final timestamp = prefs.getInt('last_connectivity_sync');
    return timestamp != null
        ? DateTime.fromMillisecondsSinceEpoch(timestamp)
        : null;
  }

  // Set last sync time
  static Future<void> _setLastSyncTime(DateTime time) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('last_connectivity_sync', time.millisecondsSinceEpoch);
  }

  // Get connectivity status
  static bool get isConnected => _isConnected;

  // Get connection duration
  static Duration? get connectionDuration {
    if (!_isConnected || _lastConnectionTime == null) return null;
    return DateTime.now().difference(_lastConnectionTime!);
  }

  // Get disconnection duration
  static Duration? get disconnectionDuration {
    if (_isConnected || _lastDisconnectionTime == null) return null;
    return DateTime.now().difference(_lastDisconnectionTime!);
  }

  // Get connectivity type
  static Future<ConnectivityResult> getConnectivityType() async {
    try {
      return await Connectivity().checkConnectivity();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Connectivity check failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityService.getConnectivityType',
      );
      return ConnectivityResult.none;
    }
  }

  // Check if WiFi is connected
  static Future<bool> isWiFiConnected() async {
    final result = await getConnectivityType();
    return result == ConnectivityResult.wifi;
  }

  // Check if mobile data is connected
  static Future<bool> isMobileDataConnected() async {
    final result = await getConnectivityType();
    return result == ConnectivityResult.mobile;
  }

  // Check if ethernet is connected
  static Future<bool> isEthernetConnected() async {
    final result = await getConnectivityType();
    return result == ConnectivityResult.ethernet;
  }

  // Get connection quality indicator
  static Future<ConnectionQuality> getConnectionQuality() async {
    if (!_isConnected) return ConnectionQuality.none;

    try {
      final type = await getConnectivityType();
      switch (type) {
        case ConnectivityResult.wifi:
          return ConnectionQuality.excellent;
        case ConnectivityResult.ethernet:
          return ConnectionQuality.excellent;
        case ConnectivityResult.mobile:
          return ConnectionQuality.good;
        case ConnectivityResult.bluetooth:
          return ConnectionQuality.poor;
        case ConnectivityResult.vpn:
          return ConnectionQuality.good;
        case ConnectivityResult.other:
          return ConnectionQuality.unknown;
        case ConnectivityResult.none:
          return ConnectionQuality.none;
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Connection quality check failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityService.getConnectionQuality',
      );
      return ConnectionQuality.unknown;
    }
  }

  // Dispose resources
  static void dispose() {
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _stopPeriodicSync();
    _stopPollingConnectivity();
    _connectionController.close();
  }
}

// Connection quality enum
enum ConnectionQuality { none, poor, good, excellent, unknown }

// Connectivity status widget
class ConnectivityStatusWidget extends StatefulWidget {
  final Widget child;

  const ConnectivityStatusWidget({Key? key, required this.child})
    : super(key: key);

  @override
  State<ConnectivityStatusWidget> createState() =>
      _ConnectivityStatusWidgetState();
}

class _ConnectivityStatusWidgetState extends State<ConnectivityStatusWidget> {
  bool _isConnected = true;
  ConnectionQuality _connectionQuality = ConnectionQuality.unknown;

  @override
  void initState() {
    super.initState();
    _updateConnectivityStatus();
  }

  Future<void> _updateConnectivityStatus() async {
    final isConnected = ConnectivityService.isConnected;
    final quality = await ConnectivityService.getConnectionQuality();

    if (mounted) {
      setState(() {
        _isConnected = isConnected;
        _connectionQuality = quality;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        if (!_isConnected)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              color: Colors.red,
              child: Row(
                children: [
                  const Icon(Icons.wifi_off, color: Colors.white, size: 16),
                  const SizedBox(width: 8),
                  const Text(
                    'No Internet Connection',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const Spacer(),
                  Text(
                    'Data will sync when connection is restored',
                    style: TextStyle(color: Colors.white70, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
        if (_isConnected && _connectionQuality == ConnectionQuality.poor)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
              color: Colors.orange,
              child: Row(
                children: [
                  const Icon(
                    Icons.signal_cellular_alt_1_bar,
                    color: Colors.white,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Poor Connection',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  const Spacer(),
                  Text(
                    'Sync may be slow',
                    style: TextStyle(color: Colors.white70, fontSize: 10),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
