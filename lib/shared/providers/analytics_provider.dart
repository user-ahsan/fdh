import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/core/performance_monitor.dart';
import '../services/core/memory_manager.dart';

/// Provider for performance metrics
final performanceMetricsProvider = Provider<List<PerformanceMetric>>((ref) {
  return PerformanceMonitor.getAllMetrics();
});

/// Provider for slow operations
final slowOperationsProvider = Provider<List<PerformanceMetric>>((ref) {
  return PerformanceMonitor.getSlowOperations();
});

/// Provider for very slow operations
final verySlowOperationsProvider = Provider<List<PerformanceMetric>>((ref) {
  return PerformanceMonitor.getVerySlowOperations();
});

/// Provider for critical operations
final criticalOperationsProvider = Provider<List<PerformanceMetric>>((ref) {
  return PerformanceMonitor.getCriticalOperations();
});

/// Provider for performance statistics
final performanceStatsProvider = Provider<PerformanceStats>((ref) {
  return PerformanceMonitor.getStats();
});

/// Provider for performance health score
final performanceHealthScoreProvider = Provider<int>((ref) {
  final stats = ref.watch(performanceStatsProvider);
  return stats.healthScore;
});

/// Stream provider for memory usage monitoring
final memoryUsageProvider = StreamProvider<MemoryStats>((ref) async* {
  if (kIsWeb) {
    yield MemoryStats(
      usageKB: 0,
      usageMB: 0,
      timestamp: DateTime.now(),
      status: MemoryHealthStatus.unknown,
    );
    return;
  }

  // Monitor every 30 seconds
  yield* MemoryManager.monitorMemory(interval: const Duration(seconds: 30));
});

/// Provider for current memory usage
final currentMemoryUsageProvider = Provider<double>((ref) {
  if (kIsWeb) return 0;
  return MemoryManager.currentMemoryUsageMB;
});

/// Provider for memory health status
final memoryHealthStatusProvider = Provider<MemoryHealthStatus>((ref) {
  if (kIsWeb) return MemoryHealthStatus.unknown;
  return MemoryManager.healthStatus;
});

/// Provider for checking if memory is critical
final isMemoryCriticalProvider = Provider<bool>((ref) {
  if (kIsWeb) return false;
  return MemoryManager.isMemoryCritical;
});

/// Provider for checking if memory is high
final isMemoryHighProvider = Provider<bool>((ref) {
  if (kIsWeb) return false;
  return MemoryManager.isMemoryHigh;
});

/// Combined performance and memory health provider
final systemHealthProvider = Provider<SystemHealth>((ref) {
  final perfStats = ref.watch(performanceStatsProvider);
  final memoryStatus = ref.watch(memoryHealthStatusProvider);
  final memoryUsageMB = ref.watch(currentMemoryUsageProvider);

  return SystemHealth(
    performanceScore: perfStats.healthScore,
    memoryStatus: memoryStatus,
    memoryUsageMB: memoryUsageMB,
    slowOperations: perfStats.slowOperations,
    criticalOperations: perfStats.criticalOperations,
    averageDurationMs: perfStats.averageDurationMs,
  );
});

/// System health status
class SystemHealth {
  final int performanceScore;
  final MemoryHealthStatus memoryStatus;
  final double memoryUsageMB;
  final int slowOperations;
  final int criticalOperations;
  final int averageDurationMs;

  SystemHealth({
    required this.performanceScore,
    required this.memoryStatus,
    required this.memoryUsageMB,
    required this.slowOperations,
    required this.criticalOperations,
    required this.averageDurationMs,
  });

  /// Get overall health status
  HealthStatus get overallStatus {
    // Check memory
    if (memoryStatus == MemoryHealthStatus.critical) {
      return HealthStatus.critical;
    }

    // Check performance
    if (performanceScore < 50 || criticalOperations > 5) {
      return HealthStatus.critical;
    }

    if (memoryStatus == MemoryHealthStatus.high || performanceScore < 70) {
      return HealthStatus.warning;
    }

    if (memoryStatus == MemoryHealthStatus.elevated || performanceScore < 85) {
      return HealthStatus.fair;
    }

    return HealthStatus.good;
  }

  /// Get health color
  int get healthColor {
    switch (overallStatus) {
      case HealthStatus.good:
        return 0xFF4CAF50; // Green
      case HealthStatus.fair:
        return 0xFF8BC34A; // Light Green
      case HealthStatus.warning:
        return 0xFFFFC107; // Amber
      case HealthStatus.critical:
        return 0xFFF44336; // Red
    }
  }

  /// Get health summary
  String get summary {
    final buffer = StringBuffer();
    buffer.writeln('Performance: ${performanceScore}/100');
    buffer.writeln(
      'Memory: ${memoryUsageMB.toStringAsFixed(1)}MB (${memoryStatus.name})',
    );
    buffer.writeln('Slow Operations: $slowOperations');
    if (criticalOperations > 0) {
      buffer.writeln('⚠️ Critical Operations: $criticalOperations');
    }
    buffer.writeln('Avg Duration: ${averageDurationMs}ms');
    return buffer.toString();
  }

  @override
  String toString() {
    return 'SystemHealth(perf: $performanceScore, memory: ${memoryUsageMB.toStringAsFixed(1)}MB, status: ${overallStatus.name})';
  }
}

/// Overall health status
enum HealthStatus { good, fair, warning, critical }

/// Provider for performance report
final performanceReportProvider = Provider<String>((ref) {
  return PerformanceMonitor.generateReport();
});

/// Provider for memory report
final memoryReportProvider = Provider<String>((ref) {
  if (kIsWeb) return 'Memory monitoring not available on web';
  return MemoryManager.getMemoryReport();
});

/// Stream provider for real-time system health monitoring
final realtimeSystemHealthProvider = StreamProvider<SystemHealth>((ref) async* {
  while (true) {
    // Update every 10 seconds
    await Future.delayed(const Duration(seconds: 10));

    final perfStats = PerformanceMonitor.getStats();
    final memoryStatus = kIsWeb
        ? MemoryHealthStatus.unknown
        : MemoryManager.healthStatus;
    final memoryUsageMB = kIsWeb ? 0.0 : MemoryManager.currentMemoryUsageMB;

    yield SystemHealth(
      performanceScore: perfStats.healthScore,
      memoryStatus: memoryStatus,
      memoryUsageMB: memoryUsageMB,
      slowOperations: perfStats.slowOperations,
      criticalOperations: perfStats.criticalOperations,
      averageDurationMs: perfStats.averageDurationMs,
    );
  }
});
