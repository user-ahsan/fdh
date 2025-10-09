import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/network_quality.dart';
import '../core/error_handling_service.dart';

class BandwidthEstimator {
  static const int _testFileSizeBytes = 100 * 1024;
  static const Duration _testTimeout = Duration(seconds: 10);
  static final Map<String, BandwidthEstimate> _cache = {};
  static const Duration _cacheValidity = Duration(minutes: 5);

  static Future<BandwidthEstimate> estimate() async {
    final cached = _getCachedEstimate();
    if (cached != null) {
      return cached;
    }

    try {
      final estimate = await _performBandwidthTest();
      _cacheEstimate(estimate);
      return estimate;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Bandwidth estimation failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'BandwidthEstimator.estimate',
      );

      return BandwidthEstimate(
        mbps: 0.0,
        quality: NetworkQuality.offline,
        measuredAt: DateTime.now(),
      );
    }
  }

  static Future<BandwidthEstimate> _performBandwidthTest() async {
    final stopwatch = Stopwatch()..start();

    try {
      final testData = Uint8List(_testFileSizeBytes);
      for (int i = 0; i < testData.length; i++) {
        testData[i] = i % 256;
      }

      final tempFileName =
          'bandwidth_test_${DateTime.now().millisecondsSinceEpoch}.dat';

      await Supabase.instance.client.storage
          .from('attachments')
          .uploadBinary(
            'bandwidth_test/$tempFileName',
            testData,
            fileOptions: const FileOptions(upsert: true),
          )
          .timeout(_testTimeout);

      stopwatch.stop();

      Future.microtask(() async {
        try {
          await Supabase.instance.client.storage.from('attachments').remove([
            'bandwidth_test/$tempFileName',
          ]);
        } catch (_) {}
      });

      final elapsedSeconds = stopwatch.elapsedMilliseconds / 1000.0;
      final mbps = (_testFileSizeBytes * 8) / (elapsedSeconds * 1000000);

      final quality = _qualityFromMbps(mbps);

      return BandwidthEstimate(
        mbps: mbps,
        quality: quality,
        measuredAt: DateTime.now(),
      );
    } on TimeoutException {
      return BandwidthEstimate(
        mbps: 0.1,
        quality: NetworkQuality.poor,
        measuredAt: DateTime.now(),
      );
    } on SocketException {
      return BandwidthEstimate(
        mbps: 0.0,
        quality: NetworkQuality.offline,
        measuredAt: DateTime.now(),
      );
    }
  }

  static NetworkQuality _qualityFromMbps(double mbps) {
    if (mbps > 10.0) return NetworkQuality.excellent;
    if (mbps > 5.0) return NetworkQuality.good;
    if (mbps > 1.0) return NetworkQuality.fair;
    return NetworkQuality.poor;
  }

  static BandwidthEstimate? _getCachedEstimate() {
    final cached = _cache['latest'];
    if (cached == null) return null;

    final age = DateTime.now().difference(cached.measuredAt);
    if (age > _cacheValidity) {
      _cache.remove('latest');
      return null;
    }

    return cached;
  }

  static void _cacheEstimate(BandwidthEstimate estimate) {
    _cache['latest'] = estimate;
  }

  static void clearCache() {
    _cache.clear();
  }

  static Future<int> recommendChunkSize({required int fileSizeBytes}) async {
    final estimate = await BandwidthEstimator.estimate();

    if (estimate.quality == NetworkQuality.excellent) {
      return 1024 * 1024;
    } else if (estimate.quality == NetworkQuality.good) {
      return 512 * 1024;
    } else if (estimate.quality == NetworkQuality.fair) {
      return 256 * 1024;
    } else {
      return 128 * 1024;
    }
  }

  static Future<int> recommendJpegQuality() async {
    final estimate = await BandwidthEstimator.estimate();

    if (estimate.quality == NetworkQuality.excellent ||
        estimate.quality == NetworkQuality.good) {
      return 85;
    } else if (estimate.quality == NetworkQuality.fair) {
      return 75;
    } else {
      return 65;
    }
  }

  static Future<bool> shouldUseAdaptiveQuality() async {
    final estimate = await BandwidthEstimator.estimate();
    return estimate.quality.isSlow;
  }
}
