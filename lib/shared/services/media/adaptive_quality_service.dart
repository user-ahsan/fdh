import '../../models/network_quality.dart';
import '../network/bandwidth_estimator.dart';
import '../network/network_quality_detector.dart';

class AdaptiveQualityService {
  static Future<ImageQualitySettings> getRecommendedSettings() async {
    final quality = await NetworkQualityDetector.detect();
    return getSettingsForQuality(quality);
  }

  static ImageQualitySettings getSettingsForQuality(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return const ImageQualitySettings(
          jpegQuality: 85,
          maxWidth: 1920,
          maxHeight: 1080,
          description: 'High quality',
        );
      case NetworkQuality.fair:
        return const ImageQualitySettings(
          jpegQuality: 75,
          maxWidth: 1280,
          maxHeight: 720,
          description: 'Medium quality (optimized for fair network)',
        );
      case NetworkQuality.poor:
        return const ImageQualitySettings(
          jpegQuality: 65,
          maxWidth: 960,
          maxHeight: 540,
          description: 'Lower quality (optimized for slow network)',
        );
      case NetworkQuality.offline:
        return const ImageQualitySettings(
          jpegQuality: 60,
          maxWidth: 800,
          maxHeight: 600,
          description: 'Basic quality (network unavailable)',
        );
    }
  }

  static Future<bool> shouldOptimizeForNetwork() async {
    final estimate = await BandwidthEstimator.estimate();
    return estimate.quality == NetworkQuality.fair ||
        estimate.quality == NetworkQuality.poor ||
        estimate.quality == NetworkQuality.offline;
  }

  static Future<int> getRecommendedJpegQuality() async {
    return await BandwidthEstimator.recommendJpegQuality();
  }

  static Future<ImageDimensions> getRecommendedDimensions() async {
    final quality = await NetworkQualityDetector.detect();
    final settings = getSettingsForQuality(quality);
    return ImageDimensions(
      width: settings.maxWidth,
      height: settings.maxHeight,
    );
  }

  static String getOptimizationMessage(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return '';
      case NetworkQuality.fair:
        return 'Image quality adjusted for network conditions';
      case NetworkQuality.poor:
        return 'Image quality reduced due to slow network';
      case NetworkQuality.offline:
        return 'Using minimal quality - network unavailable';
    }
  }
}

class ImageQualitySettings {
  final int jpegQuality;
  final int maxWidth;
  final int maxHeight;
  final String description;

  const ImageQualitySettings({
    required this.jpegQuality,
    required this.maxWidth,
    required this.maxHeight,
    required this.description,
  });
}

class ImageDimensions {
  final int width;
  final int height;

  const ImageDimensions({required this.width, required this.height});
}
