import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:crypto/crypto.dart';
import 'dart:convert';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:pdf_render/pdf_render.dart';
import '../core/error_handling_service.dart';
import '../core/performance_logger.dart';

class PdfHeaderConverter {
  static const int _targetDpi = 300;
  static const String _cacheSubdir = 'pdf_header_cache';
  static const String _metadataSuffix = '.metadata.json';

  static Future<String?> convertPdfToImage(String pdfPath) async {
    final startTime = DateTime.now();
    PerformanceLogger.startTiming('PdfHeader.convert');

    try {
      print('[PdfHeader] Step 1/6: Starting PDF-to-image conversion');
      print('[PdfHeader] Source: $pdfPath');

      if (!await validatePdfFile(pdfPath)) {
        print('[PdfHeader] ERROR: PDF validation failed');
        ErrorHandlingService.handleError(
          'PDF validation failed',
          type: ErrorType.validation,
          context: 'PdfHeaderConverter.convertPdfToImage',
        );
        return null;
      }

      print('[PdfHeader] Step 2/6: Checking for cached conversion');
      final cachedImage = await getCachedImageForPdf(pdfPath);
      if (cachedImage != null) {
        print(
          '[PdfHeader] Cache HIT: Using existing conversion at $cachedImage',
        );
        PerformanceLogger.endTiming('PdfHeader.convert', context: 'cache_hit');
        return cachedImage;
      }
      print('[PdfHeader] Cache MISS: Proceeding with fresh conversion');

      print('[PdfHeader] Step 3/6: Opening PDF document');
      final pdfFile = File(pdfPath);
      final pdfBytes = await pdfFile.readAsBytes();
      print(
        '[PdfHeader] PDF file size: ${(pdfBytes.length / 1024).toStringAsFixed(2)} KB',
      );

      final document = await PdfDocument.openData(pdfBytes);
      print(
        '[PdfHeader] PDF opened successfully. Pages: ${document.pageCount}',
      );

      if (document.pageCount == 0) {
        print('[PdfHeader] ERROR: PDF has no pages');
        await document.dispose();
        ErrorHandlingService.handleError(
          'PDF has no pages',
          type: ErrorType.validation,
          context: 'PdfHeaderConverter.convertPdfToImage',
        );
        return null;
      }

      print('[PdfHeader] Step 4/6: Rendering first page at ${_targetDpi} DPI');
      final page = await document.getPage(1);
      print('[PdfHeader] Page dimensions: ${page.width}x${page.height} points');

      final pageImage = await page.render(
        width: (page.width * _targetDpi / 72).toInt(),
        height: (page.height * _targetDpi / 72).toInt(),
      );
      print(
        '[PdfHeader] Page rendered: ${pageImage.width}x${pageImage.height} pixels',
      );

      await document.dispose();

      print('[PdfHeader] Step 5/6: Encoding image as PNG');
      final image = await pageImage.createImageIfNotAvailable();
      final pngBytes = await image.toByteData(format: ui.ImageByteFormat.png);

      if (pngBytes == null) {
        print('[PdfHeader] ERROR: Failed to encode image as PNG');
        await document.dispose();
        ErrorHandlingService.handleError(
          'Failed to encode rendered page as PNG',
          type: ErrorType.file,
          context: 'PdfHeaderConverter.convertPdfToImage',
        );
        return null;
      }

      final bytes = pngBytes.buffer.asUint8List();
      print(
        '[PdfHeader] PNG encoded: ${(bytes.length / 1024).toStringAsFixed(2)} KB',
      );

      print('[PdfHeader] Step 6/6: Saving to cache');
      final outputPath = await _saveToCacheWithMetadata(pdfPath, bytes);

      if (outputPath == null) {
        print('[PdfHeader] ERROR: Failed to save to cache');
        return null;
      }

      final duration = DateTime.now().difference(startTime);
      print(
        '[PdfHeader] SUCCESS: Conversion completed in ${duration.inMilliseconds}ms',
      );
      print('[PdfHeader] Output: $outputPath');

      PerformanceLogger.endTiming('PdfHeader.convert', context: 'success');
      ErrorHandlingService.logUserAction(
        'PDF header converted',
        context: 'PdfHeaderConverter',
        metadata: {
          'duration_ms': duration.inMilliseconds,
          'input_size_kb': pdfBytes.length ~/ 1024,
          'output_size_kb': bytes.length ~/ 1024,
          'dpi': _targetDpi,
        },
      );

      return outputPath;
    } catch (e, stackTrace) {
      final duration = DateTime.now().difference(startTime);
      print(
        '[PdfHeader] ERROR: Conversion failed after ${duration.inMilliseconds}ms',
      );
      print('[PdfHeader] Error: $e');

      PerformanceLogger.endTiming('PdfHeader.convert', context: 'error');
      ErrorHandlingService.handleError(
        'PDF to image conversion failed: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.file,
        context: 'PdfHeaderConverter.convertPdfToImage',
      );
      return null;
    }
  }

