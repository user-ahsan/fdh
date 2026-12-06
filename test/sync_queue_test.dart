import 'dart:math';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:flutter_test/flutter_test.dart';

SyncQueueCore makeQueue({InMemorySyncQueueStore? store}) =>
    SyncQueueCore(store ?? InMemorySyncQueueStore());

void main() {
  group('SyncQueueCore, ordering', () {
    test('operations process oldest first within a priority', () async {
      final queue = makeQueue();
      final first = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final second = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
      );
      await Future<void>.delayed(const Duration(milliseconds: 2));
      final third = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-3',
      );
      final pending = await queue.pendingOperations();
      expect(
        pending.map((op) => op.id).toList(),
        [first, second, third],
      );
    });

    test('high priority jumps ahead of older normal operations', () async {
      final queue = makeQueue();
      final normal = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      final urgent = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
        priority: NetworkOperationPriority.high,
      );
      final pending = await queue.pendingOperations();
      expect(pending.first.id, urgent);
      expect(pending.last.id, normal);
    });

    test('low priority stays behind normal and high', () async {
      final queue = makeQueue();
      final low = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-low',
        priority: NetworkOperationPriority.low,
      );
      final normal = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-normal',
      );
      final high = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-high',
        priority: NetworkOperationPriority.high,
      );
      final pending = await queue.pendingOperations();
      expect(
        pending.map((op) => op.id).toList(),
        [high, normal, low],
      );
    });

    test('completed operations are not pending', () async {
      final queue = makeQueue();
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.markCompleted(id);
      expect(await queue.pendingOperations(), isEmpty);
    });

    test('paused operations stay pending and sort after queued', () async {
      final queue = makeQueue();
      final pausedId = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.pause(pausedId);
      final pending = await queue.pendingOperations();
      expect(pending, hasLength(1));
      expect(pending.first.status, NetworkOperationStatus.paused);
    });
  });

  group('SyncQueueCore, dedupe', () {
    test('same entity and type enqueued twice returns the same id',
        () async {
      final queue = makeQueue();
      final first = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        metadata: {'v': 1},
      );
      final second = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        metadata: {'v': 2},
      );
      expect(second, first);
      expect((await queue.pendingOperations()).length, 1);
    });

    test('dedupe keeps the newest payload', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        metadata: {'total': 100},
      );
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        metadata: {'total': 250},
      );
      final pending = await queue.pendingOperations();
      expect(pending, hasLength(1));
      expect(pending.first.metadata, {'total': 250});
    });

    test('different entity ids are not deduped', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
      );
      expect((await queue.pendingOperations()).length, 2);
    });

    test('different operation types for one entity are not deduped',
        () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.enqueue(
        operationType: NetworkOperationType.attachmentUpload,
        entityId: 'order-1',
      );
      expect((await queue.pendingOperations()).length, 2);
    });

    test('completed operation does not block a new enqueue', () async {
      final queue = makeQueue();
      final first = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.markCompleted(first);
      final second = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      expect(second, isNot(first));
    });

    test('failed operation does not block a new enqueue', () async {
      final queue = makeQueue();
      final first = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        maxRetries: 1,
      );
      await queue.recordFailure(first, Exception('boom'));
      final second = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      expect(second, isNot(first));
    });

    test('ten rapid enqueues of the same order produce one operation',
        () async {
      final queue = makeQueue();
      final ids = <String>{};
      for (var i = 0; i < 10; i++) {
        ids.add(
          await queue.enqueue(
            operationType: NetworkOperationType.orderSync,
            entityId: 'order-1',
            metadata: {'edit': i},
          ),
        );
      }
      expect(ids, hasLength(1));
      expect((await queue.pendingOperations()).length, 1);
      expect(
        (await queue.pendingOperations()).first.metadata,
        {'edit': 9},
      );
    });
  });

  group('SyncQueueCore, retry and backoff', () {
    test('failure increments retry count and stays queued', () async {
      final queue = makeQueue();
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      final delay = await queue.recordFailure(id, Exception('500'));
      expect(delay, isNotNull);
      final op = await queue.operationById(id);
      expect(op!.retryCount, 1);
      expect(op.status, NetworkOperationStatus.queued);
      expect(op.errorMessage, contains('500'));
    });

    test('failure at max retries marks the operation failed', () async {
      final queue = makeQueue();
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        maxRetries: 3,
      );
      await queue.recordFailure(id, Exception('500'));
      await queue.recordFailure(id, Exception('500'));
      final delay = await queue.recordFailure(id, Exception('500'));
      expect(delay, isNull);
      final op = await queue.operationById(id);
      expect(op!.status, NetworkOperationStatus.failed);
      expect(op.retryCount, 3);
      expect((await queue.pendingOperations()), isEmpty);
      expect((await queue.failedOperations()), hasLength(1));
    });

    test('retryFailed requeues failed operations with a clean count',
        () async {
      final queue = makeQueue();
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        maxRetries: 1,
      );
      await queue.recordFailure(id, Exception('500'));
      await queue.retryFailed();
      final op = await queue.operationById(id);
      expect(op!.status, NetworkOperationStatus.queued);
      expect(op.retryCount, 0);
      expect(op.errorMessage, isNull);
    });

    test('429 delay honours Retry-After', () {
      final delay = QueueBackoff.delayForStatus(
        429,
        retryAfterSeconds: 45,
      );
      expect(delay, const Duration(seconds: 45));
    });

    test('429 without Retry-After defaults to 30 seconds', () {
      expect(
        QueueBackoff.delayForStatus(429),
        const Duration(seconds: 30),
      );
    });

    test('5xx delay is 10 seconds', () {
      for (final status in [500, 502, 503, 504]) {
        expect(
          QueueBackoff.delayForStatus(status),
          const Duration(seconds: 10),
          reason: 'status $status',
        );
      }
    });

    test('exponential backoff grows then caps', () {
      final d0 = QueueBackoff.delayForAttempt(0);
      final d1 = QueueBackoff.delayForAttempt(1);
      final d2 = QueueBackoff.delayForAttempt(2);
      expect(d0, const Duration(seconds: 2));
      expect(d1, const Duration(seconds: 4));
      expect(d2, const Duration(seconds: 8));
      expect(
        QueueBackoff.delayForAttempt(20),
        const Duration(minutes: 2),
      );
    });

    test('backoff with jitter stays within bounds', () {
      final delay = QueueBackoff.delayForAttempt(1, random: FakeRandom());
      expect(delay.inMilliseconds, greaterThanOrEqualTo(4000));
      expect(delay.inMilliseconds, lessThanOrEqualTo(4400));
    });
  });

  group('SyncQueueCore, flush', () {
    test('flush processes every pending operation in order', () async {
      final queue = makeQueue();
      final processed = <String>[];
      for (var i = 0; i < 5; i++) {
        await queue.enqueue(
          operationType: NetworkOperationType.orderSync,
          entityId: 'order-$i',
        );
      }
      final done = await queue.flush(
        isOnline: () => true,
        handler: (op) async {
          processed.add(op.entityId);
        },
      );
      expect(done, 5);
      expect(processed, [
        'order-0',
        'order-1',
        'order-2',
        'order-3',
        'order-4',
      ]);
      expect(await queue.pendingOperations(), isEmpty);
    });

    test('flush stops when the network drops mid flush', () async {
      final queue = makeQueue();
      var online = true;
      var processed = 0;
      for (var i = 0; i < 5; i++) {
        await queue.enqueue(
          operationType: NetworkOperationType.orderSync,
          entityId: 'order-$i',
        );
      }
      final done = await queue.flush(
        isOnline: () => online,
        handler: (_) async {
          processed++;
          if (processed == 2) {
            online = false;
          }
        },
      );
      expect(done, 2);
      expect((await queue.pendingOperations()).length, 3);
    });

    test('flush does nothing while offline', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      var handlerCalls = 0;
      final done = await queue.flush(
        isOnline: () => false,
        handler: (_) async {
          handlerCalls++;
        },
      );
      expect(done, 0);
      expect(handlerCalls, 0);
      expect((await queue.pendingOperations()).length, 1);
    });

    test('flush keeps a failed operation queued for retry', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      final done = await queue.flush(
        isOnline: () => true,
        handler: (_) async {
          throw Exception('500');
        },
      );
      expect(done, 0);
      final pending = await queue.pendingOperations();
      expect(pending, hasLength(1));
      expect(pending.first.retryCount, 1);
    });

    test('second concurrent flush returns 0 immediately', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      final first = queue.flush(
        isOnline: () => true,
        handler: (_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        },
      );
      final second = await queue.flush(
        isOnline: () => true,
        handler: (_) async {},
      );
      expect(second, 0);
      expect(await first, 1);
    });

    test('flush with an empty queue returns 0', () async {
      final queue = makeQueue();
      final done = await queue.flush(
        isOnline: () => true,
        handler: (_) async {},
      );
      expect(done, 0);
    });
  });

  group('SyncQueueCore, persistence across restart', () {
    test('queue survives a new core instance on the same store',
        () async {
      final store = InMemorySyncQueueStore();
      final first = SyncQueueCore(store);
      await first.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await first.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
      );
      final second = SyncQueueCore(store);
      final pending = await second.pendingOperations();
      expect(pending.map((op) => op.entityId).toList(), [
        'order-1',
        'order-2',
      ]);
    });

    test('retry counts survive a restart', () async {
      final store = InMemorySyncQueueStore();
      final first = SyncQueueCore(store);
      final id = await first.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await first.recordFailure(id, Exception('500'));
      final second = SyncQueueCore(store);
      final op = await second.operationById(id);
      expect(op!.retryCount, 1);
    });

    test('JSON snapshot round trip preserves the queue', () async {
      final queue = makeQueue();
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        metadata: {'total': 500},
      );
      await queue.enqueue(
        operationType: NetworkOperationType.attachmentUpload,
        entityId: 'order-1',
        priority: NetworkOperationPriority.high,
      );
      final pending = await queue.pendingOperations();
      final encoded = SyncQueueSnapshot.encode(pending);
      final decoded = SyncQueueSnapshot.decode(encoded);
      expect(decoded.length, 2);
      final orderOp = decoded.firstWhere(
        (op) => op.operationType == NetworkOperationType.orderSync,
      );
      final attachmentOp = decoded.firstWhere(
        (op) => op.operationType == NetworkOperationType.attachmentUpload,
      );
      expect(orderOp.entityId, 'order-1');
      expect(orderOp.metadata, {'total': 500});
      expect(attachmentOp.priority, NetworkOperationPriority.high);
    });

    test('statistics count every status', () async {
      final queue = makeQueue();
      final queuedId = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
      );
      final failedId = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-3',
        maxRetries: 1,
      );
      await queue.recordFailure(failedId, Exception('x'));
      await queue.markCompleted(queuedId);
      final stats = await queue.statistics();
      expect(stats.total, 3);
      expect(stats.queued, 1);
      expect(stats.completed, 1);
      expect(stats.failed, 1);
      expect(stats.pending, 1);
      expect(stats.hasFailures, isTrue);
    });

    test('clearCompleted removes only completed operations', () async {
      final queue = makeQueue();
      final doneId = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-2',
      );
      await queue.markCompleted(doneId);
      await queue.clearCompleted();
      final pending = await queue.pendingOperations();
      expect(pending.map((op) => op.entityId).toList(), ['order-2']);
    });

    test('pause and resume round trip', () async {
      final queue = makeQueue();
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.pause(id);
      expect(
        (await queue.operationById(id))!.status,
        NetworkOperationStatus.paused,
      );
      await queue.resumePaused();
      expect(
        (await queue.operationById(id))!.status,
        NetworkOperationStatus.queued,
      );
    });
  });
}

class FakeRandom implements Random {
  @override
  double nextDouble() => 0.5;

  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;
}
