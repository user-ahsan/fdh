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
  static final SyncCoordinator _instance = SyncCoordinator._internal();
  factory SyncCoordinator() => _instance;
  SyncCoordinator._internal();

  final Map<SyncOperation, Completer<SyncResult>> _activeSyncs = {};
  final Map<SyncOperation, DateTime> _lastSyncTimes = {};
  final Map<SyncOperation, int> _syncCounts = {};

  static const Duration _minSyncInterval = Duration(seconds: 5);

  Future<SyncResult> coordinateSync(
    SyncOperation operation,
    Future<SyncResult> Function() syncFunction, {
    bool force = false,
  }) async {
    if (_activeSyncs.containsKey(operation)) {
      debugPrint('Sync $operation already in progress, waiting...');
      return await _activeSyncs[operation]!.future;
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

  bool isSyncInProgress(SyncOperation operation) {
    return _activeSyncs.containsKey(operation);
  }

  bool isAnySyncInProgress() {
    return _activeSyncs.isNotEmpty;
  }

  void reset() {
    _activeSyncs.clear();
    _lastSyncTimes.clear();
  }

  Map<String, dynamic> getSyncStats() {
    return {
      'active_syncs': _activeSyncs.keys.map((e) => e.toString()).toList(),
      'last_sync_times': _lastSyncTimes.map(
        (k, v) => MapEntry(k.toString(), v.toIso8601String()),
      ),
      'sync_counts': _syncCounts.map((k, v) => MapEntry(k.toString(), v)),
    };
  }
}

class SyncResult {
  final bool success;
  final bool skipped;
  final String? reason;
  final String? error;
  final int? recordsSynced;
  final Duration? duration;

  SyncResult({
    required this.success,
    this.skipped = false,
    this.reason,
    this.error,
    this.recordsSynced,
    this.duration,
  });
}
