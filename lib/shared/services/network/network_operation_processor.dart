import 'dart:async';

import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/sync/data/sync_service.dart';
import '../../models/network_operation.dart';
import '../../models/network_quality.dart';
import '../core/connectivity_service.dart';
import '../core/error_handling_service.dart';
import '../../media/image_attachment_service.dart';
import 'network_operation_queue_service.dart';
import 'network_quality_detector.dart';
import 'network_retry_strategy.dart';

class NetworkOperationProcessor {

  NetworkOperationProcessor(this._queueService, this._dao, this._syncService, this._imageAttachmentService);
  final NetworkOperationQueueService _queueService;
  final OrdersDao _dao;
  final SyncService _syncService;
  final ImageAttachmentService _imageAttachmentService;

  static const int _maxConcurrentOperations = 2;
  static const Duration _processingInterval = Duration(seconds: 5);
  static const Duration _qualityCheckInterval = Duration(minutes: 2);

  Timer? _processingTimer;
  Timer? _qualityCheckTimer;
  bool _isProcessing = false;
  bool _isEnabled = true;
  NetworkQuality _currentQuality = NetworkQuality.good;
  int _activeOperations = 0;

  void start() {
    if (_processingTimer != null) return;

    _processingTimer = Timer.periodic(_processingInterval, (_) {
      _processQueue();
    });

    _qualityCheckTimer = Timer.periodic(_qualityCheckInterval, (_) {
      _checkNetworkQuality();
    });

    _checkNetworkQuality();
    _processQueue();
  }

  void stop() {
    _processingTimer?.cancel();
    _processingTimer = null;
    _qualityCheckTimer?.cancel();
    _qualityCheckTimer = null;
  }

  void pause() {
    _isEnabled = false;
  }

  void resume() {
    _isEnabled = true;
    _processQueue();
  }

  Future<void> _checkNetworkQuality() async {
    try {
      _currentQuality = await NetworkQualityDetector.detect();

      if (_currentQuality == NetworkQuality.offline ||
          _currentQuality == NetworkQuality.poor) {
        await _queueService.pauseAllActive();
      } else if (_currentQuality.isGoodEnough) {
        await _queueService.resumePausedOperations();
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Network quality check failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'NetworkOperationProcessor._checkNetworkQuality',
      );
    }
  }

  Future<void> _processQueue() async {
    if (_isProcessing || !_isEnabled) return;
    if (!ConnectivityService.isConnected) return;
    if (_activeOperations >= _maxConcurrentOperations) return;

    _isProcessing = true;

    try {
      final pending = await _queueService.getPendingOperations();

      if (pending.isEmpty) {
        _isProcessing = false;
        return;
      }

      final availableSlots = _maxConcurrentOperations - _activeOperations;
      final toProcess = pending.take(availableSlots).toList();

      await Future.wait(
        toProcess.map(_processOperation),
      );
    } catch (e) {
      ErrorHandlingService.handleError(
        'Queue processing error: $e',
        exception: e,
        context: 'NetworkOperationProcessor._processQueue',
      );
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _processOperation(NetworkOperation operation) async {
    _activeOperations++;

    try {
      await _queueService.updateStatus(
        operationId: operation.id,
        status: NetworkOperationStatus.inProgress,
      );

      switch (operation.operationType) {
        case NetworkOperationType.orderSync:
          await _processOrderSync(operation);
          break;
        case NetworkOperationType.attachmentUpload:
          await _processAttachmentUpload(operation);
          break;
        case NetworkOperationType.batchSync:
          await _processBatchSync(operation);
          break;
      }

      await _queueService.updateStatus(
        operationId: operation.id,
        status: NetworkOperationStatus.completed,
      );
    } catch (e) {
      await _handleOperationError(operation, e);
    } finally {
      _activeOperations--;
    }
  }

  Future<void> _processOrderSync(NetworkOperation operation) async {
    await _syncService.retryOrderSync(operation.entityId);
  }

  Future<void> _processAttachmentUpload(NetworkOperation operation) async {
    final attachment = await _dao.getAttachmentById(operation.entityId);
    if (attachment != null && !attachment.uploaded) {
       await _imageAttachmentService.uploadAttachmentToSupabase(attachment);
    }
  }

  Future<void> _processBatchSync(NetworkOperation operation) async {
    final success = await _syncService.syncPendingOrdersWithResult();
    if (!success) {
      throw Exception('Batch sync failed');
    }
  }

  Future<void> _handleOperationError(
    NetworkOperation operation,
    Object error,
  ) async {
    final exception = error is Exception ? error : Exception(error.toString());

    final shouldRetry = NetworkRetryStrategy.shouldRetry(
      error: exception,
      attemptCount: operation.retryCount,
      maxRetries: operation.maxRetries,
    );

    if (shouldRetry) {
      final errorType = NetworkRetryStrategy.classifyError(exception);
      final delay = NetworkRetryStrategy.calculateDelay(
        attempt: operation.retryCount,
        quality: _currentQuality,
        errorType: errorType,
      );

      await Future.delayed(delay);

      await _queueService.incrementRetry(
        operationId: operation.id,
        errorMessage: error.toString(),
      );

      if (NetworkRetryStrategy.shouldPauseUntilBetterNetwork(_currentQuality)) {
        await _queueService.pauseOperation(operation.id);
      } else {
        await _queueService.updateStatus(
          operationId: operation.id,
          status: NetworkOperationStatus.queued,
        );
      }
    } else {
      await _queueService.updateStatus(
        operationId: operation.id,
        status: NetworkOperationStatus.failed,
        errorMessage: error.toString(),
      );
    }
  }

  Future<void> processImmediately(String operationId) async {
    final operation = await _dao.getQueueOperationById(operationId);
    if (operation == null) return;

    final networkOp = NetworkOperation(
      id: operation.id,
      operationType: NetworkOperationType.fromString(operation.operationType),
      entityId: operation.entityId,
      status: NetworkOperationStatus.fromString(operation.status),
      priority: NetworkOperationPriority.fromInt(operation.priority),
      retryCount: operation.retryCount,
      maxRetries: operation.maxRetries,
      progressBytes: operation.progressBytes,
      totalBytes: operation.totalBytes,
      errorMessage: operation.errorMessage,
      createdAt: operation.createdAt,
      lastAttemptAt: operation.lastAttemptAt,
      completedAt: operation.completedAt,
      metadata: NetworkOperation.parseMetadata(operation.metadata),
    );

    await _processOperation(networkOp);
  }

  NetworkQuality get currentNetworkQuality => _currentQuality;
  int get activeOperationsCount => _activeOperations;
  bool get isEnabled => _isEnabled;
}
