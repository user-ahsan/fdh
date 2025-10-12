import 'dart:io';
import 'package:flutter/foundation.dart';

/// Performance metric data
class PerformanceMetric {
  final String name;
  final Duration duration;
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;
  final String? context;

  PerformanceMetric({
    required this.name,
    required this.duration,
    required this.timestamp,
    this.metadata,
    this.context,
  });

  /// Get duration in milliseconds
  int get durationMs => duration.inMilliseconds;

  /// Check if this is a slow operation (> 100ms)
  bool get isSlow => durationMs > 100;

  /// Check if this is very slow (> 500ms)
  bool get isVerySlow => durationMs > 500;

  /// Check if this is critical (> 1000ms)
  bool get isCritical => durationMs > 1000;

  @override
  String toString() {
    final buffer = StringBuffer('PerformanceMetric($name: ${durationMs}ms');
    if (context != null) {
      buffer.write(', context: $context');
    }
    if (metadata != null && metadata!.isNotEmpty) {
      buffer.write(', metadata: $metadata');
    }
    buffer.write(')');
    return buffer.toString();
  }
}

/// Performance monitoring service
class PerformanceMonitor {
  static final Map<String, PerformanceMetric> _metrics = {};
  static final Map<String, DateTime> _startTimes = {};
  static final List<PerformanceMetric> _history = [];
  static const int _maxHistorySize = 1000;

  /// Start timing an operation
  static void startTiming(String name) {
    _startTimes[name] = DateTime.now();
  }

  /// End timing an operation and record the metric
  static void endTiming(
    String name, {
    Map<String, dynamic>? metadata,
    String? context,
  }) {
    final startTime = _startTimes[name];
    if (startTime == null) {
      print('[PerformanceMonitor] WARNING: No start time found for: $name');
      return;
    }

    final duration = DateTime.now().difference(startTime);
    final metric = PerformanceMetric(
      name: name,
      duration: duration,
      timestamp: DateTime.now(),
      metadata: metadata,
      context: context,
    );

    // Store metric
    _metrics[name] = metric;
    _startTimes.remove(name);

    // Add to history
    _history.add(metric);
    if (_history.length > _maxHistorySize) {
      _history.removeAt(0); // Remove oldest
    }

    // Log warnings for slow operations
    if (metric.isCritical) {
      print(
        '[Performance] 🔴 CRITICAL: $name took ${metric.durationMs}ms ${context != null ? "($context)" : ""}',
      );
    } else if (metric.isVerySlow) {
      print(
        '[Performance] 🟠 VERY SLOW: $name took ${metric.durationMs}ms ${context != null ? "($context)" : ""}',
      );
    } else if (metric.isSlow) {
      print(
        '[Performance] 🟡 SLOW: $name took ${metric.durationMs}ms ${context != null ? "($context)" : ""}',
      );
    } else {
      print(
        '[Performance] ✅ $name took ${metric.durationMs}ms ${context != null ? "($context)" : ""}',
      );
    }
  }

  /// Get a specific metric
  static PerformanceMetric? getMetric(String name) {
    return _metrics[name];
  }

  /// Get all metrics
  static List<PerformanceMetric> getAllMetrics() {
    return _metrics.values.toList();
  }

  /// Get slow operations (> 100ms)
  static List<PerformanceMetric> getSlowOperations() {
    return _metrics.values.where((m) => m.isSlow).toList()
      ..sort((a, b) => b.duration.compareTo(a.duration));
  }

  /// Get very slow operations (> 500ms)
  static List<PerformanceMetric> getVerySlowOperations() {
    return _metrics.values.where((m) => m.isVerySlow).toList()
      ..sort((a, b) => b.duration.compareTo(a.duration));
  }

  /// Get critical operations (> 1000ms)
  static List<PerformanceMetric> getCriticalOperations() {
    return _metrics.values.where((m) => m.isCritical).toList()
      ..sort((a, b) => b.duration.compareTo(a.duration));
  }

  /// Get metric history
  static List<PerformanceMetric> getHistory({int? limit}) {
    if (limit == null) return List.from(_history);
    final start = _history.length > limit ? _history.length - limit : 0;
    return _history.sublist(start);
  }

  /// Get metrics by name pattern
  static List<PerformanceMetric> getMetricsByPattern(String pattern) {
    return _history.where((m) => m.name.contains(pattern)).toList();
  }

  /// Get average duration for a specific operation
  static Duration? getAverageDuration(String name) {
    final metrics = _history.where((m) => m.name == name).toList();
    if (metrics.isEmpty) return null;

    final totalMs = metrics.fold<int>(0, (sum, m) => sum + m.durationMs);
    return Duration(milliseconds: totalMs ~/ metrics.length);
  }

