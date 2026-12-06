import 'dart:async';
import 'package:flutter/foundation.dart';

enum SyncOperation {
  fullSync,
  ordersOnly,
  attachmentsOnly,
  settingsSync,
  manualSync,
  backgroundSync,
  realtimeSync,
}

class SyncCoordinator {
  factory SyncCoordinator() => _instance;
  SyncCoordinator._internal() : _minSyncInterval = _defaultMinSyncInterval;

  /// A coordinator that is independent of the app-wide singleton.
  /// Used by [UnifiedSyncService] so one service owns its own
  /// debounce state, and by tests so runs never interfere.
  SyncCoordinator.detached({Duration minSyncInterval = _defaultMinSyncInterval})
      : _minSyncInterval = minSyncInterval;
  static final SyncCoordinator _instance = SyncCoordinator._internal();

  final Map<SyncOperation, Completer<SyncResult>> _activeSyncs = {};
  final Map<SyncOperation, DateTime> _lastSyncTimes = {};
  final Map<SyncOperation, int> _syncCounts = {};

  static const Duration _defaultMinSyncInterval = Duration(seconds: 5);
  final Duration _minSyncInterval;

  // Check if two operations conflict (meaning they mutate the same data sets)
  bool _conflicts(SyncOperation op1, SyncOperation op2) {
    if (op1 == op2) return true;
    if (op1 == SyncOperation.settingsSync || op2 == SyncOperation.settingsSync) return false;
    if (op1 == SyncOperation.realtimeSync || op2 == SyncOperation.realtimeSync) return false;
    if (op1 == SyncOperation.attachmentsOnly || op2 == SyncOperation.attachmentsOnly) return false;
    
    // Bulk or order syncs should be mutually exclusive
    return true;
  }

  Future<SyncResult> coordinateSync(
    SyncOperation operation,
    Future<SyncResult> Function() syncFunction, {
    bool force = false,
  }) async {
    // Check for conflicting sync operations
    for (final activeOp in _activeSyncs.keys) {
      if (_conflicts(operation, activeOp)) {
        if (activeOp == operation) {
          debugPrint('Sync $operation already in progress, waiting...');
          return _activeSyncs[operation]!.future;
        }
        debugPrint('Conflicting sync ($activeOp) in progress, skipping $operation');
        return SyncResult(
          success: false,
          skipped: true,
          reason: 'Conflicting sync ($activeOp) already in progress',
        );
      }
    }

    if (!force) {
      final lastSync = _lastSyncTimes[operation];
      if (lastSync != null) {
        final elapsed = DateTime.now().difference(lastSync);
        if (elapsed < _minSyncInterval) {
          debugPrint(
            'Sync $operation too soon, skipping (${elapsed.inSeconds}s < ${_minSyncInterval.inSeconds}s)',
          );
          return SyncResult(
            success: false,
            skipped: true,
            reason: 'Sync too recent',
          );
        }
      }
    }

    final completer = Completer<SyncResult>();
    _activeSyncs[operation] = completer;

    try {
      final result = await syncFunction();
      _lastSyncTimes[operation] = DateTime.now();
      _syncCounts[operation] = (_syncCounts[operation] ?? 0) + 1;
      completer.complete(result);
      return result;
    } catch (e) {
      final errorResult = SyncResult(success: false, error: e.toString());
      completer.complete(errorResult);
      return errorResult;
    } finally {
      _activeSyncs.remove(operation);
    }
  }

  bool isSyncInProgress(SyncOperation operation) => _activeSyncs.containsKey(operation);

  bool isAnySyncInProgress() => _activeSyncs.isNotEmpty;

  void reset() {
    _activeSyncs.clear();
    _lastSyncTimes.clear();
  }

  Map<String, dynamic> getSyncStats() => {
      'active_syncs': _activeSyncs.keys.map((e) => e.toString()).toList(),
      'last_sync_times': _lastSyncTimes.map(
        (k, v) => MapEntry(k.toString(), v.toIso8601String()),
      ),
      'sync_counts': _syncCounts.map((k, v) => MapEntry(k.toString(), v)),
    };
}

class SyncResult {

  SyncResult({
    required this.success,
    this.skipped = false,
    this.reason,
    this.error,
    this.recordsSynced,
    this.duration,
  });
  final bool success;
  final bool skipped;
  final String? reason;
  final String? error;
  final int? recordsSynced;
  final Duration? duration;
}
