import 'dart:async';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:fdh/shared/services/sync/unified_sync_service.dart';
import 'package:flutter_test/flutter_test.dart';

/// Harness for debounce and offline tests. The online flag can be
/// flipped mid test to simulate going offline and reconnecting.
class DebounceHarness {
  DebounceHarness({
    Duration debounce = const Duration(milliseconds: 50),
    Duration minInterval = Duration.zero,
    Duration syncDelay = Duration.zero,
    Stream<bool>? connectivityStream,
  }) : _debounce = debounce {
    service = UnifiedSyncService(
      queue: SyncQueueCore(InMemorySyncQueueStore()),
      fullSync: () async {
        calls++;
        if (syncDelay > Duration.zero) {
          await Future<void>.delayed(syncDelay);
        }
      },
      isOnline: () => online,
      connectivityStream: connectivityStream,
      minSyncInterval: minInterval,
      debounceDuration: debounce,
    );
  }

  final Duration _debounce;
  late final UnifiedSyncService service;
  bool online = true;
  int calls = 0;

  Future<int> pendingCount() async =>
      (await service.queueStatistics()).queued;
}

void main() {
  group('Sync debouncing', () {
    test('rapid successive triggers result in one sync', () async {
      final harness = DebounceHarness(debounce: const Duration(milliseconds: 100));
      final results = await Future.wait([
        harness.service.requestSync(trigger: 'connectivity'),
        harness.service.requestSync(trigger: 'lifecycle'),
        harness.service.requestSync(trigger: 'timer'),
        harness.service.requestSync(trigger: 'enqueue'),
        harness.service.requestSync(trigger: 'connectivity'),
      ]);
      expect(harness.calls, 1);
      expect(results.every((r) => r.success), isTrue);
      await harness.service.dispose();
    });

    test('triggers spaced apart result in separate syncs', () async {
      final harness = DebounceHarness(debounce: const Duration(milliseconds: 50));
      final first = await harness.service.requestSync(trigger: 'timer');
      expect(first.success, isTrue);
      expect(harness.calls, 1);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      final second = await harness.service.requestSync(trigger: 'timer');
      expect(second.success, isTrue);
      expect(harness.calls, 2);
      await harness.service.dispose();
    });

    test('minimum interval blocks a second non-manual sync, manual forces through',
        () async {
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 20),
        minInterval: const Duration(seconds: 1),
      );
      final first = await harness.service.requestSync(trigger: 'timer');
      expect(first.success, isTrue);
      expect(harness.calls, 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final blocked = await harness.service.requestSync(trigger: 'timer');
      expect(blocked.skipped, isTrue);
      expect(harness.calls, 1);
      final manual = await harness.service.syncNow(trigger: 'manual');
      expect(manual.success, isTrue);
      expect(harness.calls, 2);
      await harness.service.dispose();
    });

    test('a sync in progress is not started again, one trailing sync runs',
        () async {
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 50),
        syncDelay: const Duration(milliseconds: 200),
      );
      final running = harness.service.syncNow(trigger: 'manual');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(harness.service.isSyncRunning, isTrue);
      final during = await Future.wait([
        harness.service.requestSync(trigger: 'connectivity'),
        harness.service.requestSync(trigger: 'lifecycle'),
        harness.service.requestSync(trigger: 'enqueue'),
      ]);
      expect(during.every((r) => r.skipped), isTrue);
      expect(harness.service.hasPendingSyncRequest, isTrue);
      await running;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(harness.calls, 2);
      await harness.service.dispose();
    });

    test('stop cancels a pending debounced sync', () async {
      final harness = DebounceHarness(debounce: const Duration(milliseconds: 200));
      unawaited(harness.service.requestSync(trigger: 'timer'));
      await harness.service.stop();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(harness.calls, 0);
      await harness.service.dispose();
    });
  });

  group('Sync offline behaviour', () {
    test('offline triggers queue work and do not sync', () async {
      final harness = DebounceHarness();
      harness.online = false;
      await harness.service.enqueueOrderSync('order-1');
      expect(await harness.pendingCount(), 1);
      expect(harness.calls, 0);
      final result = await harness.service.requestSync(trigger: 'connectivity');
      expect(result.skipped, isTrue);
      expect(result.reason, 'offline');
      expect(harness.calls, 0);
      expect(await harness.pendingCount(), 1);
      await harness.service.dispose();
    });

    test('offline save then edit dedupes to one queued operation', () async {
      final harness = DebounceHarness();
      harness.online = false;
      await harness.service.enqueueOrderSync(
        'order-1',
        metadata: {'total': 100},
      );
      await harness.service.enqueueOrderSync(
        'order-1',
        metadata: {'total': 200},
      );
      expect(await harness.pendingCount(), 1);
      expect(harness.calls, 0);
      await harness.service.dispose();
    });

    test('reconnect flushes the queue once and clears pending', () async {
      final harness = DebounceHarness();
      harness.online = false;
      await harness.service.enqueueOrderSync('order-1');
      await harness.service.enqueueOrderSync('order-2');
      expect(await harness.pendingCount(), 2);
      harness.online = true;
      final result = await harness.service.requestSync(trigger: 'connectivity');
      expect(result.success, isTrue);
      expect(harness.calls, 1);
      expect(await harness.pendingCount(), 0);
      await harness.service.dispose();
    });

    test('an offline sync attempt does not consume the minimum interval',
        () async {
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 20),
        minInterval: const Duration(seconds: 1),
      );
      harness.online = false;
      final offline = await harness.service.requestSync(trigger: 'timer');
      expect(offline.skipped, isTrue);
      harness.online = true;
      final online = await harness.service.requestSync(trigger: 'connectivity');
      expect(online.success, isTrue);
      expect(harness.calls, 1);
      await harness.service.dispose();
    });

    test('reconnect triggers one sync, not many', () async {
      final controller = StreamController<bool>.broadcast();
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 50),
        connectivityStream: controller.stream,
      );
      harness.service.start();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final afterStart = harness.calls;
      expect(afterStart, 1);
      for (var i = 0; i < 5; i++) {
        controller.add(true);
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(harness.calls, afterStart + 1);
      await harness.service.dispose();
      await controller.close();
    });

    test('flapping network never crashes and never spams syncs', () async {
      final controller = StreamController<bool>.broadcast();
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 50),
        connectivityStream: controller.stream,
      );
      harness.service.start();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final afterStart = harness.calls;
      for (var i = 0; i < 10; i++) {
        controller.add(i.isEven);
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(harness.calls, lessThanOrEqualTo(afterStart + 1));
      expect(harness.calls, greaterThanOrEqualTo(afterStart));
      await harness.service.dispose();
      await controller.close();
    });

    test('going offline cancels a pending debounced sync', () async {
      final controller = StreamController<bool>.broadcast();
      final harness = DebounceHarness(
        debounce: const Duration(milliseconds: 200),
        connectivityStream: controller.stream,
      );
      harness.service.start();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final afterStart = harness.calls;
      controller.add(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      controller.add(false);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(harness.calls, afterStart);
      await harness.service.dispose();
      await controller.close();
    });

    test('enqueue while online triggers one debounced sync', () async {
      final harness = DebounceHarness(debounce: const Duration(milliseconds: 50));
      await harness.service.enqueueOrderSync('order-9');
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(harness.calls, 1);
      expect(await harness.pendingCount(), 0);
      await harness.service.dispose();
    });
  });
}
