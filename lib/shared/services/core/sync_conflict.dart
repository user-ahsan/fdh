/// Outcome of a sync conflict resolution.
enum ConflictResolution {
  /// The server copy wins. Used for deletions and for edits where the
  /// server copy is newer.
  serverWins,

  /// The local copy wins. Used for edits where the local copy is
  /// newer (last write wins).
  localWins,

  /// Both copies changed at the exact same instant. The server copy
  /// wins as the deterministic tie breaker.
  tieServerWins,
}

/// A single resolved conflict, ready to be written to the sync log.
class ResolvedConflict {
  const ResolvedConflict({
    required this.orderId,
    required this.resolution,
    required this.localUpdatedAt,
    required this.remoteUpdatedAt,
    required this.remoteDeleted,
  });

  final String orderId;
  final ConflictResolution resolution;
  final DateTime localUpdatedAt;
  final DateTime remoteUpdatedAt;

  /// True when the remote record was deleted.
  final bool remoteDeleted;

  /// Status string stored in the sync log.
  String get logStatus {
    switch (resolution) {
      case ConflictResolution.serverWins:
        return remoteDeleted ? 'conflict_server_delete' : 'conflict_server';
      case ConflictResolution.localWins:
        return 'conflict_local';
      case ConflictResolution.tieServerWins:
        return 'conflict_tie_server';
    }
  }

  String get description {
    if (remoteDeleted) {
      return 'Remote order was deleted, local copy removed (server wins).';
    }
    switch (resolution) {
      case ConflictResolution.serverWins:
        return 'Remote edit is newer, local copy replaced.';
      case ConflictResolution.localWins:
        return 'Local edit is newer, remote copy replaced.';
      case ConflictResolution.tieServerWins:
        return 'Both edits have the same timestamp, server copy kept.';
    }
  }
}

/// Resolves sync conflicts between a local order and its remote copy.
///
/// Rules:
/// - Deletions always win on the server side. If the remote record
///   was deleted, the local copy is removed.
/// - Edits use last write wins, compared by updatedAt timestamp.
/// - An exact timestamp tie is broken in favour of the server so the
///   result is deterministic on every device.
class SyncConflictResolver {
  const SyncConflictResolver();

  bool isRemoteNewer(DateTime remoteUpdatedAt, DateTime localUpdatedAt) =>
      remoteUpdatedAt.isAfter(localUpdatedAt);

  bool prefersRemote(DateTime remoteUpdatedAt, DateTime localUpdatedAt) {
    if (remoteUpdatedAt.isAfter(localUpdatedAt)) return true;
    if (localUpdatedAt.isAfter(remoteUpdatedAt)) return false;
    // Tie-breaker: prefer server
    return true;
  }

  /// Resolves an edit conflict by last write wins.
  ResolvedConflict resolveEdit({
    required String orderId,
    required DateTime localUpdatedAt,
    required DateTime remoteUpdatedAt,
  }) {
    if (remoteUpdatedAt.isAfter(localUpdatedAt)) {
      return ResolvedConflict(
        orderId: orderId,
        resolution: ConflictResolution.serverWins,
        localUpdatedAt: localUpdatedAt,
        remoteUpdatedAt: remoteUpdatedAt,
        remoteDeleted: false,
      );
    }
    if (localUpdatedAt.isAfter(remoteUpdatedAt)) {
      return ResolvedConflict(
        orderId: orderId,
        resolution: ConflictResolution.localWins,
        localUpdatedAt: localUpdatedAt,
        remoteUpdatedAt: remoteUpdatedAt,
        remoteDeleted: false,
      );
    }
    return ResolvedConflict(
      orderId: orderId,
      resolution: ConflictResolution.tieServerWins,
      localUpdatedAt: localUpdatedAt,
      remoteUpdatedAt: remoteUpdatedAt,
      remoteDeleted: false,
    );
  }

  /// Resolves a delete conflict. The server deletion always wins.
  ResolvedConflict resolveDelete({
    required String orderId,
    required DateTime localUpdatedAt,
    required DateTime remoteUpdatedAt,
  }) =>
      ResolvedConflict(
        orderId: orderId,
        resolution: ConflictResolution.serverWins,
        localUpdatedAt: localUpdatedAt,
        remoteUpdatedAt: remoteUpdatedAt,
        remoteDeleted: true,
      );
}
