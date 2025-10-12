import 'dart:io';
import 'package:flutter/foundation.dart';

/// Memory management and monitoring service
class MemoryManager {
  static final Map<String, int> _memorySnapshots = {};
  static DateTime? _lastGCTrigger;

  /// Get current memory usage in KB
  static int get currentMemoryUsage {
    if (kIsWeb) return 0;
    try {
      return ProcessInfo.currentRss ~/ 1024; // Convert bytes to KB
    } catch (e) {
      print('[MemoryManager] Error getting memory usage: $e');
      return 0;
    }
  }

  /// Get current memory usage in MB
  static double get currentMemoryUsageMB {
    return currentMemoryUsage / 1024;
  }

  /// Log memory usage with context
  static void logMemoryUsage(String context) {
    final usage = currentMemoryUsage;
    final usageMB = currentMemoryUsageMB;

    // Store snapshot
    _memorySnapshots[context] = usage;

    print('[Memory] $context: ${usageMB.toStringAsFixed(2)}MB (${usage}KB)');

    // Warn if memory usage is high
    if (usage > 500000) {
      // 500MB = 500,000KB
      print(
        '[Memory] ⚠️ WARNING: High memory usage detected! (${usageMB.toStringAsFixed(2)}MB)',
      );
    } else if (usage > 300000) {
      // 300MB
      print(
        '[Memory] ⚠️ CAUTION: Elevated memory usage (${usageMB.toStringAsFixed(2)}MB)',
      );
    }
  }

  /// Compare memory usage between two snapshots
  static void compareMemoryUsage(String beforeContext, String afterContext) {
    final before = _memorySnapshots[beforeContext];
    final after = _memorySnapshots[afterContext];

    if (before == null || after == null) {
      print('[Memory] Cannot compare - missing snapshot(s)');
      return;
    }

    final diff = after - before;
    final diffMB = diff / 1024;

    if (diff > 0) {
      print(
        '[Memory] Memory increased by ${diffMB.toStringAsFixed(2)}MB ($beforeContext → $afterContext)',
      );
    } else if (diff < 0) {
      print(
        '[Memory] Memory decreased by ${(-diffMB).toStringAsFixed(2)}MB ($beforeContext → $afterContext)',
      );
    } else {
      print('[Memory] No memory change ($beforeContext → $afterContext)');
    }
  }

  /// Get memory snapshot for a specific context
  static int? getMemorySnapshot(String context) {
    return _memorySnapshots[context];
  }

  /// Clear all memory snapshots
  static void clearSnapshots() {
    _memorySnapshots.clear();
  }

  /// Trigger garbage collection (suggestive, not guaranteed)
  static Future<void> performGarbageCollection() async {
    if (kIsWeb) {
      print('[Memory] GC not available on web platform');
      return;
    }

    // Rate limit GC triggers to once per minute
    if (_lastGCTrigger != null) {
      final elapsed = DateTime.now().difference(_lastGCTrigger!);
      if (elapsed < const Duration(minutes: 1)) {
        print(
          '[Memory] GC trigger rate-limited (last triggered ${elapsed.inSeconds}s ago)',
        );
        return;
      }
    }

    print('[Memory] Suggesting garbage collection...');
    final before = currentMemoryUsage;

    // Create temporary objects to trigger GC
    final temp = List.generate(10000, (i) => List.generate(100, (j) => i * j));
    // Force evaluation
    temp.first.last;

    // Wait a bit for GC to occur
    await Future.delayed(const Duration(milliseconds: 100));

    final after = currentMemoryUsage;
    final freed = before - after;

    if (freed > 0) {
      print(
        '[Memory] GC freed approximately ${(freed / 1024).toStringAsFixed(2)}MB',
      );
    } else {
      print('[Memory] GC completed (no significant memory freed)');
    }

    _lastGCTrigger = DateTime.now();
  }

  /// Check if memory usage is critical
  static bool get isMemoryCritical {
    if (kIsWeb) return false;
    return currentMemoryUsage > 700000; // 700MB
  }

  /// Check if memory usage is high
  static bool get isMemoryHigh {
    if (kIsWeb) return false;
    return currentMemoryUsage > 500000; // 500MB
  }

  /// Get memory health status
  static MemoryHealthStatus get healthStatus {
    if (kIsWeb) return MemoryHealthStatus.unknown;

    final usage = currentMemoryUsage;
    if (usage > 700000) return MemoryHealthStatus.critical;
    if (usage > 500000) return MemoryHealthStatus.high;
    if (usage > 300000) return MemoryHealthStatus.elevated;
    return MemoryHealthStatus.normal;
  }

  /// Get detailed memory report
  static String getMemoryReport() {
    if (kIsWeb) return 'Memory monitoring not available on web';

    final usage = currentMemoryUsage;
    final usageMB = currentMemoryUsageMB;
    final status = healthStatus;

    final buffer = StringBuffer();
    buffer.writeln('=== Memory Report ===');
    buffer.writeln(
      'Current Usage: ${usageMB.toStringAsFixed(2)}MB (${usage}KB)',
    );
    buffer.writeln('Health Status: ${status.name}');

    if (_memorySnapshots.isNotEmpty) {
      buffer.writeln('\nSnapshots:');
      _memorySnapshots.forEach((context, snapshot) {
        final snapshotMB = snapshot / 1024;
        buffer.writeln('  - $context: ${snapshotMB.toStringAsFixed(2)}MB');
      });
    }

    return buffer.toString();
  }

  /// Monitor memory usage over time
  static Stream<MemoryStats> monitorMemory({
    Duration interval = const Duration(seconds: 30),
  }) async* {
    while (true) {
      await Future.delayed(interval);

      if (!kIsWeb) {
        yield MemoryStats(
          usageKB: currentMemoryUsage,
          usageMB: currentMemoryUsageMB,
          timestamp: DateTime.now(),
          status: healthStatus,
        );
      }
    }
  }
}

/// Memory health status
enum MemoryHealthStatus { normal, elevated, high, critical, unknown }

/// Memory statistics snapshot
class MemoryStats {
  final int usageKB;
  final double usageMB;
  final DateTime timestamp;
  final MemoryHealthStatus status;

  MemoryStats({
    required this.usageKB,
    required this.usageMB,
    required this.timestamp,
    required this.status,
  });

  @override
  String toString() {
    return 'MemoryStats(${usageMB.toStringAsFixed(2)}MB, $status, ${timestamp.toIso8601String()})';
  }
}
