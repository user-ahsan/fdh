import 'package:fdh/shared/models/sync_log.dart';
import 'package:fdh/shared/services/core/sync_conflict.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SyncConflictResolver, edit conflicts', () {
    const resolver = SyncConflictResolver();
    final older = DateTime.utc(2026, 12, 5, 10);
    final newer = DateTime.utc(2026, 12, 6, 10);
    final same = DateTime.utc(2026, 12, 6, 10);

    test('remote newer wins', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: older,
        remoteUpdatedAt: newer,
      );
      expect(resolved.resolution, ConflictResolution.serverWins);
      expect(resolved.remoteDeleted, isFalse);
      expect(resolved.logStatus, 'conflict_server');
    });

    test('local newer wins', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: newer,
        remoteUpdatedAt: older,
      );
      expect(resolved.resolution, ConflictResolution.localWins);
      expect(resolved.logStatus, 'conflict_local');
    });

    test('exact tie goes to the server', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: same,
        remoteUpdatedAt: same,
      );
      expect(resolved.resolution, ConflictResolution.tieServerWins);
      expect(resolved.logStatus, 'conflict_tie_server');
    });

    test('one second newer still wins', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6, 10, 0, 0),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6, 10, 0, 1),
      );
      expect(resolved.resolution, ConflictResolution.serverWins);
    });

    test('one millisecond newer still wins', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6, 10, 0, 0, 0),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6, 10, 0, 0, 1),
      );
      expect(resolved.resolution, ConflictResolution.serverWins);
    });

    test('isRemoteNewer matches resolveEdit', () {
      expect(resolver.isRemoteNewer(newer, older), isTrue);
      expect(resolver.isRemoteNewer(older, newer), isFalse);
      expect(resolver.isRemoteNewer(same, same), isFalse);
    });

    test('prefersRemote matches resolveEdit including the tie', () {
      expect(resolver.prefersRemote(newer, older), isTrue);
      expect(resolver.prefersRemote(older, newer), isFalse);
      expect(resolver.prefersRemote(same, same), isTrue);
    });

    test('resolution is deterministic across repeated calls', () {
      for (var i = 0; i < 20; i++) {
        final resolved = resolver.resolveEdit(
          orderId: 'order-1',
          localUpdatedAt: same,
          remoteUpdatedAt: same,
        );
        expect(resolved.resolution, ConflictResolution.tieServerWins);
      }
    });
  });

  group('SyncConflictResolver, delete conflicts', () {
    const resolver = SyncConflictResolver();

    test('server deletion always wins, even when local is newer', () {
      final resolved = resolver.resolveDelete(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6, 10),
        remoteUpdatedAt: DateTime.utc(2026, 12, 5, 10),
      );
      expect(resolved.resolution, ConflictResolution.serverWins);
      expect(resolved.remoteDeleted, isTrue);
      expect(resolved.logStatus, 'conflict_server_delete');
    });

    test('server deletion wins when timestamps are equal', () {
      final resolved = resolver.resolveDelete(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6, 10),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6, 10),
      );
      expect(resolved.resolution, ConflictResolution.serverWins);
      expect(resolved.remoteDeleted, isTrue);
    });

    test('delete description says the local copy is removed', () {
      final resolved = resolver.resolveDelete(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6, 10),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6, 10),
      );
      expect(resolved.description, contains('deleted'));
    });
  });

  group('SyncConflictResolver, descriptions', () {
    const resolver = SyncConflictResolver();

    test('server win description mentions the remote edit', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 5),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      expect(resolved.description, contains('Remote edit is newer'));
    });

    test('local win description mentions the local edit', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6),
        remoteUpdatedAt: DateTime.utc(2026, 12, 5),
      );
      expect(resolved.description, contains('Local edit is newer'));
    });

    test('tie description mentions the same timestamp', () {
      final resolved = resolver.resolveEdit(
        orderId: 'order-1',
        localUpdatedAt: DateTime.utc(2026, 12, 6),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      expect(resolved.description, contains('same timestamp'));
    });
  });

  group('SyncLog, conflict recording', () {
    test('conflict factory stores the resolution status', () {
      const resolver = SyncConflictResolver();
      final resolved = resolver.resolveEdit(
        orderId: 'order-9',
        localUpdatedAt: DateTime.utc(2026, 12, 5),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      final log = SyncLog.conflict(
        orderId: resolved.orderId,
        resolutionStatus: resolved.logStatus,
        description: resolved.description,
      );
      expect(log.orderId, 'order-9');
      expect(log.status, 'conflict_server');
      expect(log.errorMessage, contains('Remote edit is newer'));
      expect(log.attemptCount, 0);
    });

    test('conflict log survives a JSON round trip', () {
      final log = SyncLog.conflict(
        orderId: 'order-9',
        resolutionStatus: 'conflict_local',
        description: 'Local edit is newer, remote copy replaced.',
      );
      final restored = SyncLog.fromJson(log.toJson());
      expect(restored.orderId, 'order-9');
      expect(restored.status, 'conflict_local');
      expect(restored.errorMessage, log.errorMessage);
    });

    test('every resolution maps to a distinct log status', () {
      const resolver = SyncConflictResolver();
      final server = resolver.resolveEdit(
        orderId: 'o',
        localUpdatedAt: DateTime.utc(2026, 12, 5),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      final local = resolver.resolveEdit(
        orderId: 'o',
        localUpdatedAt: DateTime.utc(2026, 12, 6),
        remoteUpdatedAt: DateTime.utc(2026, 12, 5),
      );
      final tie = resolver.resolveEdit(
        orderId: 'o',
        localUpdatedAt: DateTime.utc(2026, 12, 6),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      final deleted = resolver.resolveDelete(
        orderId: 'o',
        localUpdatedAt: DateTime.utc(2026, 12, 6),
        remoteUpdatedAt: DateTime.utc(2026, 12, 6),
      );
      final statuses = {
        server.logStatus,
        local.logStatus,
        tie.logStatus,
        deleted.logStatus,
      };
      expect(statuses, hasLength(4));
      for (final status in statuses) {
        expect(status, startsWith('conflict_'));
      }
    });

    test('SyncLog.create defaults attempt count to zero', () {
      final log = SyncLog.create(orderId: 'o', status: 'synced');
      expect(log.attemptCount, 0);
      expect(log.id, isNotEmpty);
    });

    test('SyncLog equality is by id', () {
      final a = SyncLog.create(orderId: 'o', status: 'synced');
      final b = a.copyWith(status: 'failed');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });
}
