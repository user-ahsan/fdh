import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'error_handling_service.dart';
import 'performance_logger.dart';
import '../security/pii_sanitizer.dart';

/// Comprehensive logging service for detailed process tracking
class DetailedLogger {
  static const Map<String, String> _logPrefixes = {
    'auth': '🔐',
    'sync': '🔄',
    'db': '🗄️',
    'ui': '🖥️',
    'nav': '🧭',
    'net': '🌐',
    'file': '📁',
    'perf': '⏱️',
    'error': '❌',
    'success': '✅',
    'info': 'ℹ️',
    'warning': '⚠️',
    'debug': '🐛',
  };

  /// Log authentication events
  static void auth(String message, {Map<String, dynamic>? metadata}) {
    _log('auth', message, metadata: metadata);
  }

  /// Log synchronization events
  static void sync(String message, {Map<String, dynamic>? metadata}) {
    _log('sync', message, metadata: metadata);
  }

  /// Log database operations
  static void db(String message, {Map<String, dynamic>? metadata}) {
    _log('db', message, metadata: metadata);
  }

  /// Log UI events
  static void ui(String message, {Map<String, dynamic>? metadata}) {
    _log('ui', message, metadata: metadata);
  }

  /// Log navigation events
  static void nav(String message, {Map<String, dynamic>? metadata}) {
    _log('nav', message, metadata: metadata);
  }

  /// Log network operations
  static void net(String message, {Map<String, dynamic>? metadata}) {
    _log('net', message, metadata: metadata);
  }

  /// Log file operations
  static void file(String message, {Map<String, dynamic>? metadata}) {
    _log('file', message, metadata: metadata);
  }

  /// Log performance events
  static void perf(String message, {Map<String, dynamic>? metadata}) {
    _log('perf', message, metadata: metadata);
  }

  /// Log errors
  static void error(
    String message, {
    Map<String, dynamic>? metadata,
    Object? exception,
  }) {
    _log('error', message, metadata: metadata, exception: exception);
  }

  /// Log success events
  static void success(String message, {Map<String, dynamic>? metadata}) {
    _log('success', message, metadata: metadata);
  }

  /// Log informational events
  static void info(String message, {Map<String, dynamic>? metadata}) {
    _log('info', message, metadata: metadata);
  }

  /// Log warnings
  static void warning(String message, {Map<String, dynamic>? metadata}) {
    _log('warning', message, metadata: metadata);
  }

  /// Log debug information
  static void debug(String message, {Map<String, dynamic>? metadata}) {
    _log('debug', message, metadata: metadata);
  }

  /// Internal logging method
  static void _log(
    String category,
    String message, {
    Map<String, dynamic>? metadata,
    Object? exception,
  }) {
    if (!kDebugMode) return;

    final sanitizedMessage = PiiSanitizer.sanitizeString(message);
    final sanitizedMetadata = PiiSanitizer.sanitizeMetadata(metadata);

    final prefix = _logPrefixes[category] ?? '📝';
    final logMessage = '$prefix [${category.toUpperCase()}] $sanitizedMessage';

    // Log to console
    developer.log(
      logMessage,
      name: 'DetailedLogger',
      time: DateTime.now(),
      error: exception,
    );

    // Log to error handling service for persistence
    if (category == 'error' || exception != null) {
      ErrorHandlingService.handleError(
        sanitizedMessage,
        exception: exception,
        type: ErrorType.application,
        context: 'DetailedLogger.$category',
        metadata: sanitizedMetadata,
      );
    } else {
      ErrorHandlingService.logUserAction(
        sanitizedMessage,
        context: 'DetailedLogger.$category',
        metadata: sanitizedMetadata,
      );
    }

    // Log performance data if available
    if (sanitizedMetadata.containsKey('duration_ms')) {
      PerformanceLogger.logDatabaseOperation(
        sanitizedMessage,
        Duration(milliseconds: sanitizedMetadata['duration_ms']),
        table: sanitizedMetadata['table'],
        rowCount: sanitizedMetadata['row_count'],
      );
    }
  }

