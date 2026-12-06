import 'dart:async';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/services/core/sync_coordinator.dart';
import 'package:fdh/shared/services/realtime/realtime_status_emitter.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:fdh/shared/services/sync/unified_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Simulates the offline first order save flow: an edit is saved
/// locally, queued, and flushed when the network returns.
class FakeOrderStore {
  final Map<String, Map<String, dynamic>> localOrders = {};
  final Map<String, Map<String, dynamic>> remoteOrders = {};

  Future<void> saveLocal(
    String orderId,
    Map<String, dynamic> data,
    SyncQueueCore queue,
  ) async {
    localOrders[orderId] = data;
    await queue.enqueue(
      operationType: NetworkOperationType.orderSync,
      entityId: orderId,
      metadata: data,
    );
  }

  Future<void> pushToRemote(NetworkOperation op) async {
    final data = op.metadata;
    if (data == null) {
      throw Exception('missing payload');
    }
    remoteOrders[op.entityId] = data;
  }
}

void main() {
  group('Offline first save flow', () {
    test('edit saved offline persists locally and queues', () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      expect(store.localOrders['order-1'], {'total': 100});
      final pending = await queue.pendingOperations();
      expect(pending, hasLength(1));
      expect(pending.first.metadata, {'total': 100});
    });

    test('edit saved offline syncs when the network returns', () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      final done = await queue.flush(
        isOnline: () => true,
        handler: store.pushToRemote,
      );
      expect(done, 1);
      expect(store.remoteOrders['order-1'], {'total': 100});
      expect(await queue.pendingOperations(), isEmpty);
    });

    test('three offline edits queue in order and sync in order',
        () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await store.saveLocal('order-2', {'total': 200}, queue);
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await store.saveLocal('order-3', {'total': 300}, queue);
      final pushed = <String>[];
      await queue.flush(
        isOnline: () => true,
        handler: (op) async {
          pushed.add(op.entityId);
          await store.pushToRemote(op);
        },
      );
      expect(pushed, ['order-1', 'order-2', 'order-3']);
      expect(store.remoteOrders.length, 3);
    });

    test('repeated offline edits to one order queue once, newest wins',
        () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      await store.saveLocal('order-1', {'total': 150}, queue);
      await store.saveLocal('order-1', {'total': 200}, queue);
      expect((await queue.pendingOperations()).length, 1);
      await queue.flush(
        isOnline: () => true,
        handler: store.pushToRemote,
      );
      expect(store.remoteOrders['order-1'], {'total': 200});
      expect(store.localOrders['order-1'], {'total': 200});
    });

    test('offline edits survive a restart and sync afterwards',
        () async {
      final store = FakeOrderStore();
      final backing = InMemorySyncQueueStore();
      final beforeRestart = SyncQueueCore(backing);
      await store.saveLocal('order-1', {'total': 100}, beforeRestart);
      await store.saveLocal('order-2', {'total': 200}, beforeRestart);
      // Simulate the app restarting: a new core on the same store.
      final afterRestart = SyncQueueCore(backing);
      final done = await afterRestart.flush(
        isOnline: () => true,
        handler: store.pushToRemote,
      );
      expect(done, 2);
      expect(store.remoteOrders.length, 2);
    });

    test('partial sync: one failing order does not block the rest',
        () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      await store.saveLocal('order-2', {'total': 200}, queue);
      await store.saveLocal('order-3', {'total': 300}, queue);
      final pushed = <String>[];
      final done = await queue.flush(
        isOnline: () => true,
        handler: (op) async {
          if (op.entityId == 'order-2') {
            throw Exception('500');
          }
          pushed.add(op.entityId);
          await store.pushToRemote(op);
        },
      );
      expect(done, 2);
      expect(pushed, ['order-1', 'order-3']);
      final pending = await queue.pendingOperations();
      expect(pending.map((op) => op.entityId).toList(), ['order-2']);
      expect(pending.first.retryCount, 1);
    });

    test('partial sync retry succeeds on the second flush', () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      var attempts = 0;
      Future<void> flaky(NetworkOperation op) async {
        attempts++;
        if (attempts == 1) {
          throw Exception('500');
        }
        await store.pushToRemote(op);
      }

      await queue.flush(isOnline: () => true, handler: flaky);
      expect((await queue.pendingOperations()).length, 1);
      final done = await queue.flush(isOnline: () => true, handler: flaky);
      expect(done, 1);
      expect(store.remoteOrders['order-1'], {'total': 100});
    });

    test('sync while offline leaves everything queued', () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await store.saveLocal('order-1', {'total': 100}, queue);
      final service = UnifiedSyncService(
        queue: queue,
        fullSync: () async {},
        isOnline: () => false,
      );
      final result = await service.syncNow();
      expect(result.skipped, isTrue);
      expect((await queue.pendingOperations()).length, 1);
      await service.dispose();
    });

    test('queue grows while offline, drains when back online', () async {
      final store = FakeOrderStore();
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      var online = false;
      final service = UnifiedSyncService(
        queue: queue,
        fullSync: () async {},
        isOnline: () => online,
      );
      for (var i = 0; i < 5; i++) {
        await store.saveLocal('order-$i', {'total': i}, queue);
      }
      expect((await service.queueStatistics()).queued, 5);
      online = true;
      await queue.flush(isOnline: () => online, handler: store.pushToRemote);
      expect((await service.queueStatistics()).queued, 0);
      expect(store.remoteOrders.length, 5);
      await service.dispose();
    });
  });

  group('SyncCoordinator', () {
    test('same operation waits for the running sync', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      var calls = 0;
      final first = coordinator.coordinateSync(
        SyncOperation.ordersOnly,
        () async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return SyncResult(success: true);
        },
      );
      final second = coordinator.coordinateSync(
        SyncOperation.ordersOnly,
        () async {
          calls++;
          return SyncResult(success: true);
        },
      );
      final results = await Future.wait([first, second]);
      expect(calls, 1);
      expect(results.every((r) => r.success), isTrue);
      coordinator.reset();
    });

    test('conflicting operation is skipped while another runs',
        () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      final first = coordinator.coordinateSync(
        SyncOperation.fullSync,
        () async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return SyncResult(success: true);
        },
      );
      final second = await coordinator.coordinateSync(
        SyncOperation.ordersOnly,
        () async => SyncResult(success: true),
      );
      expect(second.skipped, isTrue);
      expect(await first, isNotNull);
      coordinator.reset();
    });

    test('non conflicting operations run together', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      final results = await Future.wait([
        coordinator.coordinateSync(
          SyncOperation.settingsSync,
          () async => SyncResult(success: true),
        ),
        coordinator.coordinateSync(
          SyncOperation.attachmentsOnly,
          () async => SyncResult(success: true),
        ),
      ]);
      expect(results.every((r) => r.success), isTrue);
      coordinator.reset();
    });

    test('too frequent sync is skipped unless forced', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      final first = await coordinator.coordinateSync(
        SyncOperation.manualSync,
        () async => SyncResult(success: true),
      );
      expect(first.success, isTrue);
      final second = await coordinator.coordinateSync(
        SyncOperation.manualSync,
        () async => SyncResult(success: true),
      );
      expect(second.skipped, isTrue);
      final forced = await coordinator.coordinateSync(
        SyncOperation.manualSync,
        () async => SyncResult(success: true),
        force: true,
      );
      expect(forced.success, isTrue);
      coordinator.reset();
    });

    test('sync function throwing returns an error result', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      final result = await coordinator.coordinateSync(
        SyncOperation.fullSync,
        () async => throw Exception('boom'),
        force: true,
      );
      expect(result.success, isFalse);
      expect(result.error, contains('boom'));
      expect(coordinator.isSyncInProgress(SyncOperation.fullSync), isFalse);
      coordinator.reset();
    });

    test('isAnySyncInProgress tracks running syncs', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      final future = coordinator.coordinateSync(
        SyncOperation.fullSync,
        () async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return SyncResult(success: true);
        },
        force: true,
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(coordinator.isAnySyncInProgress(), isTrue);
      await future;
      expect(coordinator.isAnySyncInProgress(), isFalse);
      coordinator.reset();
    });

    test('stats report last sync times and counts', () async {
      final coordinator = SyncCoordinator();
      coordinator.reset();
      await coordinator.coordinateSync(
        SyncOperation.ordersOnly,
        () async => SyncResult(success: true),
        force: true,
      );
      final stats = coordinator.getSyncStats();
      expect(stats['sync_counts'].toString(), contains('1'));
      coordinator.reset();
    });
  });

  group('RealtimeStatusEmitter, additional lifecycle cases', () {
    test('emitter used as a status bus survives 100 rapid emits',
        () async {
      final emitter = RealtimeStatusEmitter<int>();
      var received = 0;
      emitter.stream.listen((_) {
        received++;
      });
      for (var i = 0; i < 100; i++) {
        emitter.emit(i);
      }
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(received, 100);
      await emitter.dispose();
    });

    test('emit returns true while open, false after close', () async {
      final emitter = RealtimeStatusEmitter<String>();
      expect(emitter.emit('open'), isTrue);
      await emitter.close();
      expect(emitter.emit('closed'), isFalse);
    });

    test('two emitters are independent', () async {
      final first = RealtimeStatusEmitter<String>();
      final second = RealtimeStatusEmitter<String>();
      await first.dispose();
      expect(second.emit('alive'), isTrue);
      expect(first.emit('dead'), isFalse);
      await second.dispose();
    });

    test('error events do not close the stream', () async {
      final emitter = RealtimeStatusEmitter<String>();
      final received = <String>[];
      final errors = <Object>[];
      emitter.stream.listen(received.add, onError: errors.add);
      emitter.emit('before');
      emitter.emitError(StateError('oops'));
      emitter.emit('after');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, ['before', 'after']);
      expect(errors, hasLength(1));
      await emitter.dispose();
    });
  });

  group('SyncQueueCore, additional edge cases', () {
    test('enqueue with a null metadata map stores null metadata',
        () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      final op = await queue.operationById(id);
      expect(op!.metadata, isNull);
    });

    test('operationById returns null for unknown ids', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      expect(await queue.operationById('nope'), isNull);
    });

    test('recordFailure on unknown id returns null', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      expect(await queue.recordFailure('nope', Exception('x')), isNull);
    });

    test('markCompleted on unknown id does not throw', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      await expectLater(queue.markCompleted('nope'), completes);
    });

    test('statistics on an empty queue are all zero', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      final stats = await queue.statistics();
      expect(stats.total, 0);
      expect(stats.pending, 0);
      expect(stats.hasFailures, isFalse);
    });

    test('in progress operations are not pending', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      final id = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      await queue.markInProgress(id);
      expect(await queue.pendingOperations(), isEmpty);
      expect((await queue.statistics()).inProgress, 1);
    });

    test('snapshot encode and decode of an empty queue', () {
      expect(SyncQueueSnapshot.decode('[]'), isEmpty);
      expect(SyncQueueSnapshot.encode([]), '[]');
    });

    test('snapshot decode throws on invalid JSON', () {
      expect(() => SyncQueueSnapshot.decode('not json'), throwsFormatException);
    });
  });
}
