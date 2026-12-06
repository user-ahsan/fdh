import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/sync/data/sync_service.dart';
import '../../config/supabase_config.dart';
import '../../models/network_quality.dart';
import '../network/bandwidth_estimator.dart';
import '../network/network_quality_detector.dart';
import 'error_handling_service.dart';
import 'performance_logger.dart';
import 'settings_service.dart';

class ConnectivityService {
  static StreamSubscription<List<ConnectivityResult>>?
  _connectivitySubscription;
  static Timer? _syncTimer;
  static Timer? _pollTimer;
  static bool _isConnected = true;
  static bool _reachabilityOk = true;
  static DateTime? _lastConnectionTime;
  static DateTime? _lastDisconnectionTime;
  static Timer? _debounce;
  static bool _syncInProgress = false;
  static DateTime? _lastSyncAt;
  static bool _initializationInProgress = false;
  static bool _hasBeenInitialized = false;
  static final StreamController<bool> _connectionController =
      StreamController<bool>.broadcast();
  static Stream<bool> get connectionStream => _connectionController.stream;

  static String? _lastErrorMessage;
  static String? _lastErrorCode;
  static DateTime? _lastErrorTime;
  static final StreamController<ConnectionError?> _errorController =
      StreamController<ConnectionError?>.broadcast();
  static Stream<ConnectionError?> get errorStream => _errorController.stream;

  static ConnectivityResult? _lastConnectivityResult;
  static final StreamController<NetworkTypeChange>
  _networkTypeChangeController =
      StreamController<NetworkTypeChange>.broadcast();
  static Stream<NetworkTypeChange> get networkTypeChangeStream =>
      _networkTypeChangeController.stream;

  static NetworkQuality? _cachedQuality;
  static DateTime? _lastQualityCheck;
  static BandwidthEstimate? _cachedBandwidth;
  static DateTime? _lastBandwidthCheck;

  // Cache for reachability checks
  static bool? _cachedReachability;
  static DateTime? _lastReachabilityCheck;

