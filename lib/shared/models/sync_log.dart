class SyncLog {

  const SyncLog({
    required this.id,
    required this.orderId,
    required this.status,
    required this.createdAt, this.errorMessage,
    this.attemptCount = 0,
    this.lastAttemptAt,
  });

  factory SyncLog.create({
    required String orderId,
    required String status,
    String? errorMessage,
    int attemptCount = 0,
  }) => SyncLog(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      orderId: orderId,
      status: status,
      errorMessage: errorMessage,
      attemptCount: attemptCount,
      createdAt: DateTime.now().toUtc(),
      lastAttemptAt: DateTime.now().toUtc(),
    );

  /// Creates a log entry for a resolved sync conflict, so every
  /// conflict decision is recorded and auditable.
  factory SyncLog.conflict({
    required String orderId,
    required String resolutionStatus,
    required String description,
  }) =>
      SyncLog.create(
        orderId: orderId,
        status: resolutionStatus,
        errorMessage: description,
      );

  factory SyncLog.fromJson(Map<String, dynamic> json) => SyncLog(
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
  final String id;
  final String orderId;
  final String status;
  final String? errorMessage;
  final int attemptCount;
  final DateTime createdAt;
  final DateTime? lastAttemptAt;

  SyncLog copyWith({
    String? id,
    String? orderId,
    String? status,
    String? errorMessage,
    int? attemptCount,
    DateTime? createdAt,
    DateTime? lastAttemptAt,
  }) => SyncLog(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      status: status ?? this.status,
      errorMessage: errorMessage ?? this.errorMessage,
      attemptCount: attemptCount ?? this.attemptCount,
      createdAt: createdAt ?? this.createdAt,
      lastAttemptAt: lastAttemptAt ?? this.lastAttemptAt,
    );

  Map<String, dynamic> toJson() => {
      'id': id,
      'order_id': orderId,
      'status': status,
      'error_message': errorMessage,
      'attempt_count': attemptCount,
      'created_at': createdAt.toIso8601String(),
      'last_attempt_at': lastAttemptAt?.toIso8601String(),
    };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SyncLog && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'SyncLog(id: $id, orderId: $orderId, status: $status, attemptCount: $attemptCount)';
}
