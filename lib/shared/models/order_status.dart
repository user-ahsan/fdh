enum OrderStatus {
  active,
  completed,
  cancelled;

  String get displayName {
    switch (this) {
      case OrderStatus.active:
        return 'Active';
      case OrderStatus.completed:
        return 'Completed';
      case OrderStatus.cancelled:
        return 'Cancelled';
    }
  }

  String get value {
    return name;
  }

  static OrderStatus fromString(String value) {
    return OrderStatus.values.firstWhere(
      (status) => status.name == value.toLowerCase(),
      orElse: () => OrderStatus.active,
    );
  }
}

enum SyncStatus {
  pending,
  syncing,
  synced,
  failed;

  String get displayName {
    switch (this) {
      case SyncStatus.pending:
        return 'Pending';
      case SyncStatus.syncing:
        return 'Syncing';
      case SyncStatus.synced:
        return 'Synced';
      case SyncStatus.failed:
        return 'Failed';
    }
  }

  String get value {
    return name;
  }

  static SyncStatus fromString(String value) {
    return SyncStatus.values.firstWhere(
      (status) => status.name == value.toLowerCase(),
      orElse: () => SyncStatus.pending,
    );
  }
}



