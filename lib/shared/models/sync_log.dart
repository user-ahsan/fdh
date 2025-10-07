class SyncLog {
  final String id;
  final String orderId;
  final String status;
  final String? errorMessage;
  final int attemptCount;
  final DateTime createdAt;
  final DateTime? lastAttemptAt;

  const SyncLog({
    required this.id,
    required this.orderId,
    required this.status,
    this.errorMessage,
    this.attemptCount = 0,
    required this.createdAt,
    this.lastAttemptAt,
  });

  factory SyncLog.create({
    required String orderId,
    required String status,
    String? errorMessage,
    int attemptCount = 0,
  }) {
    return SyncLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      orderId: orderId,
      status: status,
      errorMessage: errorMessage,
      attemptCount: attemptCount,
      createdAt: DateTime.now().toUtc(),
      lastAttemptAt: DateTime.now().toUtc(),
    );
  }

  SyncLog copyWith({
    String? id,
    String? orderId,
    String? status,
    String? errorMessage,
    int? attemptCount,
    DateTime? createdAt,
    DateTime? lastAttemptAt,
  }) {
    return SyncLog(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      attemptCount: attemptCount ?? this.attemptCount,
      createdAt: createdAt ?? this.createdAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'status': status,
      'error_message': errorMessage,
      'attempt_count': attemptCount,
      'created_at': createdAt.toIso8601String(),
      'last_attempt_at': lastAttemptAt?.toIso8601String(),
    };
  }

  factory SyncLog.fromJson(Map<String, dynamic> json) {
    return SyncLog(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      status: json['status'] as String,
      errorMessage: json['error_message'] as String?,
      attemptCount: json['attempt_count'] as int? ?? 0,
      createdAt: DateTime.parse(json['created_at'] as String),
      lastAttemptAt: json['last_attempt_at'] != null
          ? DateTime.parse(json['last_attempt_at'] as String)
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SyncLog && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'SyncLog(id: $id, orderId: $orderId, status: $status, attemptCount: $attemptCount)';
  }
}



