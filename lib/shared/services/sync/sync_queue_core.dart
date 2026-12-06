import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../../models/network_operation.dart';

/// Persistence boundary for the offline sync queue.
///
/// The queue must survive an app restart, so every mutation goes
/// through a store. Production uses a Drift backed store, tests use
/// [InMemorySyncQueueStore].
/// The core logic in [SyncQueueCore] never touches a database
/// directly, which keeps it unit testable.
abstract class SyncQueueStore {
  Future<List<NetworkOperation>> loadAll();

  Future<void> save(NetworkOperation operation);

  Future<void> delete(String operationId);

  Future<void> clearCompleted();
}

/// In memory store. Used by tests and as a fallback when the local
/// database is unavailable. Contents are lost on process exit, so
/// production must use a durable store.
class InMemorySyncQueueStore implements SyncQueueStore {
  final Map<String, NetworkOperation> _operations = {};

  @override
  Future<List<NetworkOperation>> loadAll() async =>
      _operations.values.toList();

  @override
  Future<void> save(NetworkOperation operation) async {
    _operations[operation.id] = operation;
  }

  @override
  Future<void> delete(String operationId) async {
    _operations.remove(operationId);
  }

  @override
  Future<void> clearCompleted() async {
    _operations.removeWhere(
      (key, op) => op.status == NetworkOperationStatus.completed,
    );
  }
}

/// Delay computation for queue retries. Pure and unit tested.
class QueueBackoff {
  const QueueBackoff._();

  static const Duration baseDelay = Duration(seconds: 2);
  static const Duration maxDelay = Duration(minutes: 2);

  /// Exponential backoff with jitter for attempt [attempt] (0 based).
  static Duration delayForAttempt(int attempt, {Random? random}) {
    final exponentialMs =
        baseDelay.inMilliseconds * (1 << attempt.clamp(0, 6));
    final cappedMs = exponentialMs.clamp(
      baseDelay.inMilliseconds,
      maxDelay.inMilliseconds,
    );
    final jitter = random != null
        ? (random.nextDouble() * cappedMs * 0.1).round()
        : 0;
    return Duration(milliseconds: cappedMs + jitter);
  }

  /// Delay after an HTTP status code. 429 uses the Retry-After value
  /// when given, otherwise a long linear backoff.
  static Duration delayForStatus(int status, {int? retryAfterSeconds}) {
    switch (status) {
      case 429:
        final seconds = retryAfterSeconds ?? 30;
        return Duration(seconds: seconds.clamp(1, 300));
      case 500:
      case 502:
      case 503:
      case 504:
        return const Duration(seconds: 10);
      default:
        return const Duration(seconds: 5);
    }
  }
}

/// The single offline-first sync queue.
///
/// Guarantees:
/// - Every operation is persisted to the store before it is returned,
///   so it survives an app restart.
/// - Operations for the same entity and type are deduplicated: a new
///   enqueue updates the existing pending operation (with the newest
///   payload) instead of creating a duplicate.
/// - Pending operations are processed in priority order, then FIFO
///   within a priority.
/// - Retries use exponential backoff and stop at maxRetries, after
///   which the operation is marked failed, never silently dropped.
/// - Only one flush runs at a time.
class SyncQueueCore {
  SyncQueueCore(this._store, {Random? random}) : _random = random ?? Random();

  final SyncQueueStore _store;
  final Random _random;

  bool _flushInProgress = false;
  bool get isFlushing => _flushInProgress;

  /// Enqueues an operation. If an identical pending operation already
  /// exists for the same entity and type, its payload is replaced
  /// with the newest one and the existing id is returned.
  Future<String> enqueue({
    required NetworkOperationType operationType,
    required String entityId,
    NetworkOperationPriority priority = NetworkOperationPriority.normal,
    int maxRetries = 5,
    Map<String, dynamic>? metadata,
  }) async {
    final existing = await _findPending(entityId, operationType);
    if (existing != null) {
      final updated = existing.copyWith(
        priority: priority,
        metadata: metadata ?? existing.metadata,
      );
      await _store.save(updated);
      return existing.id;
    }

    final operation = NetworkOperation(
      id: _newId(),
      operationType: operationType,
      entityId: entityId,
      status: NetworkOperationStatus.queued,
      priority: priority,
      retryCount: 0,
      maxRetries: maxRetries,
      createdAt: DateTime.now().toUtc(),
      metadata: metadata,
    );
    await _store.save(operation);
    return operation.id;
  }

  /// Pending operations in processing order: priority first, then
  /// oldest first.
  Future<List<NetworkOperation>> pendingOperations() async {
    final all = await _store.loadAll();
    final pending = all
        .where((op) => op.status.isPending)
        .toList();
    pending.sort((a, b) {
      final priority = a.priority.value.compareTo(b.priority.value);
      if (priority != 0) return priority;
      return a.createdAt.compareTo(b.createdAt);
    });
    return pending;
  }

  Future<List<NetworkOperation>> failedOperations() async {
    final all = await _store.loadAll();
    return all
        .where((op) => op.status == NetworkOperationStatus.failed)
        .toList();
  }

  Future<NetworkOperation?> operationById(String id) async {
    final all = await _store.loadAll();
    for (final op in all) {
      if (op.id == id) return op;
    }
    return null;
  }

