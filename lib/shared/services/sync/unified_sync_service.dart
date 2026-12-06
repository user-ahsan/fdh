import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../features/orders/data/db/app_database.dart';
import '../../models/network_operation.dart';
import '../core/connectivity_service.dart';
import '../core/error_handling_service.dart';
import '../core/sync_coordinator.dart';
import '../core/sync_engine.dart';
import '../realtime/realtime_status_emitter.dart';
import 'drift_sync_queue_store.dart';
import 'sync_queue_core.dart';

/// Status snapshot published by [UnifiedSyncService].
class UnifiedSyncStatus {
  const UnifiedSyncStatus({
    required this.inProgress,
    required this.pendingCount,
    this.lastSyncAt,
    this.lastError,
  });

  final bool inProgress;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final String? lastError;
}

/// The single sync entry point for the app.
///
/// Before this change the app had many overlapping sync services:
/// SyncService, SyncEngine, BackgroundSyncService (WorkManager),
/// NetworkOperationProcessor, AdaptiveSyncService and
/// PrioritySyncService, each with its own timer and trigger. That
/// overlap caused duplicate syncs, lost queue items and the
/// WorkManager path that failed in testing.
///
/// Now there is one facade. It owns:
/// - the periodic timer,
/// - the connectivity change trigger,
/// - the app lifecycle trigger (resume),
/// - the offline queue flush (through [SyncQueueCore]),
/// - the full two way sync (through [SyncEngine]).
///
/// The older services are kept only as thin delegates where callers
/// still reference them. No WorkManager is used anywhere: sync runs
/// in Dart while the app is alive, which works on every platform.
///
/// Debounce rules (added Dec 2026, see test/sync_debounce_test.dart):
/// - Every trigger (timer, connectivity, lifecycle resume, order
///   save enqueue, startup) goes through [requestSync], never
///   straight to [syncNow].
/// - Rapid triggers inside one debounce window (default 500ms)
///   coalesce into one sync run. Callers waiting on a coalesced
///   trigger share the same result.
/// - A minimum interval (default 5 seconds, from the coordinator)
///   applies between completed sync runs for every trigger except
///   an explicit manual sync. An offline skipped run does not
///   consume the interval, so a reconnect right after an offline
///   attempt still syncs.
/// - A sync already in progress is never started again. A trigger
///   that arrives during a run is remembered once and runs as a
///   single trailing sync after the current run finishes.
/// - Offline triggers never sync. They only enqueue work, and the
///   queue is flushed by the first debounced sync after reconnect.
class UnifiedSyncService {
  UnifiedSyncService({
    required SyncQueueCore queue,
    required Future<void> Function() fullSync,
    required bool Function() isOnline,
    Stream<bool>? connectivityStream,
    Duration syncInterval = const Duration(minutes: 15),
    SyncCoordinator? coordinator,
    Duration minSyncInterval = const Duration(seconds: 5),
    Duration debounceDuration = const Duration(milliseconds: 500),
  })  : _queue = queue,
        _fullSync = fullSync,
        _isOnline = isOnline,
        _connectivityStream = connectivityStream,
        _syncInterval = syncInterval,
        _debounceDuration = debounceDuration,
        _coordinator = coordinator ??
            SyncCoordinator.detached(minSyncInterval: minSyncInterval);

  /// Production factory wired from the real database and client.
  factory UnifiedSyncService.production({
    AppDatabase? database,
    SupabaseClient? client,
  }) {
    final db = database ?? AppDatabase.instance;
    final supabase = client ?? Supabase.instance.client;
    final queue = SyncQueueCore(DriftSyncQueueStore(db.ordersDao));
    final engine = SyncEngine(database: db, client: supabase);
    return UnifiedSyncService(
      queue: queue,
      fullSync: () => engine.syncAll(),
      isOnline: () => ConnectivityService.isConnected,
      connectivityStream: ConnectivityService.connectionStream,
    );
  }

