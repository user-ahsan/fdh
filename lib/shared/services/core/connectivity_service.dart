import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/app_database.dart';
import 'sync_engine.dart';
import 'error_handling_service.dart';
import 'performance_logger.dart';
import 'settings_service.dart';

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

  static Future<void> initialize() async {
    try {
      PerformanceLogger.startTiming('Connectivity.initialize');
      PerformanceLogger.startTiming('Connectivity.checkInitial');
      final initialResult = await Connectivity().checkConnectivity();
      _isConnected = initialResult != ConnectivityResult.none;
      PerformanceLogger.endTiming(
        'Connectivity.checkInitial',
        context: _isConnected ? 'connected' : 'disconnected',
      );

      if (!_isConnected) {
        PerformanceLogger.startTiming('Connectivity.probeReachability');
        _reachabilityOk = await _probeReachability();
        PerformanceLogger.endTiming(
          'Connectivity.probeReachability',
          context: _reachabilityOk ? 'reachable' : 'unreachable',
        );
        if (_reachabilityOk) {
          _isConnected = true;
        }
      }

      _lastConnectionTime = _isConnected ? DateTime.now() : null;
      _connectionController.add(_isConnected);
      PerformanceLogger.logMemoryUsage(
        context: 'Connectivity: ${_isConnected ? "online" : "offline"}',
      );

      try {
        final stream = Connectivity().onConnectivityChanged;
        _connectivitySubscription = stream
            .handleError((Object err, StackTrace _) async {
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
              onError: (Object err, StackTrace _) async {
                await _connectivitySubscription?.cancel();
                _connectivitySubscription = null;
                _isConnected = true;
                _connectionController.add(_isConnected);
                _startPollingConnectivity();
              },
              cancelOnError: true,
            );
      } on PlatformException {
        _isConnected = true;
        _connectionController.add(_isConnected);
        _startPollingConnectivity();
      }

      _startPeriodicSync();
      PerformanceLogger.endTiming(
        'Connectivity.initialize',
        context: 'completed',
      );
    } catch (e) {
      _isConnected = true;
      _lastConnectionTime = DateTime.now();
      _startPeriodicSync();
      PerformanceLogger.endTiming(
        'Connectivity.initialize',
        context: 'error fallback',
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
      await Supabase.instance.client
          .from('orders')
          .select('id')
          .limit(1)
          .maybeSingle()
          .timeout(const Duration(seconds: 2));
      return true;
    } catch (_) {
      try {
        await Supabase.instance.client.auth.getUser().timeout(
          const Duration(seconds: 2),
        );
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

  static void _startPeriodicSync() {
    _stopPeriodicSync();

    final bool enabled = SettingsService.autoSyncEnabled;
    final int minutes = SettingsService.syncIntervalMinutes;
    if (!enabled) {
      return;
    }
    final int clamped = minutes < 1 ? 1 : minutes;

    _syncTimer = Timer.periodic(Duration(minutes: clamped), (timer) async {
      if (_isConnected) {
        await _performSync();
      }
    });
  }

  // Stop periodic sync
  static void _stopPeriodicSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  static void _startPollingConnectivity() {
    _stopPollingConnectivity();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      try {
        final result = await Connectivity().checkConnectivity();
        await _handleConnectivityChange(result);
      } catch (e) {}
    });
  }

  static void _stopPollingConnectivity() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  static Future<void> _performSync() async {
    try {
      final now = DateTime.now();
      if (_syncInProgress) {
        return;
      }
      if (_lastSyncAt != null && now.difference(_lastSyncAt!).inMinutes < 2) {
        return;
      }
      _syncInProgress = true;

      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) {
        return;
      }

      final syncNeeded = await _isSyncNeeded();
      if (!syncNeeded) {
        return;
      }

      await AppDatabase.ensureInitialized();
      final database = AppDatabase.instance;

      final engine = SyncEngine(
        database: database,
        client: Supabase.instance.client,
      );
      await engine.syncAll();

      await SettingsService.pullFromRemote();

      await _setLastSyncTime(DateTime.now());
    } catch (e) {
      ErrorHandlingService.handleError(
        'Connectivity sync failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'ConnectivityService._performSync',
      );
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
