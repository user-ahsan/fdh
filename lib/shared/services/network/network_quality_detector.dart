import 'dart:async';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/network_quality.dart';
import '../core/error_handling_service.dart';

class NetworkQualityDetector {
  static const Duration _defaultTimeout = Duration(seconds: 5);
  static const int _maxLatencyForExcellent = 50;
  static const int _maxLatencyForGood = 100;
  static const int _maxLatencyForFair = 300;

  static Future<NetworkQuality> detect() async {
    try {
      final metrics = await _measureLatency();
      return metrics.toQuality();
    } catch (e) {
      return NetworkQuality.offline;
    }
  }

  static Future<NetworkQualityMetrics> _measureLatency() async {
    final stopwatch = Stopwatch()..start();

    try {
      await Supabase.instance.client
          .from('orders')
          .select('id')
          .limit(1)
          .timeout(_defaultTimeout);

      stopwatch.stop();
      final latency = stopwatch.elapsedMilliseconds;

      return NetworkQualityMetrics(
        latencyMs: latency,
        packetLoss: 0.0,
        measuredAt: DateTime.now(),
      );
    } on TimeoutException {
      return NetworkQualityMetrics(
        latencyMs: 5000,
        packetLoss: 0.0,
        measuredAt: DateTime.now(),
      );
    } on SocketException {
      rethrow;
    } catch (e) {
      stopwatch.stop();
      final latency = stopwatch.elapsedMilliseconds;

      return NetworkQualityMetrics(
        latencyMs: latency > 1000 ? latency : 1000,
        packetLoss: 0.0,
        measuredAt: DateTime.now(),
      );
    }
  }

  static Future<NetworkQuality> detectWithMultipleSamples({
    int sampleCount = 3,
  }) async {
    final latencies = <int>[];

    for (int i = 0; i < sampleCount; i++) {
      try {
        final metrics = await _measureLatency();
        latencies.add(metrics.latencyMs);

        if (i < sampleCount - 1) {
          await Future.delayed(const Duration(milliseconds: 500));
        }
      } catch (e) {
        if (e is SocketException) {
          return NetworkQuality.offline;
        }
        latencies.add(5000);
      }
    }

    if (latencies.isEmpty) {
      return NetworkQuality.offline;
    }

    latencies.sort();
    final medianLatency = latencies[latencies.length ~/ 2];

    if (medianLatency < _maxLatencyForExcellent) {
      return NetworkQuality.excellent;
    } else if (medianLatency < _maxLatencyForGood) {
      return NetworkQuality.good;
    } else if (medianLatency < _maxLatencyForFair) {
      return NetworkQuality.fair;
    } else {
      return NetworkQuality.poor;
    }
  }

  static Stream<NetworkQuality> monitorQuality({
    Duration interval = const Duration(minutes: 2),
  }) async* {
    while (true) {
      try {
        final quality = await detect();
        yield quality;
        await Future.delayed(interval);
      } catch (e) {
        ErrorHandlingService.handleError(
          'Network quality monitoring error: $e',
          exception: e,
          type: ErrorType.network,
          context: 'NetworkQualityDetector.monitorQuality',
        );
        yield NetworkQuality.offline;
        await Future.delayed(interval);
      }
    }
  }

  static Future<bool> isNetworkHealthy() async {
    final quality = await detect();
    return quality.isGoodEnough;
  }

  static Future<bool> canHandleLargeUpload() async {
    final quality = await detect();
    return quality == NetworkQuality.excellent ||
        quality == NetworkQuality.good;
  }
}