  static Future<void> initialize({bool forceCheck = false}) async {
    if (_initializationInProgress) {
      return;
    }

    if (_hasBeenInitialized && !forceCheck) {
      return;
    }

    _initializationInProgress = true;

    try {
      PerformanceLogger.startTiming('Connectivity.initialize');
      PerformanceLogger.startTiming('Connectivity.checkInitial');

      if (!forceCheck) {
        // Fast startup: assume online first
        _isConnected = true;
        _lastConnectionTime = DateTime.now();
        _connectionController.add(_isConnected);

        PerformanceLogger.endTiming(
          'Connectivity.checkInitial',
          context: 'assumed online',
        );

        // Check in background
        Future.microtask(() async {
          try {
            final initialResults = await Connectivity()
                .checkConnectivity()
                .timeout(const Duration(milliseconds: 500));
            final wasConnected = _isConnected;
            final initialResult = initialResults.isNotEmpty
                ? initialResults.first
                : ConnectivityResult.none;
            _isConnected = initialResult != ConnectivityResult.none;

            if (!_isConnected) {
              _reachabilityOk = await _probeReachability();
              if (_reachabilityOk) {
                _isConnected = true;
              }
            }

            if (wasConnected != _isConnected) {
              _lastConnectionTime = _isConnected ? DateTime.now() : null;
              _connectionController.add(_isConnected);
            }
          } catch (_) {
            _isConnected = true;
            _connectionController.add(_isConnected);
          }
        });
      } else {
        // Forced check (e.g., retry button): actually verify connection
        try {
          final initialResults = await Connectivity()
              .checkConnectivity()
              .timeout(const Duration(seconds: 3));
          final initialResult = initialResults.isNotEmpty
              ? initialResults.first
              : ConnectivityResult.none;
          _isConnected = initialResult != ConnectivityResult.none;

          // Always probe reachability on force check
          _reachabilityOk = await _probeReachability();
          _isConnected = _isConnected && _reachabilityOk;

          _lastConnectionTime = _isConnected ? DateTime.now() : null;
          _connectionController.add(_isConnected);

          PerformanceLogger.endTiming(
            'Connectivity.checkInitial',
            context: _isConnected ? 'verified online' : 'verified offline',
          );
        } catch (e) {
          _isConnected = false;
          _connectionController.add(_isConnected);
          PerformanceLogger.endTiming(
            'Connectivity.checkInitial',
            context: 'check failed: $e',
          );
        }
      }

      try {
        // Check if we're on a platform that supports EventChannel for connectivity
        if (_isPlatformSupportedForEventChannel()) {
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
                  _debounce = Timer(
                    const Duration(milliseconds: 350),
                    () async {
                      await _handleConnectivityChange(result);
                    },
                  );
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
        } else {
          // Fall back to polling for platforms that don't support EventChannel properly
          _startPollingConnectivity();
        }
      } on PlatformException catch (e) {
        ErrorHandlingService.handleError(
          'PlatformException during connectivity initialization: $e',
          exception: e,
          type: ErrorType.network,
          context: 'ConnectivityService.initialize',
        );
        _isConnected = true;
        _connectionController.add(_isConnected);
        _startPollingConnectivity();
      } catch (e) {
        ErrorHandlingService.handleError(
          'Error during connectivity initialization: $e',
          exception: e,
          type: ErrorType.network,
          context: 'ConnectivityService.initialize',
        );
        _isConnected = true;
        _connectionController.add(_isConnected);
        _startPollingConnectivity();
      }

      _startPeriodicSync();
      _hasBeenInitialized = true;
      PerformanceLogger.endTiming(
        'Connectivity.initialize',
        context: 'completed',
      );
    } catch (e) {
      // Default to offline when initialization fails, avoids wasteful sync attempts
      _isConnected = false;
      _lastConnectionTime = DateTime.now();
      _startPeriodicSync();
      _hasBeenInitialized = true;
      PerformanceLogger.endTiming(
        'Connectivity.initialize',
        context: 'error fallback',
      );
    } finally {
      _initializationInProgress = false;
    }
  }

  // Handle connectivity changes
  static Future<void> _handleConnectivityChange(
    List<ConnectivityResult> results,
  ) async {
    final wasConnected = _isConnected;
    final previousConnectivityResult = _lastConnectivityResult;

    // Use the first result as the primary connectivity status
    final result = results.isNotEmpty ? results.first : ConnectivityResult.none;
    _isConnected = result != ConnectivityResult.none;

    _emitNetworkTypeChange(previousConnectivityResult, result);
    _lastConnectivityResult = result;

    // Only do reachability check if connectivity status actually changed
    if (wasConnected != _isConnected) {
      // Cross-check with reachability asynchronously
      _checkReachabilityInBackground().then((reachabilityOk) {
        _reachabilityOk = reachabilityOk;
        if (!_isConnected && _reachabilityOk) {
          _isConnected = true;
          _connectionController.add(_isConnected);
          _lastConnectionTime = DateTime.now();
          _onConnectionRestored();
        } else if (_isConnected && !_reachabilityOk) {
          _isConnected = false;
          _connectionController.add(_isConnected);
          _lastDisconnectionTime = DateTime.now();
          _onConnectionLost();
        } else {
          _connectionController.add(_isConnected);
          if (!wasConnected && _isConnected) {
            _lastConnectionTime = DateTime.now();
            _onConnectionRestored();
          } else if (wasConnected && !_isConnected) {
            _lastDisconnectionTime = DateTime.now();
            _onConnectionLost();
          }
        }
      });
    } else {
      _connectionController.add(_isConnected);
    }
  }

