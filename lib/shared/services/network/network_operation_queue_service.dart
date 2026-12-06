import 'dart:async';
import 'dart:convert';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/network_operation.dart';
import '../core/error_handling_service.dart';

class NetworkOperationQueueService {

  NetworkOperationQueueService(this._dao);
  final OrdersDao _dao;

  static final StreamController<NetworkOperation> _operationUpdatesController =
      StreamController<NetworkOperation>.broadcast();

  static Stream<NetworkOperation> get operationUpdates =>
      _operationUpdatesController.stream;

  Future<String> enqueue({
    required NetworkOperationType operationType,
    required String entityId,
    NetworkOperationPriority priority = NetworkOperationPriority.normal,
    int? totalBytes,
    Map<String, dynamic>? metadata,
  }) async {
    try {
      final existing = await _dao.getQueueOperationByEntity(
        entityId: entityId,
        operationType: operationType.value,
      );

      if (existing != null) {
        // Dedupe: keep the single pending operation, but refresh its
        // payload so the newest offline edit is what syncs.
        await _dao.updateQueueOperation(
          NetworkOperationsQueueCompanion(
            id: Value(existing.id),
            priority: Value(priority.value),
            metadata: Value(metadata != null ? jsonEncode(metadata) : null),
          ),
        );
        return existing.id;
      }

      final operationId = const Uuid().v4();
      final now = DateTime.now().toUtc();

      await _dao.insertQueueOperation(
        NetworkOperationsQueueCompanion(
          id: Value(operationId),
          operationType: Value(operationType.value),
          entityId: Value(entityId),
          status: const Value('queued'),
          priority: Value(priority.value),
          retryCount: const Value(0),
          maxRetries: const Value(5),
          progressBytes: const Value(null),
          totalBytes: Value(totalBytes),
          errorMessage: const Value(null),
          createdAt: Value(now),
          lastAttemptAt: const Value(null),
          completedAt: const Value(null),
          metadata: Value(metadata != null ? jsonEncode(metadata) : null),
        ),
      );

      final operation = await _dao.getQueueOperationById(operationId);
      if (operation != null) {
        _notifyOperationUpdate(_toNetworkOperation(operation));
      }

      return operationId;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to enqueue operation: $e',
        exception: e,
        context: 'NetworkOperationQueueService.enqueue',
      );
      rethrow;
    }
  }

  Future<void> updateStatus({
    required String operationId,
    required NetworkOperationStatus status,
    String? errorMessage,
  }) async {
    try {
      final now = DateTime.now().toUtc();

      await _dao.updateQueueOperation(
        NetworkOperationsQueueCompanion(
          id: Value(operationId),
          status: Value(status.value),
          errorMessage: Value(errorMessage),
          lastAttemptAt: Value(now),
          completedAt: Value(
            status == NetworkOperationStatus.completed ||
                    status == NetworkOperationStatus.failed
                ? now
                : null,
          ),
        ),
      );

      final operation = await _dao.getQueueOperationById(operationId);
      if (operation != null) {
        _notifyOperationUpdate(_toNetworkOperation(operation));
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to update operation status: $e',
        exception: e,
        context: 'NetworkOperationQueueService.updateStatus',
      );
    }
  }

  Future<void> updateProgress({
    required String operationId,
    required int progressBytes,
    int? totalBytes,
  }) async {
    try {
      await _dao.updateQueueOperation(
        NetworkOperationsQueueCompanion(
          id: Value(operationId),
          progressBytes: Value(progressBytes),
          totalBytes: Value(totalBytes),
        ),
      );

      final operation = await _dao.getQueueOperationById(operationId);
      if (operation != null) {
        _notifyOperationUpdate(_toNetworkOperation(operation));
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to update operation progress: $e',
        exception: e,
        context: 'NetworkOperationQueueService.updateProgress',
      );
    }
  }

  Future<void> incrementRetry({
    required String operationId,
    required String errorMessage,
  }) async {
    try {
      final operation = await _dao.getQueueOperationById(operationId);
      if (operation == null) return;

      final newRetryCount = operation.retryCount + 1;
      final newStatus = newRetryCount >= operation.maxRetries
          ? 'failed'
          : operation.status;

      await _dao.updateQueueOperation(
        NetworkOperationsQueueCompanion(
          id: Value(operationId),
          retryCount: Value(newRetryCount),
          status: Value(newStatus),
          errorMessage: Value(errorMessage),
          lastAttemptAt: Value(DateTime.now().toUtc()),
        ),
      );

      final updated = await _dao.getQueueOperationById(operationId);
      if (updated != null) {
        _notifyOperationUpdate(_toNetworkOperation(updated));
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to increment retry count: $e',
        exception: e,
        context: 'NetworkOperationQueueService.incrementRetry',
      );
    }
  }

  Future<void> resetRetries(String operationId) async {
    try {
      await _dao.updateQueueOperation(
        NetworkOperationsQueueCompanion(
          id: Value(operationId),
          retryCount: const Value(0),
          status: const Value('queued'),
          errorMessage: const Value(null),
        ),
      );

      final operation = await _dao.getQueueOperationById(operationId);
      if (operation != null) {
        _notifyOperationUpdate(_toNetworkOperation(operation));
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to reset retries: $e',
        exception: e,
        context: 'NetworkOperationQueueService.resetRetries',
      );
    }
  }

  Future<List<NetworkOperation>> getPendingOperations() async {
    try {
      final queued = await _dao.getQueuedOperations();
      final paused = await _dao.getPausedOperations();

      final all = [...queued, ...paused];
      all.sort((a, b) {
        final priorityComp = a.priority.compareTo(b.priority);
        if (priorityComp != 0) return priorityComp;
        return a.createdAt.compareTo(b.createdAt);
      });

      return all.map(_toNetworkOperation).toList();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get pending operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.getPendingOperations',
      );
      return [];
    }
  }

  Future<List<NetworkOperation>> getActiveOperations() async {
    try {
      final operations = await _dao.getInProgressOperations();
      return operations.map(_toNetworkOperation).toList();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get active operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.getActiveOperations',
      );
      return [];
    }
  }

  Future<List<NetworkOperation>> getFailedOperations() async {
    try {
      final operations = await _dao.getFailedOperations();
      return operations.map(_toNetworkOperation).toList();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get failed operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.getFailedOperations',
      );
      return [];
    }
  }

  Future<NetworkOperationStatistics> getStatistics() async {
    try {
      final stats = await _dao.getQueueStatistics();
      return NetworkOperationStatistics(
        total: stats['total'] ?? 0,
        queued: stats['queued'] ?? 0,
        inProgress: stats['in_progress'] ?? 0,
        paused: stats['paused'] ?? 0,
        completed: stats['completed'] ?? 0,
        failed: stats['failed'] ?? 0,
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get statistics: $e',
        exception: e,
        context: 'NetworkOperationQueueService.getStatistics',
      );
      return const NetworkOperationStatistics(
        total: 0,
        queued: 0,
        inProgress: 0,
        paused: 0,
        completed: 0,
        failed: 0,
      );
    }
  }

  Future<void> pauseOperation(String operationId) async {
    await updateStatus(
      operationId: operationId,
      status: NetworkOperationStatus.paused,
    );
  }

  Future<void> pauseAllActive() async {
    try {
      final activeOps = await _dao.getInProgressOperations();
      for (final op in activeOps) {
        await pauseOperation(op.id);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to pause all active operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.pauseAllActive',
      );
    }
  }

  Future<void> resumePausedOperations() async {
    try {
      final pausedOps = await _dao.getPausedOperations();
      for (final op in pausedOps) {
        await updateStatus(
          operationId: op.id,
          status: NetworkOperationStatus.queued,
        );
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to resume paused operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.resumePausedOperations',
      );
    }
  }

  Future<void> retryFailed() async {
    try {
      final failedOps = await _dao.getFailedOperations();
      for (final op in failedOps) {
        await resetRetries(op.id);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to retry failed operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.retryFailed',
      );
    }
  }

  Future<void> clearCompleted() async {
    try {
      await _dao.cleanupCompletedOperations();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to clear completed operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.clearCompleted',
      );
    }
  }

  Future<void> clearFailed() async {
    try {
      await _dao.deleteFailedOperations();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to clear failed operations: $e',
        exception: e,
        context: 'NetworkOperationQueueService.clearFailed',
      );
    }
  }

  NetworkOperation _toNetworkOperation(NetworkOperationsQueueData data) => NetworkOperation(
      id: data.id,
      operationType: NetworkOperationType.fromString(data.operationType),
      entityId: data.entityId,
      status: NetworkOperationStatus.fromString(data.status),
      priority: NetworkOperationPriority.fromInt(data.priority),
      retryCount: data.retryCount,
      maxRetries: data.maxRetries,
      progressBytes: data.progressBytes,
      totalBytes: data.totalBytes,
      errorMessage: data.errorMessage,
      createdAt: data.createdAt,
      lastAttemptAt: data.lastAttemptAt,
      completedAt: data.completedAt,
      metadata: NetworkOperation.parseMetadata(data.metadata),
    );

  void _notifyOperationUpdate(NetworkOperation operation) {
    if (!_operationUpdatesController.isClosed) {
      _operationUpdatesController.add(operation);
    }
  }

  static bool _disposed = false;

  static void dispose() {
    // Idempotent: a second dispose, or a dispose after the app
    // already tore the stream down, must never throw.
    if (_disposed || _operationUpdatesController.isClosed) {
      return;
    }
    _disposed = true;
    _operationUpdatesController.close();
  }
}
