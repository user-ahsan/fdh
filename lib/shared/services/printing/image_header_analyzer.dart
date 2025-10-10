import 'dart:io';
import 'package:image/image.dart' as img;
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';

class ImageHeaderAnalyzer {
  static const double recommendedWidthMm = 148.0; // A5 width
  static const double recommendedHeightMm = 40.0; // Optimal header height
  static const double mmToPx = 11.811; // at 300 DPI
  static const int recommendedWidthPx = 1748; // 148mm at 300 DPI
  static const int recommendedHeightPx = 472; // 40mm at 300 DPI
  static const double optimalAspectRatio = 4.37; // width/height

  static Future<ImageAnalysisResult?> analyzeImage(String imagePath) async {
    PerformanceLogger.startTiming('ImageHeader.analyze');
    print('[ImageAnalyzer] Analyzing image: $imagePath');

    try {
      final file = File(imagePath);
      if (!await file.exists()) {
        print('[ImageAnalyzer] File does not exist');
        return null;
      }

      final bytes = await file.readAsBytes();
      print(
        '[ImageAnalyzer] File size: ${(bytes.length / 1024).toStringAsFixed(2)} KB',
      );

      final image = img.decodeImage(bytes);
      if (image == null) {
        print('[ImageAnalyzer] Failed to decode image');
        ErrorHandlingService.handleError(
          'Failed to decode image for analysis',
          type: ErrorType.file,
          context: 'ImageHeaderAnalyzer.analyzeImage',
        );
        return null;
      }

      final width = image.width;
      final height = image.height;
      final aspectRatio = width / height;

      print('[ImageAnalyzer] Dimensions: ${width}x${height}px');
      print('[ImageAnalyzer] Aspect ratio: ${aspectRatio.toStringAsFixed(2)}');

      final widthMm = width / mmToPx;
      final heightMm = height / mmToPx;
      print(
        '[ImageAnalyzer] Physical size: ${widthMm.toStringAsFixed(1)}x${heightMm.toStringAsFixed(1)}mm',
      );

      final quality = _assessQuality(width, height, aspectRatio);
      final recommendations = _generateRecommendations(
        width,
        height,
        aspectRatio,
        bytes.length,
      );

      final result = ImageAnalysisResult(
        widthPx: width,
        heightPx: height,
        widthMm: widthMm,
        heightMm: heightMm,
        aspectRatio: aspectRatio,
        fileSizeKb: bytes.length ~/ 1024,
        quality: quality,
        recommendations: recommendations,
      );

      PerformanceLogger.endTiming('ImageHeader.analyze', context: 'success');

      ErrorHandlingService.logUserAction(
        'Image header analyzed',
        context: 'ImageHeaderAnalyzer',
        metadata: {'width': width, 'height': height, 'quality': quality.name},
      );

      return result;
    } catch (e, stackTrace) {
      print('[ImageAnalyzer] Analysis failed: $e');

      PerformanceLogger.endTiming('ImageHeader.analyze', context: 'error');

      ErrorHandlingService.handleError(
        'Image analysis failed: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'ImageHeaderAnalyzer.analyzeImage',
      );

      return null;
    }
  }

  static ImageQuality _assessQuality(
    int width,
    int height,
    double aspectRatio,
  ) {
    final widthDiff = (width - recommendedWidthPx).abs();
    final heightDiff = (height - recommendedHeightPx).abs();
    final aspectDiff = (aspectRatio - optimalAspectRatio).abs();

    if (widthDiff < 200 && heightDiff < 50 && aspectDiff < 0.5) {
      return ImageQuality.excellent;
    } else if (widthDiff < 400 && heightDiff < 100 && aspectDiff < 1.0) {
      return ImageQuality.good;
    } else if (width >= 1000 &&
        height >= 200 &&
        aspectRatio > 2.0 &&
        aspectRatio < 8.0) {
      return ImageQuality.acceptable;
    } else {
      return ImageQuality.poor;
    }
  }