  // Check reachability in background without blocking UI
  static Future<bool> _checkReachabilityInBackground() async {
    try {
      // Run in microtask to avoid blocking
      return await Future.microtask(() async => _probeReachability());
    } catch (e) {
      ErrorHandlingService.handleError(
        'Reachability check failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ConnectivityService._checkReachabilityInBackground',
      );
      return false;
    }
  }

  static Future<bool> _probeReachability() async {
    try {
      // Check in-memory cache first (30 second cache for faster checks)
      final now = DateTime.now();
      if (_cachedReachability != null &&
          _lastReachabilityCheck != null &&
          now.difference(_lastReachabilityCheck!) <
              const Duration(seconds: 30)) {
        return _cachedReachability!;
      }

      // Use lightweight HTTP ping to health endpoint instead of database query
      // This avoids triggering RLS policies and is much faster
      // Using hardcoded URL to avoid client property access issues
      const healthUrl = SupabaseConfig.healthEndpoint;
      final response = await http
          .head(Uri.parse(healthUrl))
          .timeout(
            const Duration(milliseconds: 300),
          ); // Reduced timeout for faster response

      final isReachable =
          response.statusCode == 200 || response.statusCode == 404;

      if (isReachable) {
        _lastErrorMessage = null;
        _lastErrorCode = null;
        _lastErrorTime = null;
        _errorController.add(null);

        // Cache in memory
        _cachedReachability = true;
        _lastReachabilityCheck = now;
        return true;
      } else {
        throw Exception('Health check returned status ${response.statusCode}');
      }
    } catch (e) {
      final errorMsg = e.toString();
      var errorCode = 'UNKNOWN_ERROR';
      var userMessage = 'Connection test failed';

      if (errorMsg.contains('TimeoutException')) {
        errorCode = 'TIMEOUT';
        userMessage = 'Connection timeout - Server not responding';
      } else if (errorMsg.contains('SocketException')) {
        errorCode = 'NO_NETWORK';
        userMessage = 'No network connection - Check internet';
      } else if (errorMsg.contains('Invalid API key') ||
          errorMsg.contains('JWT')) {
        errorCode = 'AUTH_ERROR';
        userMessage = 'Authentication error - Invalid API key';
      } else if (errorMsg.contains('Failed host lookup')) {
        errorCode = 'DNS_ERROR';
        userMessage = 'DNS lookup failed - Check internet connection';
      } else if (errorMsg.contains('Connection refused')) {
        errorCode = 'CONNECTION_REFUSED';
        userMessage = 'Server connection refused';
      } else if (errorMsg.contains('SSL') || errorMsg.contains('TLS')) {
        errorCode = 'SSL_ERROR';
        userMessage = 'SSL/TLS connection error';
      } else if (e is PostgrestException) {
        errorCode = 'DATABASE_ERROR';
        userMessage = 'Database error: ${e.message}';
      }

      try {
        await Supabase.instance.client.auth.getUser().timeout(
          const Duration(milliseconds: 500), // Reduced from 1 second to 500ms
        );

        _lastErrorMessage = null;
        _lastErrorCode = null;
        _lastErrorTime = null;
        _errorController.add(null);

        // Cache successful result
        _cachedReachability = true;
        _lastReachabilityCheck = DateTime.now();
        return true;
      } catch (authError) {
        final authErrorMsg = authError.toString();

        if (authErrorMsg.contains('TimeoutException')) {
          errorCode = 'AUTH_TIMEOUT';
          userMessage = 'Authentication timeout - Server not responding';
        } else if (authErrorMsg.contains('No current user') ||
            authErrorMsg.contains('not authenticated') ||
            authErrorMsg.contains('401')) {
          errorCode = 'NOT_AUTHENTICATED';
          userMessage = 'Ready to connect - Please log in';

          _lastErrorMessage = userMessage;
          _lastErrorCode = errorCode;
          _lastErrorTime = DateTime.now();
          _errorController.add(
            ConnectionError(
              message: userMessage,
              code: errorCode,
              timestamp: DateTime.now(),
              technicalDetails:
                  'Primary: $errorMsg\nAuth fallback: $authErrorMsg',
            ),
          );

          return true;
        } else if (authErrorMsg.contains('Invalid token') ||
            authErrorMsg.contains('JWT expired')) {
          errorCode = 'TOKEN_EXPIRED';
          userMessage = 'Session expired - Please log in again';

          _lastErrorMessage = userMessage;
          _lastErrorCode = errorCode;
          _lastErrorTime = DateTime.now();
          _errorController.add(
            ConnectionError(
              message: userMessage,
              code: errorCode,
              timestamp: DateTime.now(),
              technicalDetails:
                  'Primary: $errorMsg\nAuth fallback: $authErrorMsg',
            ),
          );

          return true;
        }

        _lastErrorMessage = userMessage;
        _lastErrorCode = errorCode;
        _lastErrorTime = DateTime.now();

        _errorController.add(
          ConnectionError(
            message: userMessage,
            code: errorCode,
            timestamp: DateTime.now(),
            technicalDetails:
                'Primary: $errorMsg\nAuth fallback: $authErrorMsg',
          ),
        );

        ErrorHandlingService.handleError(
          'Reachability probe failed: $userMessage',
          exception: authError,
          type: ErrorType.network,
          context: 'ConnectivityService._probeReachability',
          metadata: {
            'error_code': errorCode,
            'primary_error': errorMsg,
            'auth_error': authErrorMsg,
          },
        );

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

    final enabled = SettingsService.autoSyncEnabled;
    final minutes = SettingsService.syncIntervalMinutes;
    if (!enabled) {
      return;
    }
    final clamped = minutes < 1 ? 1 : minutes;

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
        final results = await Connectivity().checkConnectivity();
        await _handleConnectivityChange(results);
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

      // Perform sync asynchronously without blocking
      _performSyncAsync().catchError((e) {
        ErrorHandlingService.handleError(
          'Async sync failed: $e',
          exception: e,
          type: ErrorType.sync,
          context: 'ConnectivityService._performSyncAsync',
        );
      });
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

  static Future<void> _performSyncAsync() async {
    try {
      // Use SyncService (unified sync path) instead of SyncEngine directly
      // This prevents two parallel sync systems from racing each other
      await Future.microtask(() async {
        try {
          await AppDatabase.ensureInitialized();
          final database = AppDatabase.instance;
          final ordersDao = database.ordersDao;

          final syncService = SyncService(
            ordersDao,
            Supabase.instance.client,
          );
          await syncService.syncPendingOrders();

          await SettingsService.pullFromRemote();
          await _setLastSyncTime(DateTime.now());
        } catch (e) {
          ErrorHandlingService.handleError(
            'Background sync operation failed: $e',
            exception: e,
            type: ErrorType.sync,
            context: 'ConnectivityService._performSyncAsync.background',
          );
        }
      });
    } catch (e) {
      ErrorHandlingService.handleError(
        'Async sync operation failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'ConnectivityService._performSyncAsync',
      );
      rethrow;
    }
  }

  // Check if sync is needed
  static Future<bool> _isSyncNeeded() async {
    final lastSync = await _getLastSyncTime();
    if (lastSync == null) return true;

    final now = DateTime.now();
    final minutes = SettingsService.syncIntervalMinutes;
    final clamped = minutes < 1 ? 1 : minutes;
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

  // Get last error information
  static String? get lastErrorMessage => _lastErrorMessage;
  static String? get lastErrorCode => _lastErrorCode;
  static DateTime? get lastErrorTime => _lastErrorTime;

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
      final results = await Connectivity().checkConnectivity();
      return results.isNotEmpty ? results.first : ConnectivityResult.none;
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
  static bool _disposed = false;

  static void dispose() {
    // Idempotent: closing an already closed broadcast controller
    // throws, so guard every close and never dispose twice.
    if (_disposed) {
      return;
    }
    _disposed = true;
    _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _stopPeriodicSync();
    _stopPollingConnectivity();
    if (!_connectionController.isClosed) {
      _connectionController.close();
    }
    if (!_networkTypeChangeController.isClosed) {
      _networkTypeChangeController.close();
    }
    if (!_errorController.isClosed) {
      _errorController.close();
    }
  }

  static Future<NetworkQuality> detectNetworkQuality({
    bool useCache = true,
  }) async {
    if (useCache &&
        _cachedQuality != null &&
        _lastQualityCheck != null &&
        DateTime.now().difference(_lastQualityCheck!) <
            const Duration(minutes: 2)) {
      return _cachedQuality!;
    }

    try {
      _cachedQuality = await NetworkQualityDetector.detect();
      _lastQualityCheck = DateTime.now();
      return _cachedQuality!;
    } catch (e) {
      return NetworkQuality.offline;
    }
  }

  static Future<BandwidthEstimate> estimateBandwidth({
    bool useCache = true,
  }) async {
    if (useCache &&
        _cachedBandwidth != null &&
        _lastBandwidthCheck != null &&
        DateTime.now().difference(_lastBandwidthCheck!) <
            const Duration(minutes: 5)) {
      return _cachedBandwidth!;
    }

    try {
      _cachedBandwidth = await BandwidthEstimator.estimate();
      _lastBandwidthCheck = DateTime.now();
      return _cachedBandwidth!;
    } catch (e) {
      return BandwidthEstimate(
        mbps: 0,
        quality: NetworkQuality.offline,
        measuredAt: DateTime.now(),
      );
    }
  }

  static NetworkType _mapConnectivityResult(ConnectivityResult result) {
    switch (result) {
      case ConnectivityResult.wifi:
        return NetworkType.wifi;
      case ConnectivityResult.mobile:
        return NetworkType.mobile;
      case ConnectivityResult.ethernet:
        return NetworkType.ethernet;
      case ConnectivityResult.vpn:
        return NetworkType.vpn;
      default:
        return NetworkType.unknown;
    }
  }

  static void _emitNetworkTypeChange(
    ConnectivityResult? from,
    ConnectivityResult to,
  ) {
    if (from != null && from != to) {
      final change = NetworkTypeChange(
        from: _mapConnectivityResult(from),
        to: _mapConnectivityResult(to),
        timestamp: DateTime.now(),
      );
      _networkTypeChangeController.add(change);
    }
  }

  /// Check if the current platform supports EventChannel for connectivity monitoring
  /// Some platforms (like Windows) may have issues with the native implementation
  static bool _isPlatformSupportedForEventChannel() {
    // For now, we'll disable EventChannel on Windows due to known issues
    // This can be expanded to check for other problematic platforms
    if (defaultTargetPlatform == TargetPlatform.windows) {
      return false;
    }
    return true;
  }
}

// Connection error class
class ConnectionError {

  ConnectionError({
    required this.message,
    required this.code,
    required this.timestamp,
    this.technicalDetails,
  });
  final String message;
  final String code;
  final DateTime timestamp;
  final String? technicalDetails;
}

// Connection quality enum
enum ConnectionQuality { none, poor, good, excellent, unknown }

// Connectivity status widget
class ConnectivityStatusWidget extends StatefulWidget {

  const ConnectivityStatusWidget({required this.child, super.key});
  final Widget child;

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
  Widget build(BuildContext context) => Stack(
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
              child: const Row(
                children: [
                  Icon(Icons.wifi_off, color: Colors.white, size: 16),
                  SizedBox(width: 8),
                  Text(
                    'No Internet Connection',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  Spacer(),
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
              child: const Row(
                children: [
                  Icon(
                    Icons.signal_cellular_alt_1_bar,
                    color: Colors.white,
                    size: 16,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Poor Connection',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                  Spacer(),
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
