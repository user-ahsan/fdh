class SyncConflictResolver {
  const SyncConflictResolver();

  bool isRemoteNewer(DateTime remoteUpdatedAt, DateTime localUpdatedAt) {
    return remoteUpdatedAt.isAfter(localUpdatedAt);
  }

  bool prefersRemote(DateTime remoteUpdatedAt, DateTime localUpdatedAt) {
    if (remoteUpdatedAt.isAfter(localUpdatedAt)) return true;
    if (localUpdatedAt.isAfter(remoteUpdatedAt)) return false;
    // Tie-breaker: prefer server
    return true;
  }
}
