import 'dart:convert';

import 'package:drift/drift.dart' show Value;

import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../models/network_operation.dart';
import 'sync_queue_core.dart';

/// Production [SyncQueueStore] backed by the Drift
/// NetworkOperationsQueue table, so the queue survives app restarts.
class DriftSyncQueueStore implements SyncQueueStore {
  DriftSyncQueueStore(this._dao);

  final OrdersDao _dao;

  @override
  Future<List<NetworkOperation>> loadAll() async {
    final rows = await _dao.getAllQueueOperations();
    return rows.map(_toNetworkOperation).toList();
  }

  @override
  Future<void> save(NetworkOperation operation) async {
    final existing = await _dao.getQueueOperationById(operation.id);
    final companion = _toCompanion(operation);
    if (existing == null) {
      await _dao.insertQueueOperation(companion);
    } else {
      await _dao.updateQueueOperation(companion);
    }
  }

  @override
  Future<void> delete(String operationId) async {
    await _dao.deleteQueueOperation(operationId);
  }

  @override
  Future<void> clearCompleted() async {
    await _dao.cleanupCompletedOperations(olderThan: Duration.zero);
  }

  NetworkOperationsQueueCompanion _toCompanion(NetworkOperation op) =>
      NetworkOperationsQueueCompanion(
        id: Value(op.id),
        operationType: Value(op.operationType.value),
        entityId: Value(op.entityId),
        status: Value(op.status.value),
        priority: Value(op.priority.value),
        retryCount: Value(op.retryCount),
        maxRetries: Value(op.maxRetries),
        progressBytes: Value(op.progressBytes),
        totalBytes: Value(op.totalBytes),
        errorMessage: Value(op.errorMessage),
        createdAt: Value(op.createdAt),
        lastAttemptAt: Value(op.lastAttemptAt),
        completedAt: Value(op.completedAt),
        metadata: Value(
          op.metadata != null ? jsonEncode(op.metadata) : null,
        ),
      );

  NetworkOperation _toNetworkOperation(NetworkOperationsQueueData data) =>
      NetworkOperation(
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
}