  /// Log method entry with timing
  static void methodEntry(String methodName, {Map<String, dynamic>? params}) {
    PerformanceLogger.startTiming(methodName);
    debug('Entering $methodName', metadata: params);
  }

  /// Log method exit with timing
  static void methodExit(String methodName, {Map<String, dynamic>? result}) {
    final duration = PerformanceLogger.endTiming(methodName);
    debug(
      'Exiting $methodName (${duration.inMilliseconds}ms)',
      metadata: result,
    );
  }

  /// Log database query with performance tracking
  static void dbQuery(String query, {int? rowCount, Duration? duration}) {
    final metadata = <String, dynamic>{
      'query': query,
      if (rowCount != null) 'row_count': rowCount,
      if (duration != null) 'duration_ms': duration.inMilliseconds,
    };

    db(
      'Query executed: ${query.length > 50 ? '${query.substring(0, 50)}...' : query}',
      metadata: metadata,
    );

    if (duration != null) {
      PerformanceLogger.logDatabaseOperation(
        query,
        duration,
        rowCount: rowCount,
      );
    }
  }

  /// Log network request with performance tracking
  static void netRequest(
    String endpoint, {
    int? bytesTransferred,
    Duration? duration,
  }) {
    final metadata = <String, dynamic>{
      'endpoint': endpoint,
      if (bytesTransferred != null) 'bytes_transferred': bytesTransferred,
      if (duration != null) 'duration_ms': duration.inMilliseconds,
    };

    net('Request to $endpoint', metadata: metadata);

    if (duration != null) {
      PerformanceLogger.logNetworkOperation(
        'Request to $endpoint',
        duration,
        bytesTransferred: bytesTransferred,
        endpoint: endpoint,
      );
    }
  }

  /// Log user interaction
  static void userInteraction(String action, {Map<String, dynamic>? context}) {
    ui('User action: $action', metadata: context);
  }

  /// Log state changes
  static void stateChange(
    String stateName,
    dynamic oldValue,
    dynamic newValue,
  ) {
    ui('State changed: $stateName from $oldValue to $newValue');
  }

  /// Log business logic events
  static void businessLogic(String event, {Map<String, dynamic>? data}) {
    info('Business logic: $event', metadata: data);
  }

  /// Log system events
  static void systemEvent(String event, {Map<String, dynamic>? data}) {
    info('System event: $event', metadata: data);
  }

  /// Log memory usage (approximate)
  static void memoryCheck({String? context}) {
    PerformanceLogger.logMemoryUsage(context: context);
  }

  /// Log app lifecycle events
  static void lifecycle(String event) {
    systemEvent('App lifecycle: $event');
  }

  /// Log feature usage
  static void featureUsage(String feature, {Map<String, dynamic>? usage}) {
    ui('Feature used: $feature', metadata: usage);
  }

  /// Log data flow events
  static void dataFlow(String direction, String dataType, {int? count}) {
    sync(
      'Data flow: $direction $dataType${count != null ? ' ($count items)' : ''}',
    );
  }

  /// Log configuration changes
  static void configChange(String setting, dynamic oldValue, dynamic newValue) {
    info('Config changed: $setting from $oldValue to $newValue');
  }

  /// Log security events
  static void security(String event, {Map<String, dynamic>? details}) {
    auth('Security: $event', metadata: details);
  }

  /// Log cache operations
  static void cache(String operation, String key, {dynamic value}) {
    db(
      'Cache $operation: $key${value != null ? ' (${value.runtimeType})' : ''}',
    );
  }

  /// Log background task events
  static void backgroundTask(
    String task, {
    String? status,
    Map<String, dynamic>? data,
  }) {
    systemEvent(
      'Background task: $task${status != null ? ' - $status' : ''}',
      data: data,
    );
  }
}