  final SyncQueueCore _queue;
  final Future<void> Function() _fullSync;
  final bool Function() _isOnline;
  final Stream<bool>? _connectivityStream;
  final Duration _syncInterval;
  final Duration _debounceDuration;
  final SyncCoordinator _coordinator;

  final RealtimeStatusEmitter<UnifiedSyncStatus> _statusEmitter =
      RealtimeStatusEmitter<UnifiedSyncStatus>();

  Stream<UnifiedSyncStatus> get statusStream => _statusEmitter.stream;

  Timer? _timer;
  StreamSubscription<bool>? _connectivitySubscription;
  bool _started = false;
  bool _disposed = false;
  DateTime? _lastSyncAt;
  String? _lastError;

  // Debounce state. A pending trigger waits out the debounce
  // window, then runs one sync. Rapid triggers share the pending
  // completer, so they coalesce instead of queueing up runs.
  Timer? _debounceTimer;
  Completer<SyncResult>? _debounceCompleter;
  String _debounceTrigger = 'manual';

  // A sync run in progress, and whether a trigger arrived while it
  // was running. The trailing request runs once after the run ends.
  bool _syncRunning = false;
  bool _pendingSyncRequest = false;

  bool get isStarted => _started;
  bool get isDisposed => _disposed;
  SyncQueueCore get queue => _queue;
  DateTime? get lastSyncAt => _lastSyncAt;
  Duration get debounceDuration => _debounceDuration;
  bool get isSyncRunning => _syncRunning;
  bool get hasPendingSyncRequest => _pendingSyncRequest;

  /// Starts the timer and the connectivity trigger. Idempotent.
  void start() {
    if (_disposed || _started) {
      return;
    }
    _started = true;

    _timer = Timer.periodic(_syncInterval, (_) {
      unawaited(requestSync(trigger: 'timer'));
    });

    _connectivitySubscription = _connectivityStream?.listen(
      (online) {
        if (online) {
          unawaited(requestSync(trigger: 'connectivity'));
        } else {
          // Going offline cancels a pending debounced sync. Queued
          // work stays in the queue and is flushed on reconnect.
          _cancelDebounce();
        }
      },
      onError: (_) {},
    );

    unawaited(requestSync(trigger: 'startup'));
  }

  /// Called when the app returns to the foreground. Debounced, and
  /// the returned future completes with the sync it triggered (or
  /// the coalesced sync it joined).
  Future<SyncResult> onAppResumed() =>
      requestSync(trigger: 'lifecycle');

  /// Debounced sync request. This is the only path triggers use.
  /// Rapid calls inside one debounce window share one sync run.
  /// Offline calls never sync and never consume the minimum
  /// interval. A call during a running sync is remembered once and
  /// runs as a single trailing sync after that run finishes.
  Future<SyncResult> requestSync({String trigger = 'manual'}) async {
    if (_disposed) {
      return SyncResult(success: false, skipped: true, reason: 'disposed');
    }
    if (!_isOnline()) {
      return SyncResult(success: false, skipped: true, reason: 'offline');
    }
    if (_syncRunning) {
      _pendingSyncRequest = true;
      return SyncResult(
        success: false,
        skipped: true,
        reason: 'sync in progress, trailing sync queued',
      );
    }
    final pending = _debounceCompleter;
    if (pending != null) {
      _debounceTrigger = trigger;
      return pending.future;
    }
    final completer = Completer<SyncResult>();
    _debounceCompleter = completer;
    _debounceTrigger = trigger;
    _debounceTimer = Timer(_debounceDuration, () async {
      _debounceTimer = null;
      _debounceCompleter = null;
      final result = await syncNow(trigger: _debounceTrigger);
      if (!completer.isCompleted) {
        completer.complete(result);
      }
    });
    return completer.future;
  }

