import 'dart:convert';

enum NetworkOperationType {
  orderSync,
  attachmentUpload,
  batchSync;

  String get value {
    switch (this) {
      case NetworkOperationType.orderSync:
        return 'order_sync';
      case NetworkOperationType.attachmentUpload:
        return 'attachment_upload';
      case NetworkOperationType.batchSync:
        return 'batch_sync';
    }
  }

  static NetworkOperationType fromString(String value) {
    switch (value) {
      case 'order_sync':
        return NetworkOperationType.orderSync;
      case 'attachment_upload':
        return NetworkOperationType.attachmentUpload;
      case 'batch_sync':
        return NetworkOperationType.batchSync;
      default:
        throw ArgumentError('Unknown operation type: $value');
    }
  }
}

enum NetworkOperationStatus {
  queued,
  inProgress,
  paused,
  completed,
  failed;

  String get value {
    switch (this) {
      case NetworkOperationStatus.queued:
        return 'queued';
      case NetworkOperationStatus.inProgress:
        return 'in_progress';
      case NetworkOperationStatus.paused:
        return 'paused';
      case NetworkOperationStatus.completed:
        return 'completed';
      case NetworkOperationStatus.failed:
        return 'failed';
    }
  }

  static NetworkOperationStatus fromString(String value) {
    switch (value) {
      case 'queued':
        return NetworkOperationStatus.queued;
      case 'in_progress':
        return NetworkOperationStatus.inProgress;
      case 'paused':
        return NetworkOperationStatus.paused;
      case 'completed':
        return NetworkOperationStatus.completed;
      case 'failed':
        return NetworkOperationStatus.failed;
      default:
        throw ArgumentError('Unknown status: $value');
    }
  }

  bool get isActive => this == inProgress;
  bool get isPending => this == queued || this == paused;
  bool get isTerminal => this == completed || this == failed;
}

enum NetworkOperationPriority {
  high,
  normal,
  low;

  int get value {
    switch (this) {
      case NetworkOperationPriority.high:
        return 1;
      case NetworkOperationPriority.normal:
        return 2;
      case NetworkOperationPriority.low:
        return 3;
    }
  }

  static NetworkOperationPriority fromInt(int value) {
    switch (value) {
      case 1:
        return NetworkOperationPriority.high;
      case 2:
        return NetworkOperationPriority.normal;
      case 3:
        return NetworkOperationPriority.low;
      default:
        return NetworkOperationPriority.normal;
    }
  }
}

class NetworkOperation {
  final String id;
  final NetworkOperationType operationType;
  final String entityId;
  final NetworkOperationStatus status;
  final NetworkOperationPriority priority;
  final int retryCount;
  final int maxRetries;
  final int? progressBytes;
  final int? totalBytes;
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime? lastAttemptAt;
  final DateTime? completedAt;
  final Map<String, dynamic>? metadata;

  const NetworkOperation({
    required this.id,
    required this.operationType,
    required this.entityId,
    required this.status,
    required this.priority,
    required this.retryCount,
    required this.maxRetries,
    this.progressBytes,
    this.totalBytes,
    this.errorMessage,
    required this.createdAt,
    this.lastAttemptAt,
    this.completedAt,
    this.metadata,
  });

  double? get progressPercentage {
    if (progressBytes == null || totalBytes == null || totalBytes == 0) {
      return null;
    }
    return (progressBytes! / totalBytes!) * 100;
  }

  bool get hasProgress => progressBytes != null && totalBytes != null;

  bool get canRetry => retryCount < maxRetries && !status.isTerminal;

  Duration get age => DateTime.now().difference(createdAt);

  NetworkOperation copyWith({
    String? id,
    NetworkOperationType? operationType,
    String? entityId,
    NetworkOperationStatus? status,
    NetworkOperationPriority? priority,
    int? retryCount,
    int? maxRetries,
    int? progressBytes,
    int? totalBytes,
    String? errorMessage,
    DateTime? createdAt,
    DateTime? lastAttemptAt,
    DateTime? completedAt,
    Map<String, dynamic>? metadata,
  }) {
    return NetworkOperation(
      id: id ?? this.id,
      operationType: operationType ?? this.operationType,
      entityId: entityId ?? this.entityId,
      status: status ?? this.status,
      priority: priority ?? this.priority,
      retryCount: retryCount ?? this.retryCount,
      maxRetries: maxRetries ?? this.maxRetries,
      progressBytes: progressBytes ?? this.progressBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      errorMessage: errorMessage ?? this.errorMessage,
      createdAt: createdAt ?? this.createdAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
      completedAt: completedAt ?? this.completedAt,
      metadata: metadata ?? this.metadata,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'operationType': operationType.value,
      'entityId': entityId,
      'status': status.value,
      'priority': priority.value,
      'retryCount': retryCount,
      'maxRetries': maxRetries,
      'progressBytes': progressBytes,
      'totalBytes': totalBytes,
      'errorMessage': errorMessage,
      'createdAt': createdAt.toIso8601String(),
      'lastAttemptAt': lastAttemptAt?.toIso8601String(),
      'completedAt': completedAt?.toIso8601String(),
      'metadata': metadata,
    };
  }

  factory NetworkOperation.fromJson(Map<String, dynamic> json) {
    return NetworkOperation(
      id: json['id'] as String,
      operationType: NetworkOperationType.fromString(
        json['operationType'] as String,
      ),
      entityId: json['entityId'] as String,
      status: NetworkOperationStatus.fromString(json['status'] as String),
      priority: NetworkOperationPriority.fromInt(json['priority'] as int),
      retryCount: json['retryCount'] as int,
      maxRetries: json['maxRetries'] as int,
      progressBytes: json['progressBytes'] as int?,
      totalBytes: json['totalBytes'] as int?,
      errorMessage: json['errorMessage'] as String?,
      createdAt: DateTime.parse(json['createdAt'] as String),
      lastAttemptAt: json['lastAttemptAt'] != null
          ? DateTime.parse(json['lastAttemptAt'] as String)
          : null,
      completedAt: json['completedAt'] != null
          ? DateTime.parse(json['completedAt'] as String)
          : null,
      metadata: json['metadata'] as Map<String, dynamic>?,
    );
  }

  String? get metadataJson {
    if (metadata == null) return null;
    return jsonEncode(metadata);
  }

  static Map<String, dynamic>? parseMetadata(String? json) {
    if (json == null || json.isEmpty) return null;
    try {
      return jsonDecode(json) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }
}

class NetworkOperationStatistics {
  final int total;
  final int queued;
  final int inProgress;
  final int paused;
  final int completed;
  final int failed;

  const NetworkOperationStatistics({
    required this.total,
    required this.queued,
    required this.inProgress,
    required this.paused,
    required this.completed,
    required this.failed,
  });

  int get pending => queued + paused;
  int get active => inProgress;
  bool get hasFailures => failed > 0;
  bool get hasActiveOperations => inProgress > 0;
  bool get hasPendingOperations => pending > 0;
}
