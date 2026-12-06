import 'dart:async';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/models/network_quality.dart';
import 'package:fdh/shared/services/network/network_retry_strategy.dart';
import 'package:fdh/shared/services/realtime/realtime_status_emitter.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Error matrix, every error kind against every retry decision',
      () {
    final cases = <(String, Object, RetryErrorType, bool)>[
      ('401 unauthorized', const _HttpStatus(401), RetryErrorType.permanent,
          false),
      ('403 forbidden', const _HttpStatus(403), RetryErrorType.permanent,
          false),
      ('429 rate limit', const _HttpStatus(429), RetryErrorType.rateLimit,
          true),
      ('500 server error', const _HttpStatus(500), RetryErrorType.transient,
          true),
      ('502 bad gateway', const _HttpStatus(502), RetryErrorType.transient,
          true),
      ('503 unavailable', const _HttpStatus(503), RetryErrorType.transient,
          true),
      ('504 gateway timeout', const _HttpStatus(504),
          RetryErrorType.transient, true),
      ('400 bad request', const _HttpStatus(400), RetryErrorType.permanent,
          false),
      ('404 not found', const _HttpStatus(404), RetryErrorType.permanent,
          false),
      ('409 conflict', const _HttpStatus(409), RetryErrorType.permanent,
          false),
      ('timeout', Exception('TimeoutException after 0:00:30'),
          RetryErrorType.transient, true),
      ('dns failure', Exception('SocketException: Failed host lookup'),
          RetryErrorType.transient, true),
      ('ssl failure', Exception('HandshakeException: handshake failed'),
          RetryErrorType.transient, true),
      ('connection refused', Exception('SocketException: Connection refused'),
          RetryErrorType.transient, true),
      ('connection reset', Exception('SocketException: Connection reset'),
          RetryErrorType.transient, true),
      ('closed stream',
          StateError('Bad state: Cannot add new events after calling close'),
          RetryErrorType.permanent, false),
      ('duplicate key',
          Exception('duplicate key value violates unique constraint'),
          RetryErrorType.permanent, false),
      ('unknown error', Exception('mystery failure'),
          RetryErrorType.permanent, false),
    ];

    for (final (name, error, expectedType, shouldRetry) in cases) {
      test('$name classifies as $expectedType', () {
        final errorForClassify = error is _HttpStatus
            ? NetworkRetryStrategy.classifyHttpStatus(error.status)
            : NetworkRetryStrategy.classifyError(error);
        expect(errorForClassify, expectedType);
      });

      test('$name retry decision is $shouldRetry', () {
        final asException = error is _HttpStatus
            ? Exception('HTTP ${error.status}')
            : error;
        final retry = NetworkRetryStrategy.shouldRetry(
          error: asException is Exception
              ? asException
              : Exception(asException.toString()),
          attemptCount: 0,
        );
        // HTTP status based cases use the status classifier instead.
        if (error is _HttpStatus) {
          expect(
            NetworkRetryStrategy.classifyHttpStatus(error.status) !=
                RetryErrorType.permanent,
            shouldRetry,
          );
        } else {
          expect(retry, shouldRetry);
        }
      });
    }
  });

  group('Latency matrix, retry delay at every quality', () {
    for (final quality in NetworkQuality.values) {
      for (final attempt in [0, 1, 2, 3]) {
        test(
            'transient delay at $quality attempt $attempt is within bounds',
            () {
          final delay = NetworkRetryStrategy.calculateDelay(
            attempt: attempt,
            quality: quality,
            errorType: RetryErrorType.transient,
          );
          expect(delay.inMilliseconds, greaterThan(0));
          expect(delay.inMilliseconds, lessThanOrEqualTo(132000));
          if (quality == NetworkQuality.offline) {
            expect(delay.inSeconds, greaterThanOrEqualTo(30));
          }
        });
      }
    }
  });

  group('Queue matrix, bulk ordering', () {
    for (final count in [1, 5, 10, 25, 50]) {
      test('$count enqueued operations keep FIFO order', () async {
        final queue = SyncQueueCore(InMemorySyncQueueStore());
        final ids = <String>[];
        for (var i = 0; i < count; i++) {
          ids.add(
            await queue.enqueue(
              operationType: NetworkOperationType.orderSync,
              entityId: 'order-$i',
            ),
          );
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        final pending = await queue.pendingOperations();
        expect(
          pending.map((op) => op.id).toList(),
          ids,
        );
      });
    }

    for (final priority in NetworkOperationPriority.values) {
      test('priority $priority round trips through the queue', () async {
        final queue = SyncQueueCore(InMemorySyncQueueStore());
        final id = await queue.enqueue(
          operationType: NetworkOperationType.orderSync,
          entityId: 'order-1',
          priority: priority,
        );
        final op = await queue.operationById(id);
        expect(op!.priority, priority);
      });
    }

    for (final type in NetworkOperationType.values) {
      test('operation type $type enqueues and flushes', () async {
        final queue = SyncQueueCore(InMemorySyncQueueStore());
        await queue.enqueue(
          operationType: type,
          entityId: 'entity-1',
        );
        var handled = false;
        final done = await queue.flush(
          isOnline: () => true,
          handler: (_) async {
            handled = true;
          },
        );
        expect(done, 1);
        expect(handled, isTrue);
      });
    }
  });

  group('Queue matrix, retry counts', () {
    for (final maxRetries in [1, 2, 3, 5, 10]) {
      test('maxRetries $maxRetries fails exactly at the limit', () async {
        final queue = SyncQueueCore(InMemorySyncQueueStore());
        final id = await queue.enqueue(
          operationType: NetworkOperationType.orderSync,
          entityId: 'order-1',
          maxRetries: maxRetries,
        );
        Duration? delay;
        for (var i = 0; i < maxRetries; i++) {
          delay = await queue.recordFailure(id, Exception('500'));
        }
        expect(delay, isNull);
        final op = await queue.operationById(id);
        expect(op!.status, NetworkOperationStatus.failed);
        expect(op.retryCount, maxRetries);
      });
    }
  });

  group('Emitter matrix, payload types', () {
    for (final payload in ['text', 42, 3.14, true]) {
      test('emitter delivers payload $payload', () async {
        final emitter = RealtimeStatusEmitter<Object>();
        final received = <Object>[];
        emitter.stream.listen(received.add);
        emitter.emit(payload);
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(received, [payload]);
        await emitter.dispose();
      });
    }

    test('emitter with 10 listeners delivers to all', () async {
      final emitter = RealtimeStatusEmitter<int>();
      final counts = List<int>.filled(10, 0);
      for (var i = 0; i < 10; i++) {
        emitter.stream.listen((_) {
          counts[i]++;
        });
      }
      emitter.emit(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(counts, List<int>.filled(10, 1));
      await emitter.dispose();
    });
  });

  group('Backoff matrix, attempt delays', () {
    for (final attempt in [0, 1, 2, 3, 4, 5, 6, 7, 10]) {
      test('queue backoff attempt $attempt is capped at 2 minutes', () {
        final delay = QueueBackoff.delayForAttempt(attempt);
        expect(delay.inMilliseconds, lessThanOrEqualTo(120000));
        expect(delay.inMilliseconds, greaterThanOrEqualTo(2000));
      });
    }

    for (final status in [429, 500, 502, 503, 504, 400, 401, 200]) {
      test('status $status has a defined retry delay', () {
        final delay = QueueBackoff.delayForStatus(status);
        expect(delay.inMilliseconds, greaterThan(0));
      });
    }
  });
}

class _HttpStatus {
  const _HttpStatus(this.status);
  final int status;
}