  static List<String> _generateRecommendations(
    int width,
    int height,
    double aspectRatio,
    int fileSizeKb,
  ) {
    final recommendations = <String>[];

    if (width < 1000) {
      recommendations.add(
        '❌ Width too small (${width}px). Minimum 1000px recommended.',
      );
    } else if (width < recommendedWidthPx - 200) {
      recommendations.add(
        '⚠️ Width below optimal (${width}px). Recommended: ${recommendedWidthPx}px for best quality.',
      );
    } else if (width > recommendedWidthPx + 200) {
      recommendations.add(
        '✓ Width: ${width}px (good quality, will be scaled down)',
      );
    } else {
      recommendations.add('✅ Width: ${width}px (excellent)');
    }

    if (height < 150) {
      recommendations.add(
        '❌ Height too small (${height}px). Minimum 150px recommended.',
      );
    } else if (height < recommendedHeightPx - 50) {
      recommendations.add(
        '⚠️ Height below optimal (${height}px). Recommended: ${recommendedHeightPx}px.',
      );
    } else if (height > recommendedHeightPx + 100) {
      recommendations.add(
        '⚠️ Height (${height}px) may be too tall. Recommended: ${recommendedHeightPx}px.',
      );
    } else {
      recommendations.add('✅ Height: ${height}px (excellent)');
    }

    if (aspectRatio < 2.0) {
      recommendations.add(
        '❌ Image too square. Headers should be wide (aspect ratio 3:1 to 6:1).',
      );
    } else if (aspectRatio < 3.5) {
      recommendations.add(
        '⚠️ Consider a wider aspect ratio for better header appearance.',
      );
    } else if (aspectRatio > 8.0) {
      recommendations.add('⚠️ Image very wide, may appear stretched.');
    } else {
      recommendations.add(
        '✅ Aspect ratio: ${aspectRatio.toStringAsFixed(2)} (good)',
      );
    }

    if (fileSizeKb > 2048) {
      recommendations.add(
        '⚠️ File size (${fileSizeKb}KB) is large. Consider compressing.',
      );
    } else if (fileSizeKb < 50) {
      recommendations.add(
        '⚠️ File size very small (${fileSizeKb}KB), may indicate low quality.',
      );
    } else {
      recommendations.add('✅ File size: ${fileSizeKb}KB (optimal)');
    }

    if (recommendations.isEmpty) {
      recommendations.add('✅ Image meets all quality standards!');
    }

    recommendations.add('');
    recommendations.add(
      '📐 Optimal dimensions: ${recommendedWidthPx}x${recommendedHeightPx}px (${recommendedWidthMm.toStringAsFixed(0)}x${recommendedHeightMm.toStringAsFixed(0)}mm @ 300 DPI)',
    );
    recommendations.add(
      '📐 Acceptable range: 1000-2000px wide, 150-500px tall',
    );
    recommendations.add('📐 Aspect ratio: 3:1 to 6:1 (width:height)');

    return recommendations;
  }

  static double calculateOptimalHeightForWidth(
    int imageWidth,
    int imageHeight,
    double pageWidthPt,
  ) {
    final aspectRatio = imageWidth / imageHeight;
    return pageWidthPt / aspectRatio;
  }
}

enum ImageQuality { excellent, good, acceptable, poor }

class ImageAnalysisResult {
  final int widthPx;
  final int heightPx;
  final double widthMm;
  final double heightMm;
  final double aspectRatio;
  final int fileSizeKb;
  final ImageQuality quality;
  final List<String> recommendations;

  ImageAnalysisResult({
    required this.widthPx,
    required this.heightPx,
    required this.widthMm,
    required this.heightMm,
    required this.aspectRatio,
    required this.fileSizeKb,
    required this.quality,
    required this.recommendations,
  });

  String get qualityDescription {
    switch (quality) {
      case ImageQuality.excellent:
        return 'Excellent - Perfect for printing';
      case ImageQuality.good:
        return 'Good - Will print well';
      case ImageQuality.acceptable:
        return 'Acceptable - Usable but not optimal';
      case ImageQuality.poor:
        return 'Poor - May not print well';
    }
  }

  String get summaryText {
    return '${widthPx}x${heightPx}px (${widthMm.toStringAsFixed(1)}x${heightMm.toStringAsFixed(1)}mm) • ${fileSizeKb}KB • ${qualityDescription}';
  }
}