  static Future<bool> validatePdfFile(String pdfPath) async {
    print('[PdfHeader] Validating PDF file: $pdfPath');

    try {
      final file = File(pdfPath);

      if (!await file.exists()) {
        print('[PdfHeader] Validation FAILED: File does not exist');
        return false;
      }

      final stat = await file.stat();
      print(
        '[PdfHeader] File size: ${(stat.size / 1024).toStringAsFixed(2)} KB',
      );

      if (stat.size == 0) {
        print('[PdfHeader] Validation FAILED: File is empty');
        return false;
      }

      if (stat.size > 50 * 1024 * 1024) {
        print('[PdfHeader] Validation FAILED: File too large (>50MB)');
        return false;
      }

      final bytes = await file.readAsBytes();
      if (bytes.length < 4 ||
          bytes[0] != 0x25 ||
          bytes[1] != 0x50 ||
          bytes[2] != 0x44 ||
          bytes[3] != 0x46) {
        print(
          '[PdfHeader] Validation FAILED: Not a valid PDF (missing PDF header)',
        );
        return false;
      }

      print('[PdfHeader] Validation PASSED');
      return true;
    } catch (e) {
      print('[PdfHeader] Validation ERROR: $e');
      return false;
    }
  }

  static Future<String?> getCachedImageForPdf(String pdfPath) async {
    try {
      final file = File(pdfPath);
      if (!await file.exists()) return null;

      final hash = await _calculateFileHash(pdfPath);
      final cacheDir = await _getCacheDirectory();
      final cachedImagePath = path.join(cacheDir.path, '$hash.png');
      final metadataPath = path.join(cacheDir.path, '$hash$_metadataSuffix');

      final cachedFile = File(cachedImagePath);
      final metadataFile = File(metadataPath);

      if (!await cachedFile.exists() || !await metadataFile.exists()) {
        return null;
      }

      final metadata = jsonDecode(await metadataFile.readAsString());
      final cachedHash = metadata['source_hash'] as String?;

      if (cachedHash != hash) {
        print('[PdfHeader] Cache invalidated: hash mismatch');
        await cachedFile.delete();
        await metadataFile.delete();
        return null;
      }

      final cachedStat = await cachedFile.stat();
      if (cachedStat.size == 0) {
        print('[PdfHeader] Cache corrupted: empty file');
        await cachedFile.delete();
        await metadataFile.delete();
        return null;
      }

      return cachedImagePath;
    } catch (e) {
      print('[PdfHeader] Cache lookup error: $e');
      return null;
    }
  }

  static Future<void> clearCorruptedCache() async {
    print('[PdfHeader] Starting cache cleanup');

    try {
      final cacheDir = await _getCacheDirectory();

      if (!await cacheDir.exists()) {
        print('[PdfHeader] Cache directory does not exist, nothing to clear');
        return;
      }

      final files = await cacheDir.list().toList();
      int removedCount = 0;

      for (final file in files) {
        if (file is File) {
          try {
            final stat = await file.stat();

            if (stat.size == 0) {
              print(
                '[PdfHeader] Removing corrupted file: ${path.basename(file.path)}',
              );
              await file.delete();
              removedCount++;
            }

            if (file.path.endsWith('.png')) {
              final metadataPath =
                  '${file.path.substring(0, file.path.length - 4)}$_metadataSuffix';
              if (!await File(metadataPath).exists()) {
                print(
                  '[PdfHeader] Removing orphaned image: ${path.basename(file.path)}',
                );
                await file.delete();
                removedCount++;
              }
            }
          } catch (e) {
            print(
              '[PdfHeader] Error checking file ${path.basename(file.path)}: $e',
            );
          }
        }
      }

      print('[PdfHeader] Cache cleanup completed: $removedCount files removed');
      ErrorHandlingService.logUserAction(
        'PDF header cache cleaned',
        context: 'PdfHeaderConverter',
        metadata: {'removed_files': removedCount},
      );
    } catch (e) {
      print('[PdfHeader] Cache cleanup error: $e');
      ErrorHandlingService.handleError(
        'Failed to clear corrupted cache: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        type: ErrorType.file,
        context: 'PdfHeaderConverter.clearCorruptedCache',
      );
    }
  }

  static Future<String?> _saveToCacheWithMetadata(
    String sourcePdfPath,
    Uint8List imageBytes,
  ) async {
    try {
      final hash = await _calculateFileHash(sourcePdfPath);
      final cacheDir = await _getCacheDirectory();

      if (!await cacheDir.exists()) {
        await cacheDir.create(recursive: true);
        print('[PdfHeader] Created cache directory: ${cacheDir.path}');
      }

      final outputPath = path.join(cacheDir.path, '$hash.png');
      final metadataPath = path.join(cacheDir.path, '$hash$_metadataSuffix');

      final metadata = {
        'source_hash': hash,
        'source_path': sourcePdfPath,
        'converted_at': DateTime.now().toIso8601String(),
        'dpi': _targetDpi,
        'image_size_bytes': imageBytes.length,
      };

      await File(outputPath).writeAsBytes(imageBytes);
      await File(metadataPath).writeAsString(jsonEncode(metadata));

      print('[PdfHeader] Saved to cache: $outputPath');
      print('[PdfHeader] Metadata saved: $metadataPath');

      return outputPath;
    } catch (e) {
      print('[PdfHeader] Failed to save to cache: $e');
      ErrorHandlingService.handleError(
        'Failed to save converted image to cache: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        type: ErrorType.file,
        context: 'PdfHeaderConverter._saveToCacheWithMetadata',
      );
      return null;
    }
  }

  static Future<String> _calculateFileHash(String filePath) async {
    final bytes = await File(filePath).readAsBytes();
    final digest = sha256.convert(bytes);
    return digest.toString();
  }

  static Future<Directory> _getCacheDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    return Directory(path.join(appDir.path, _cacheSubdir));
  }
}
