import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'error_handling_service.dart';

class PerformanceLogger {
  static final Map<String, DateTime> _startTimes = {};
  static final Map<String, List<Duration>> _operationDurations = {};

  /// Start timing an operation
  static void startTiming(String operation) {
    _startTimes[operation] = DateTime.now();
    if (kDebugMode) {
      developer.log('⏱️ [PERF] Started: $operation', name: 'Performance');
    }
  }

  /// End timing an operation and log the duration
  static Duration endTiming(String operation, {String? context}) {
    final startTime = _startTimes.remove(operation);
    if (startTime == null) {
      if (kDebugMode) {
        developer.log('⚠️ [PERF] No start time found for: $operation', name: 'Performance');
      }
      return Duration.zero;
    }

    final duration = DateTime.now().difference(startTime);
    
    // Store duration for analytics
    _operationDurations.putIfAbsent(operation, () => []).add(duration);
    
    // Keep only last 100 measurements per operation
    if (_operationDurations[operation]!.length > 100) {
      _operationDurations[operation]!.removeAt(0);
    }

    final contextStr = context != null ? ' ($context)' : '';
    if (kDebugMode) {
      developer.log(
        '⏱️ [PERF] Completed: $operation${contextStr} - ${duration.inMilliseconds}ms',
        name: 'Performance',
      );
    }

    // Log slow operations as errors for monitoring
    if (duration.inMilliseconds > 1000) {
      ErrorHandlingService.handleError(
        'Slow operation detected: $operation took ${duration.inMilliseconds}ms',
        type: ErrorType.application,
        context: 'Performance',
        metadata: {
          'operation': operation,
          'duration_ms': duration.inMilliseconds,
          'context': context,
        },
      );
    }

    return duration;
  }

  /// Get average duration for an operation
  static Duration? getAverageDuration(String operation) {
    final durations = _operationDurations[operation];
    if (durations == null || durations.isEmpty) return null;
    
    final totalMs = durations.fold<int>(0, (sum, duration) => sum + duration.inMilliseconds);
    return Duration(milliseconds: totalMs ~/ durations.length);
  }

  /// Get performance statistics
  static Map<String, dynamic> getPerformanceStats() {
    final stats = <String, dynamic>{};
    
    for (final operation in _operationDurations.keys) {
      final durations = _operationDurations[operation]!;
      final totalMs = durations.fold<int>(0, (sum, duration) => sum + duration.inMilliseconds);
      final avgMs = totalMs ~/ durations.length;
      final maxMs = durations.map((d) => d.inMilliseconds).reduce((a, b) => a > b ? a : b);
      final minMs = durations.map((d) => d.inMilliseconds).reduce((a, b) => a < b ? a : b);
      
      stats[operation] = {
        'count': durations.length,
        'avg_ms': avgMs,
        'max_ms': maxMs,
        'min_ms': minMs,
        'total_ms': totalMs,
      };
    }
    
    return stats;
  }

  /// Clear performance data
  static void clearStats() {
    _startTimes.clear();
    _operationDurations.clear();
  }

  /// Log memory usage (approximate)
  static void logMemoryUsage({String? context}) {
    if (kDebugMode) {
      // This is a rough approximation - Flutter doesn't provide exact memory stats
      final contextStr = context != null ? ' ($context)' : '';
      developer.log('🧠 [MEM] Memory check${contextStr}', name: 'Performance');
    }
  }

  /// Log database operation performance
  static void logDatabaseOperation(String operation, Duration duration, {String? table, int? rowCount}) {
    final tableStr = table != null ? ' on $table' : '';
    final rowStr = rowCount != null ? ' ($rowCount rows)' : '';
    
    if (kDebugMode) {
      developer.log(
        '🗄️ [DB] $operation${tableStr}${rowStr} - ${duration.inMilliseconds}ms',
        name: 'Database',
      );
    }

    // Log slow database operations
    if (duration.inMilliseconds > 500) {
      ErrorHandlingService.handleError(
        'Slow database operation: $operation took ${duration.inMilliseconds}ms',
        type: ErrorType.application,
        context: 'Database',
        metadata: {
          'operation': operation,
          'duration_ms': duration.inMilliseconds,
          'table': table,
          'row_count': rowCount,
        },
      );
    }
  }

  /// Log network operation performance
  static void logNetworkOperation(String operation, Duration duration, {int? bytesTransferred, String? endpoint}) {
    final bytesStr = bytesTransferred != null ? ' (${bytesTransferred}B)' : '';
    final endpointStr = endpoint != null ? ' to $endpoint' : '';
    
    if (kDebugMode) {
      developer.log(
        '🌐 [NET] $operation${endpointStr}${bytesStr} - ${duration.inMilliseconds}ms',
        name: 'Network',
      );
    }

    // Log slow network operations
    if (duration.inMilliseconds > 2000) {
      ErrorHandlingService.handleError(
        'Slow network operation: $operation took ${duration.inMilliseconds}ms',
        type: ErrorType.application,
        context: 'Network',
        metadata: {
          'operation': operation,
          'duration_ms': duration.inMilliseconds,
          'bytes_transferred': bytesTransferred,
          'endpoint': endpoint,
        },
      );
    }
  }
}