  Future<void> markInProgress(String operationId) async {
    final op = await operationById(operationId);
    if (op == null) return;
    await _store.save(
      op.copyWith(
        status: NetworkOperationStatus.inProgress,
        lastAttemptAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> markCompleted(String operationId) async {
    final op = await operationById(operationId);
    if (op == null) return;
    await _store.save(
      op.copyWith(
        status: NetworkOperationStatus.completed,
        completedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Records a failed attempt. Returns the delay before the next
  /// retry, or null when the operation has exhausted its retries and
  /// is now failed.
  Future<Duration?> recordFailure(
    String operationId,
    Object error, {
    int? httpStatus,
    int? retryAfterSeconds,
  }) async {
    final op = await operationById(operationId);
    if (op == null) return null;

    final nextRetryCount = op.retryCount + 1;
    if (nextRetryCount >= op.maxRetries) {
      await _store.save(
        op.copyWith(
          retryCount: nextRetryCount,
          status: NetworkOperationStatus.failed,
          errorMessage: error.toString(),
          lastAttemptAt: DateTime.now().toUtc(),
          completedAt: DateTime.now().toUtc(),
        ),
      );
      return null;
    }

    final delay = httpStatus != null
        ? QueueBackoff.delayForStatus(
            httpStatus,
            retryAfterSeconds: retryAfterSeconds,
          )
        : QueueBackoff.delayForAttempt(op.retryCount, random: _random);
    await _store.save(
      op.copyWith(
        retryCount: nextRetryCount,
        status: NetworkOperationStatus.queued,
        errorMessage: error.toString(),
        lastAttemptAt: DateTime.now().toUtc(),
      ),
    );
    return delay;
  }

  Future<void> pause(String operationId) async {
    final op = await operationById(operationId);
    if (op == null) return;
    await _store.save(op.copyWith(status: NetworkOperationStatus.paused));
  }

  Future<void> resumePaused() async {
    final all = await _store.loadAll();
    for (final op in all) {
      if (op.status == NetworkOperationStatus.paused) {
        await _store.save(op.copyWith(status: NetworkOperationStatus.queued));
      }
    }
  }

  Future<void> retryFailed() async {
    final all = await _store.loadAll();
    for (final op in all) {
      if (op.status == NetworkOperationStatus.failed) {
        // copyWith cannot clear a nullable field, so rebuild the
        // operation with a clean error message and retry count.
        await _store.save(
          NetworkOperation(
            id: op.id,
            operationType: op.operationType,
            entityId: op.entityId,
            status: NetworkOperationStatus.queued,
            priority: op.priority,
            retryCount: 0,
            maxRetries: op.maxRetries,
            progressBytes: op.progressBytes,
            totalBytes: op.totalBytes,
            createdAt: op.createdAt,
            lastAttemptAt: op.lastAttemptAt,
            completedAt: op.completedAt,
            metadata: op.metadata,
          ),
        );
      }
    }
  }

  Future<void> clearCompleted() => _store.clearCompleted();

  Future<NetworkOperationStatistics> statistics() async {
    final all = await _store.loadAll();
    var queued = 0;
    var inProgress = 0;
    var paused = 0;
    var completed = 0;
    var failed = 0;
    for (final op in all) {
      switch (op.status) {
        case NetworkOperationStatus.queued:
          queued++;
        case NetworkOperationStatus.inProgress:
          inProgress++;
        case NetworkOperationStatus.paused:
          paused++;
        case NetworkOperationStatus.completed:
          completed++;
        case NetworkOperationStatus.failed:
          failed++;
      }
    }
    return NetworkOperationStatistics(
      total: all.length,
      queued: queued,
      inProgress: inProgress,
      paused: paused,
      completed: completed,
      failed: failed,
    );
  }

  /// Flushes the pending queue through [handler], one operation at a
  /// time, in processing order. Each pending operation is attempted
  /// at most once per flush: a failure records one retry and leaves
  /// the operation queued for the next flush instead of spinning
  /// through all its retries in one pass. Returns the number of
  /// operations completed. A second concurrent flush returns 0
  /// immediately. [isOnline] is consulted before each operation so a
  /// flapping connection stops the flush cleanly instead of failing
  /// ops.
  Future<int> flush({
    required Future<void> Function(NetworkOperation operation) handler,
    required bool Function() isOnline,
  }) async {
    if (_flushInProgress) {
      return 0;
    }
    _flushInProgress = true;
    var completed = 0;
    try {
      final snapshot = await pendingOperations();
      for (final operation in snapshot) {
        if (!isOnline()) {
          break;
        }
        await markInProgress(operation.id);
        try {
          await handler(operation);
          await markCompleted(operation.id);
          completed++;
        } catch (e) {
          await recordFailure(operation.id, e);
        }
      }
      return completed;
    } finally {
      _flushInProgress = false;
    }
  }

  Future<NetworkOperation?> _findPending(
    String entityId,
    NetworkOperationType type,
  ) async {
    final all = await _store.loadAll();
    for (final op in all) {
      if (op.entityId == entityId &&
          op.operationType == type &&
          op.status.isPending) {
        return op;
      }
    }
    return null;
  }

  String _newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    final randomPart = _random.nextInt(1 << 32).toRadixString(16);
    return '$now-$randomPart';
  }
}

/// JSON persistence helper for queue snapshots. Used to verify a
/// queue survives a restart by round tripping through JSON.
class SyncQueueSnapshot {
  const SyncQueueSnapshot._();

  static String encode(List<NetworkOperation> operations) =>
      jsonEncode(operations.map((op) => op.toJson()).toList());

  static List<NetworkOperation> decode(String json) {
    final raw = jsonDecode(json) as List<dynamic>;
    return raw
        .map((item) => NetworkOperation.fromJson(item as Map<String, dynamic>))
        .toList();
  }
}
