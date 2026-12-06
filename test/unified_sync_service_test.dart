import 'dart:async';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/services/core/sync_coordinator.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:fdh/shared/services/sync/unified_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

UnifiedSyncService makeService({
  SyncQueueCore? queue,
  Future<void> Function()? fullSync,
  bool Function()? isOnline,
  Stream<bool>? connectivityStream,
  Duration syncInterval = const Duration(minutes: 15),
}) {
  final q = queue ?? SyncQueueCore(InMemorySyncQueueStore());
  var online = true;
  return UnifiedSyncService(
    queue: q,
    fullSync: fullSync ?? () async {},
    isOnline: isOnline ?? () => online,
    connectivityStream: connectivityStream,
    syncInterval: syncInterval,
    // Tests run syncs seconds apart, so the 5 second production
    // debounce is disabled here.
    minSyncInterval: Duration.zero,
    // Triggers are debounced in production (500ms). Tests use a
    // 20ms window so trigger tests still run in milliseconds.
    debounceDuration: const Duration(milliseconds: 20),
  );
}

void main() {
  group('UnifiedSyncService, single entry point', () {
    test('manual sync runs the full sync once', () async {
      var calls = 0;
      final service = makeService(fullSync: () async {
        calls++;
      });
      final result = await service.syncNow();
      expect(result.success, isTrue);
      expect(calls, 1);
      await service.dispose();
    });

    test('sync while offline is skipped, not failed', () async {
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        isOnline: () => false,
      );
      final result = await service.syncNow();
      expect(result.success, isFalse);
      expect(result.skipped, isTrue);
      expect(result.reason, 'offline');
      expect(calls, 0);
      await service.dispose();
    });

    test('sync failure returns an error result, never throws', () async {
      final service = makeService(
        fullSync: () async {
          throw Exception('500');
        },
      );
      final result = await service.syncNow();
      expect(result.success, isFalse);
      expect(result.error, contains('500'));
      await service.dispose();
    });

    test('failed sync keeps queued work for the next attempt', () async {
      final queue = SyncQueueCore(InMemorySyncQueueStore());
      final orderId = await queue.enqueue(
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
      );
      var attempts = 0;
      final service = makeService(
        queue: queue,
        fullSync: () async {
          attempts++;
          if (attempts == 1) {
            throw Exception('500');
          }
        },
      );
      final first = await service.syncNow();
      expect(first.success, isFalse);
      expect((await queue.pendingOperations()).length, 1);
      final second = await service.syncNow();
      expect(second.success, isTrue);
      expect((await queue.pendingOperations()), isEmpty);
      expect(await queue.operationById(orderId), isNotNull);
      await service.dispose();
    });

    test('enqueueOrderSync adds to the queue and flushes on sync',
        () async {
      final service = makeService();
      final id = await service.enqueueOrderSync(
        'order-42',
        metadata: {'total': 900},
      );
      expect(id, isNotEmpty);
      final stats = await service.queueStatistics();
      expect(stats.queued, 1);
      final result = await service.syncNow();
      expect(result.success, isTrue);
      expect((await service.queueStatistics()).queued, 0);
      await service.dispose();
    });

    test('duplicate offline edits dedupe to one queued operation',
        () async {
      final service = makeService();
      final first = await service.enqueueOrderSync('order-1');
      final second = await service.enqueueOrderSync('order-1');
      expect(second, first);
      expect((await service.queueStatistics()).queued, 1);
      await service.dispose();
    });

    test('concurrent manual syncs are coalesced into one run', () async {
      var calls = 0;
      final service = makeService(fullSync: () async {
        calls++;
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      final results = await Future.wait([
        service.syncNow(),
        service.syncNow(),
        service.syncNow(),
      ]);
      expect(calls, 1);
      expect(results.every((r) => r.success), isTrue);
      await service.dispose();
    });

    test('sync after dispose is skipped', () async {
      final service = makeService();
      await service.dispose();
      final result = await service.syncNow();
      expect(result.skipped, isTrue);
      expect(result.reason, 'disposed');
    });
  });

  group('UnifiedSyncService, triggers', () {
    test('start runs an initial sync', () async {
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
      );
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, 1);
      await service.dispose();
    });

    test('timer trigger runs a sync on each tick', () async {
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        syncInterval: const Duration(milliseconds: 100),
      );
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 350));
      await service.dispose();
      expect(calls, greaterThanOrEqualTo(2));
    });

    test('connectivity restore triggers a sync', () async {
      final controller = StreamController<bool>.broadcast();
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        connectivityStream: controller.stream,
      );
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final afterStart = calls;
      controller.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, greaterThan(afterStart));
      await service.dispose();
      await controller.close();
    });

    test('connectivity loss does not trigger a sync', () async {
      final controller = StreamController<bool>.broadcast();
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        connectivityStream: controller.stream,
      );
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      final afterStart = calls;
      controller.add(false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, afterStart);
      await service.dispose();
      await controller.close();
    });

    test('app resume triggers a sync', () async {
      var calls = 0;
      final service = makeService(fullSync: () async {
        calls++;
      });
      await service.onAppResumed();
      expect(calls, 1);
      await service.dispose();
    });

    test('flapping connectivity triggers syncs but never crashes',
        () async {
      final controller = StreamController<bool>.broadcast();
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        connectivityStream: controller.stream,
      );
      service.start();
      for (var i = 0; i < 10; i++) {
        controller.add(i.isEven);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, greaterThanOrEqualTo(1));
      await service.dispose();
      await controller.close();
    });

    test('start is idempotent', () async {
      var calls = 0;
      final service = makeService(fullSync: () async {
        calls++;
      });
      service.start();
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(calls, 1);
      await service.dispose();
    });

    test('stop then start restarts the timer', () async {
      var calls = 0;
      final service = makeService(
        fullSync: () async {
          calls++;
        },
        syncInterval: const Duration(milliseconds: 80),
      );
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await service.stop();
      final stoppedCalls = calls;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(calls, stoppedCalls);
      service.start();
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(calls, greaterThan(stoppedCalls));
      await service.dispose();
    });
  });

  group('UnifiedSyncService, status stream', () {
    test('status stream emits progress and completion', () async {
      final service = makeService();
      final statuses = <UnifiedSyncStatus>[];
      service.statusStream.listen(statuses.add);
      await service.syncNow();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(statuses, isNotEmpty);
      expect(statuses.first.inProgress, isTrue);
      expect(statuses.last.inProgress, isFalse);
      expect(statuses.last.lastSyncAt, isNotNull);
      await service.dispose();
    });

    test('status stream survives dispose without throwing', () async {
      final service = makeService();
      final statuses = <UnifiedSyncStatus>[];
      service.statusStream.listen(statuses.add);
      await service.syncNow();
      await service.dispose();
      await expectLater(service.syncNow(), completes);
    });

    test('last sync time updates after a successful sync', () async {
      final service = makeService();
      expect(service.lastSyncAt, isNull);
      await service.syncNow();
      expect(service.lastSyncAt, isNotNull);
      await service.dispose();
    });

    test('dispose is idempotent', () async {
      final service = makeService();
      await service.dispose();
      await service.dispose();
      expect(service.isDisposed, isTrue);
    });

    test('coordinator is shared, duplicate syncs across services wait',
        () async {
      var calls = 0;
      final shared = SyncCoordinator.detached(
        minSyncInterval: Duration.zero,
      );
      final first = UnifiedSyncService(
        queue: SyncQueueCore(InMemorySyncQueueStore()),
        fullSync: () async {
          calls++;
          await Future<void>.delayed(const Duration(milliseconds: 100));
        },
        isOnline: () => true,
        coordinator: shared,
      );
      final second = UnifiedSyncService(
        queue: SyncQueueCore(InMemorySyncQueueStore()),
        fullSync: () async {
          calls++;
        },
        isOnline: () => true,
        coordinator: shared,
      );
      final results = await Future.wait([
        first.syncNow(),
        second.syncNow(),
      ]);
      expect(calls, 1);
      expect(results.every((r) => r.success), isTrue);
      await first.dispose();
      await second.dispose();
    });
  });
}
