import 'package:flutter/foundation.dart';

/// Represents an application error with additional context
@immutable
class AppError {
  final String message;
  final String code;
  final ErrorSeverity severity;
  final Map<String, dynamic>? metadata;
  final DateTime timestamp;
  final StackTrace? stackTrace;
  final String? context;

  AppError({
    required this.message,
    required this.code,
    this.severity = ErrorSeverity.error,
    this.metadata,
    DateTime? timestamp,
    this.stackTrace,
    this.context,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Create an AppError from an exception
  factory AppError.fromException(
    dynamic e, {
    StackTrace? stackTrace,
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    String code = 'UNKNOWN_ERROR';
    ErrorSeverity severity = ErrorSeverity.error;

    // Determine error code and severity based on exception type
    if (e is FormatException) {
      code = 'FORMAT_ERROR';
      severity = ErrorSeverity.warning;
    } else if (e is ArgumentError) {
      code = 'ARGUMENT_ERROR';
      severity = ErrorSeverity.warning;
    } else if (e is StateError) {
      code = 'STATE_ERROR';
      severity = ErrorSeverity.error;
    } else if (e is TypeError) {
      code = 'TYPE_ERROR';
      severity = ErrorSeverity.error;
    } else if (e.toString().contains('TimeoutException')) {
      code = 'TIMEOUT_ERROR';
      severity = ErrorSeverity.warning;
    } else if (e.toString().contains('SocketException')) {
      code = 'NETWORK_ERROR';
      severity = ErrorSeverity.warning;
    }

    return AppError(
      message: e.toString(),
      code: code,
      severity: severity,
      timestamp: DateTime.now(),
      stackTrace: stackTrace,
      context: context,
      metadata: metadata,
    );
  }

  /// Create a network error
  factory AppError.network(
    String message, {
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    return AppError(
      message: message,
      code: 'NETWORK_ERROR',
      severity: ErrorSeverity.warning,
      timestamp: DateTime.now(),
      context: context,
      metadata: metadata,
    );
  }

  /// Create a validation error
  factory AppError.validation(
    String message, {
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    return AppError(
      message: message,
      code: 'VALIDATION_ERROR',
      severity: ErrorSeverity.warning,
      timestamp: DateTime.now(),
      context: context,
      metadata: metadata,
    );
  }

  /// Create a database error
  factory AppError.database(
    String message, {
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    return AppError(
      message: message,
      code: 'DATABASE_ERROR',
      severity: ErrorSeverity.error,
      timestamp: DateTime.now(),
      context: context,
      metadata: metadata,
    );
  }

  /// Create an authentication error
  factory AppError.auth(
    String message, {
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    return AppError(
      message: message,
      code: 'AUTH_ERROR',
      severity: ErrorSeverity.error,
      timestamp: DateTime.now(),
      context: context,
      metadata: metadata,
    );
  }

  /// Check if this error is recoverable
  bool get isRecoverable => severity != ErrorSeverity.critical;

  /// Check if this error should be retried
  bool get shouldRetry {
    return isRecoverable &&
        (code == 'NETWORK_ERROR' ||
            code == 'TIMEOUT_ERROR' ||
            code == 'DATABASE_ERROR');
  }

  /// Get user-friendly error message
  String get userMessage {
    switch (code) {
      case 'NETWORK_ERROR':
        return 'Network connection failed. Please check your internet connection.';
      case 'TIMEOUT_ERROR':
        return 'Operation timed out. Please try again.';
      case 'DATABASE_ERROR':
        return 'Database error occurred. Please try again.';
      case 'AUTH_ERROR':
        return 'Authentication failed. Please log in again.';
      case 'VALIDATION_ERROR':
        return message; // Validation messages are already user-friendly
      default:
        return 'An error occurred: $message';
    }
  }

  /// Copy with new values
  AppError copyWith({
    String? message,
    String? code,
    ErrorSeverity? severity,
    Map<String, dynamic>? metadata,
    DateTime? timestamp,
    StackTrace? stackTrace,
    String? context,
  }) {
    return AppError(
      message: message ?? this.message,
      code: code ?? this.code,
      severity: severity ?? this.severity,
      metadata: metadata ?? this.metadata,
      timestamp: timestamp ?? this.timestamp,
      stackTrace: stackTrace ?? this.stackTrace,
      context: context ?? this.context,
    );
  }

  @override
  String toString() {
    final buffer = StringBuffer('AppError: $code - $message');
    if (context != null) {
      buffer.write(' (context: $context)');
    }
    if (metadata != null && metadata!.isNotEmpty) {
      buffer.write(' metadata: $metadata');
    }
    return buffer.toString();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AppError &&
        other.message == message &&
        other.code == code &&
        other.severity == severity;
  }

  @override
  int get hashCode => Object.hash(message, code, severity);
}

/// Error severity levels
enum ErrorSeverity {
  /// Informational message, not really an error
  info,

  /// Warning - operation may have issues but can continue
  warning,

  /// Error - operation failed but application can recover
  error,

  /// Critical - severe error requiring immediate attention
  critical,
}

/// Extension for ErrorSeverity
extension ErrorSeverityExtension on ErrorSeverity {
  String get displayName {
    switch (this) {
      case ErrorSeverity.info:
        return 'Info';
      case ErrorSeverity.warning:
        return 'Warning';
      case ErrorSeverity.error:
        return 'Error';
      case ErrorSeverity.critical:
        return 'Critical';
    }
  }

  /// Get color for severity (returns color value as int)
  int get color {
    switch (this) {
      case ErrorSeverity.info:
        return 0xFF2196F3; // Blue
      case ErrorSeverity.warning:
        return 0xFFFFC107; // Amber
      case ErrorSeverity.error:
        return 0xFFF44336; // Red
      case ErrorSeverity.critical:
        return 0xFF9C27B0; // Purple
    }
  }
}