  void _cancelDebounce() {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    final pending = _debounceCompleter;
    _debounceCompleter = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete(
        SyncResult(success: false, skipped: true, reason: 'offline'),
      );
    }
  }

  /// The single sync entry point. Safe to call from anywhere, any
  /// number of times: concurrent calls are coalesced by the
  /// coordinator and a second call while a sync runs waits for it.
  /// Only an explicit manual sync forces past the minimum interval.
  /// An offline call is skipped before the coordinator, so it never
  /// consumes the minimum interval budget.
  Future<SyncResult> syncNow({String trigger = 'manual'}) async {
    if (_disposed) {
      return SyncResult(success: false, skipped: true, reason: 'disposed');
    }
    if (!_isOnline()) {
      return SyncResult(success: false, skipped: true, reason: 'offline');
    }
    return _coordinator.coordinateSync(
      SyncOperation.fullSync,
      () => _runSync(trigger),
      force: trigger == 'manual',
    );
  }

  Future<SyncResult> _runSync(String trigger) async {
    _syncRunning = true;
    final startedAt = DateTime.now();
    await _publishStatus(inProgress: true);
    try {
      if (!_isOnline()) {
        return SyncResult(
          success: false,
          skipped: true,
          reason: 'offline',
        );
      }

      // The engine pushes every pending order first. Only when it
      // succeeds is the queue flushed, so a failed sync never loses
      // queued work.
      await _fullSync();

      final flushed = await _queue.flush(
        isOnline: _isOnline,
        handler: (_) async {},
      );

      _lastSyncAt = DateTime.now();
      _lastError = null;
      final pending = await _queue.pendingOperations();
      await _publishStatus(
        inProgress: false,
        pendingCount: pending.length,
      );
      return SyncResult(
        success: true,
        recordsSynced: flushed,
        duration: DateTime.now().difference(startedAt),
      );
    } catch (e) {
      _lastError = e.toString();
      await _publishStatus(inProgress: false, lastError: _lastError);
      ErrorHandlingService.handleError(
        'Unified sync failed ($trigger): $e',
        exception: e,
        type: ErrorType.sync,
        context: 'UnifiedSyncService.syncNow',
      );
      return SyncResult(success: false, error: e.toString());
    } finally {
      _syncRunning = false;
      // One trailing sync only, for triggers that arrived while
      // this run was in progress. It goes through the debounce
      // path again, so a burst during a run still costs one run.
      if (_pendingSyncRequest) {
        _pendingSyncRequest = false;
        unawaited(requestSync(trigger: 'pending'));
      }
    }
  }

  /// Enqueues an order sync for offline first saving. The operation
  /// is persisted immediately, then a debounced sync is requested.
  /// Offline, the enqueue still succeeds and the sync request is
  /// skipped, so the work waits in the queue for reconnect.
  Future<String> enqueueOrderSync(
    String orderId, {
    NetworkOperationPriority priority = NetworkOperationPriority.normal,
    Map<String, dynamic>? metadata,
  }) async {
    final id = await _queue.enqueue(
      operationType: NetworkOperationType.orderSync,
      entityId: orderId,
      priority: priority,
      metadata: metadata,
    );
    unawaited(requestSync(trigger: 'enqueue'));
    return id;
  }

  Future<NetworkOperationStatistics> queueStatistics() =>
      _queue.statistics();

  Future<void> _publishStatus({
    required bool inProgress,
    int? pendingCount,
    String? lastError,
  }) async {
    final count =
        pendingCount ?? (await _queue.statistics()).pending;
    _statusEmitter.emit(
      UnifiedSyncStatus(
        inProgress: inProgress,
        pendingCount: count,
        lastSyncAt: _lastSyncAt,
        lastError: lastError ?? _lastError,
      ),
    );
  }

  /// Stops the timer and connectivity trigger. Idempotent, never
  /// throws. A stopped service can be started again.
  Future<void> stop() async {
    _timer?.cancel();
    _timer = null;
    _cancelDebounce();
    _pendingSyncRequest = false;
    await _connectivitySubscription?.cancel();
    _connectivitySubscription = null;
    _started = false;
  }

  /// Fully disposes the service. Idempotent, never throws.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await stop();
    await _statusEmitter.dispose();
  }
}