  /// Get performance statistics
  static PerformanceStats getStats() {
    final all = _history;
    if (all.isEmpty) {
      return PerformanceStats(
        totalOperations: 0,
        slowOperations: 0,
        verySlowOperations: 0,
        criticalOperations: 0,
        averageDurationMs: 0,
      );
    }

    final slow = all.where((m) => m.isSlow).length;
    final verySlow = all.where((m) => m.isVerySlow).length;
    final critical = all.where((m) => m.isCritical).length;
    final avgMs = all.fold<int>(0, (sum, m) => sum + m.durationMs) / all.length;

    return PerformanceStats(
      totalOperations: all.length,
      slowOperations: slow,
      verySlowOperations: verySlow,
      criticalOperations: critical,
      averageDurationMs: avgMs.toInt(),
    );
  }

  /// Clear all metrics
  static void clear() {
    _metrics.clear();
    _startTimes.clear();
  }

  /// Clear history
  static void clearHistory() {
    _history.clear();
  }

  /// Log memory usage
  static void logMemoryUsage(String context) {
    if (kIsWeb) {
      print('[Performance] Memory monitoring not available on web');
      return;
    }

    try {
      final usage = ProcessInfo.currentRss ~/ (1024 * 1024); // MB
      print('[Performance] Memory usage ($context): ${usage}MB');

      if (usage > 500) {
        print('[Performance] 🔴 HIGH MEMORY: ${usage}MB');
      } else if (usage > 300) {
        print('[Performance] 🟡 ELEVATED MEMORY: ${usage}MB');
      }
    } catch (e) {
      print('[Performance] Error getting memory usage: $e');
    }
  }

  /// Generate performance report
  static String generateReport() {
    final buffer = StringBuffer();
    buffer.writeln('=== Performance Report ===');
    buffer.writeln('Generated: ${DateTime.now()}');
    buffer.writeln();

    final stats = getStats();
    buffer.writeln('Statistics:');
    buffer.writeln('  Total Operations: ${stats.totalOperations}');
    buffer.writeln('  Slow Operations (>100ms): ${stats.slowOperations}');
    buffer.writeln('  Very Slow (>500ms): ${stats.verySlowOperations}');
    buffer.writeln('  Critical (>1000ms): ${stats.criticalOperations}');
    buffer.writeln('  Average Duration: ${stats.averageDurationMs}ms');
    buffer.writeln();

    final critical = getCriticalOperations();
    if (critical.isNotEmpty) {
      buffer.writeln('Critical Operations:');
      for (final metric in critical.take(10)) {
        buffer.writeln('  - ${metric.name}: ${metric.durationMs}ms');
      }
      buffer.writeln();
    }

    final verySlow = getVerySlowOperations();
    if (verySlow.isNotEmpty) {
      buffer.writeln('Very Slow Operations:');
      for (final metric in verySlow.take(10)) {
        buffer.writeln('  - ${metric.name}: ${metric.durationMs}ms');
      }
      buffer.writeln();
    }

    if (!kIsWeb) {
      try {
        final memoryMB = ProcessInfo.currentRss ~/ (1024 * 1024);
        buffer.writeln('Memory Usage: ${memoryMB}MB');
      } catch (e) {
        buffer.writeln('Memory Usage: N/A');
      }
    }

    return buffer.toString();
  }

  /// Monitor an async operation
  static Future<T> monitor<T>(
    String name,
    Future<T> Function() operation, {
    Map<String, dynamic>? metadata,
    String? context,
  }) async {
    startTiming(name);
    try {
      return await operation();
    } finally {
      endTiming(name, metadata: metadata, context: context);
    }
  }
}

/// Performance statistics
class PerformanceStats {
  final int totalOperations;
  final int slowOperations;
  final int verySlowOperations;
  final int criticalOperations;
  final int averageDurationMs;

  PerformanceStats({
    required this.totalOperations,
    required this.slowOperations,
    required this.verySlowOperations,
    required this.criticalOperations,
    required this.averageDurationMs,
  });

  /// Get percentage of slow operations
  double get slowPercentage {
    if (totalOperations == 0) return 0;
    return (slowOperations / totalOperations) * 100;
  }

  /// Get health score (0-100, higher is better)
  int get healthScore {
    if (totalOperations == 0) return 100;

    final criticalPenalty = (criticalOperations / totalOperations) * 50;
    final verySlowPenalty = (verySlowOperations / totalOperations) * 30;
    final slowPenalty = (slowOperations / totalOperations) * 20;

    final score = 100 - (criticalPenalty + verySlowPenalty + slowPenalty);
    return score.clamp(0, 100).toInt();
  }

  @override
  String toString() {
    return 'PerformanceStats(total: $totalOperations, slow: $slowOperations, avg: ${averageDurationMs}ms, health: $healthScore)';
  }
}
