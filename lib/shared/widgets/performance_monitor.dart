import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'dart:developer' as developer;

import 'performance_logger.dart';

class PerformanceMonitor extends StatefulWidget {
  const PerformanceMonitor({Key? key}) : super(key: key);

  @override
  State<PerformanceMonitor> createState() => _PerformanceMonitorState();
}

class _PerformanceMonitorState extends State<PerformanceMonitor> {
  Map<String, dynamic> _stats = {};
  bool _isVisible = false;

  @override
  void initState() {
    super.initState();
    _updateStats();
  }

  void _updateStats() {
    setState(() {
      _stats = PerformanceLogger.getPerformanceStats();
    });
  }

  void _clearStats() {
    PerformanceLogger.clearStats();
    _updateStats();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return const SizedBox.shrink();

    return Positioned(
      top: 50,
      right: 10,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // Toggle button
          FloatingActionButton.small(
            onPressed: () {
              setState(() {
                _isVisible = !_isVisible;
              });
            },
            backgroundColor: _isVisible ? Colors.red : Colors.blue,
            child: Icon(
              _isVisible ? Icons.close : Icons.speed,
              color: Colors.white,
            ),
          ),
          
          if (_isVisible) ...[
            const SizedBox(height: 10),
            Container(
              width: 300,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white24),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Performance Monitor',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      IconButton(
                        onPressed: _clearStats,
                        icon: const Icon(Icons.clear, color: Colors.white),
                        iconSize: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_stats.isEmpty)
                    const Text(
                      'No performance data yet',
                      style: TextStyle(color: Colors.grey),
                    )
                  else
                    ..._stats.entries.map((entry) {
                      final operation = entry.key;
                      final data = entry.value as Map<String, dynamic>;
                      final avgMs = data['avg_ms'] as int;
                      final count = data['count'] as int;
                      final maxMs = data['max_ms'] as int;
                      final minMs = data['min_ms'] as int;
                      
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              operation,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            Text(
                              'Avg: ${avgMs}ms | Count: $count | Range: ${minMs}-${maxMs}ms',
                              style: const TextStyle(
                                color: Colors.grey,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  const SizedBox(height: 8),
                  ElevatedButton(
                    onPressed: _updateStats,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.blue,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Refresh'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Debug-only performance overlay that can be added to any screen
class PerformanceOverlay extends StatelessWidget {
  final Widget child;
  
  const PerformanceOverlay({
    Key? key,
    required this.child,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return child;
    
    return Stack(
      children: [
        child,
        const PerformanceMonitor(),
      ],
    );
  }
}

/// Mixin for widgets that want to log their build performance
mixin PerformanceLoggingMixin<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    PerformanceLogger.startTiming('${T.toString()}_build');
  }

  @override
  Widget build(BuildContext context) {
    PerformanceLogger.endTiming('${T.toString()}_build');
    PerformanceLogger.startTiming('${T.toString()}_build');
    return buildWidget(context);
  }

  Widget buildWidget(BuildContext context);
}
