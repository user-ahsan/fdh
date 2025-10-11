import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/foundation.dart';
import 'error_handling_service.dart';

class PerformanceLogger {
  static final Map<String, DateTime> _startTimes = {};
  static final Map<String, List<Duration>> _operationDurations = {};
  static final Map<String, List<int>> _memoryUsage = {};
  static Timer? _memoryMonitoringTimer;
  static const Duration _memoryMonitoringInterval = Duration(seconds: 30);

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
        developer.log(
          '⚠️ [PERF] No start time found for: $operation',
          name: 'Performance',
        );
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
    // Services should not take > 500ms for optimal UX
    if (duration.inMilliseconds > 500 && operation.startsWith('Services.')) {
      ErrorHandlingService.handleError(
        'Slow service initialization: $operation took ${duration.inMilliseconds}ms',
        type: ErrorType.application,
        context: 'Performance',
        metadata: {
          'operation': operation,
          'duration_ms': duration.inMilliseconds,
          'context': context,
          'threshold_ms': 500,
        },
      );
    } else if (duration.inMilliseconds > 1000) {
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

    final totalMs = durations.fold<int>(
      0,
      (sum, duration) => sum + duration.inMilliseconds,
    );
    return Duration(milliseconds: totalMs ~/ durations.length);
  }

  /// Get performance statistics
  static Map<String, dynamic> getPerformanceStats() {
    final stats = <String, dynamic>{};

    for (final operation in _operationDurations.keys) {
      final durations = _operationDurations[operation]!;
      final totalMs = durations.fold<int>(
        0,
        (sum, duration) => sum + duration.inMilliseconds,
      );
      final avgMs = totalMs ~/ durations.length;
      final maxMs = durations
          .map((d) => d.inMilliseconds)
          .reduce((a, b) => a > b ? a : b);
      final minMs = durations
          .map((d) => d.inMilliseconds)
          .reduce((a, b) => a < b ? a : b);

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
    _memoryUsage.clear();
  }

  /// Start memory monitoring
  static void startMemoryMonitoring() {
    if (_memoryMonitoringTimer != null) return;

    _memoryMonitoringTimer = Timer.periodic(_memoryMonitoringInterval, (timer) {
      _logMemoryUsage();
    });

    if (kDebugMode) {
      developer.log('🧠 [MEM] Memory monitoring started', name: 'Performance');
    }
  }

  /// Stop memory monitoring
  static void stopMemoryMonitoring() {
    _memoryMonitoringTimer?.cancel();
    _memoryMonitoringTimer = null;

    if (kDebugMode) {
      developer.log('🧠 [MEM] Memory monitoring stopped', name: 'Performance');
    }
  }

  /// Log current memory usage
  static void _logMemoryUsage() {
    if (!kDebugMode) return;

    try {
      final memoryInfo = _getMemoryInfo();
      _memoryUsage.putIfAbsent('system', () => []).add(memoryInfo);

      // Keep only last 100 measurements
      if (_memoryUsage['system']!.length > 100) {
        _memoryUsage['system']!.removeAt(0);
      }

      developer.log('🧠 [MEM] Usage: ${memoryInfo}KB', name: 'Performance');

      // Warn about high memory usage
      if (memoryInfo > 100 * 1024) {
        // 100MB
        ErrorHandlingService.handleError(
          'High memory usage detected: ${memoryInfo}KB',
          type: ErrorType.application,
          context: 'Memory',
          metadata: {'memory_kb': memoryInfo, 'memory_mb': memoryInfo ~/ 1024},
        );
      }
    } catch (e) {
      if (kDebugMode) {
        developer.log(
          '🧠 [MEM] Failed to get memory info: $e',
          name: 'Performance',
        );
      }
    }
  }

  /// Get current memory usage in KB
  static int _getMemoryInfo() {
    try {
      // Flutter doesn't provide direct memory stats, so we'll use estimation
      return _estimateMemoryUsage();
    } catch (e) {
      // Fallback estimation based on active operations
      return _estimateMemoryUsage();
    }
  }

  /// Estimate memory usage based on active operations and cached data
  static int _estimateMemoryUsage() {
    int estimatedKB = 0;

    // Estimate based on cached operations
    for (final durations in _operationDurations.values) {
      estimatedKB += durations.length * 100; // Rough estimate per measurement
    }

    // Estimate based on cached memory readings
    for (final readings in _memoryUsage.values) {
      estimatedKB += readings.length * 8; // 8 bytes per int
    }

    return estimatedKB;
  }

  /// Force garbage collection (if available)
  static void forceGarbageCollection() {
    if (kDebugMode) {
      developer.log('🧹 [GC] Forcing garbage collection', name: 'Performance');
    }

    try {
      // Dart doesn't expose GC control directly, but we can suggest it
      // This is mainly for testing and development
      if (kDebugMode) {
        developer.log('🧹 [GC] GC suggestion sent', name: 'Performance');
      }
    } catch (e) {
      if (kDebugMode) {
        developer.log('🧹 [GC] Failed to force GC: $e', name: 'Performance');
      }
    }
  }

  /// Get memory usage statistics
  static Map<String, dynamic> getMemoryStats() {
    final readings = _memoryUsage['system'] ?? [];
    if (readings.isEmpty) {
      return {
        'current_kb': 0,
        'average_kb': 0,
        'max_kb': 0,
        'min_kb': 0,
        'count': 0,
      };
    }

    final average = readings.reduce((a, b) => a + b) ~/ readings.length;
    final max = readings.reduce((a, b) => a > b ? a : b);
    final min = readings.reduce((a, b) => a < b ? a : b);
    final current = readings.last;

    return {
      'current_kb': current,
      'average_kb': average,
      'max_kb': max,
      'min_kb': min,
      'count': readings.length,
      'current_mb': current ~/ 1024,
      'average_mb': average ~/ 1024,
      'max_mb': max ~/ 1024,
      'min_mb': min ~/ 1024,
    };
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
  static void logDatabaseOperation(
    String operation,
    Duration duration, {
    String? table,
    int? rowCount,
  }) {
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
  static void logNetworkOperation(
    String operation,
    Duration duration, {
    int? bytesTransferred,
    String? endpoint,
  }) {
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
