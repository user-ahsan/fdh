import 'dart:async';
import 'dart:io';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../network/network_operation_queue_service.dart';
import '../network/bandwidth_estimator.dart';
import '../core/error_handling_service.dart';

class ResumableUploadService {
  final NetworkOperationQueueService _queueService;
  final SupabaseClient _supabase = Supabase.instance.client;

  static const int _minFileSizeForChunking = 1024 * 1024;

  final StreamController<UploadProgress> _progressController =
      StreamController<UploadProgress>.broadcast();

  Stream<UploadProgress> get progressStream => _progressController.stream;

  ResumableUploadService(this._queueService);

  Future<String> uploadFile({
    required String filePath,
    required String remotePath,
    required String bucket,
    required String operationId,
    String? mimeType,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      throw Exception('File not found: $filePath');
    }

    final fileSize = await file.length();

    if (fileSize < _minFileSizeForChunking) {
      return await _uploadDirect(
        file: file,
        remotePath: remotePath,
        bucket: bucket,
        operationId: operationId,
        mimeType: mimeType,
      );
    }

    return await _uploadChunked(
      file: file,
      remotePath: remotePath,
      bucket: bucket,
      operationId: operationId,
      fileSize: fileSize,
      mimeType: mimeType,
    );
  }

  Future<String> _uploadDirect({
    required File file,
    required String remotePath,
    required String bucket,
    required String operationId,
    String? mimeType,
  }) async {
    try {
      final bytes = await file.readAsBytes();
      final fileSize = bytes.length;

      await _queueService.updateProgress(
        operationId: operationId,
        progressBytes: 0,
        totalBytes: fileSize,
      );

      await _supabase.storage
          .from(bucket)
          .uploadBinary(
            remotePath,
            bytes,
            fileOptions: FileOptions(
              upsert: true,
              cacheControl: '3600',
              contentType: mimeType ?? 'application/octet-stream',
            ),
          );

      await _queueService.updateProgress(
        operationId: operationId,
        progressBytes: fileSize,
        totalBytes: fileSize,
      );

      _emitProgress(
        UploadProgress(
          operationId: operationId,
          bytesUploaded: fileSize,
          totalBytes: fileSize,
          percentage: 100,
          isComplete: true,
        ),
      );

      final publicUrl = _supabase.storage.from(bucket).getPublicUrl(remotePath);
      return publicUrl;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Direct upload failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ResumableUploadService._uploadDirect',
      );
      rethrow;
    }
  }

  Future<String> _uploadChunked({
    required File file,
    required String remotePath,
    required String bucket,
    required String operationId,
    required int fileSize,
    String? mimeType,
  }) async {
    try {
      final chunkSize = await BandwidthEstimator.recommendChunkSize(
        fileSizeBytes: fileSize,
      );

      final totalChunks = (fileSize / chunkSize).ceil();
      int uploadedBytes = 0;

      final fileBytes = await file.readAsBytes();

      await _queueService.updateProgress(
        operationId: operationId,
        progressBytes: 0,
        totalBytes: fileSize,
      );

      for (int i = 0; i < totalChunks; i++) {
        final start = i * chunkSize;
        final end = (start + chunkSize > fileSize)
            ? fileSize
            : start + chunkSize;
        final chunk = fileBytes.sublist(start, end);

        if (i == 0) {
          await _supabase.storage
              .from(bucket)
              .uploadBinary(
                remotePath,
                chunk,
                fileOptions: FileOptions(
                  upsert: true,
                  cacheControl: '3600',
                  contentType: mimeType ?? 'application/octet-stream',
                ),
              );
        } else {
          await _supabase.storage
              .from(bucket)
              .uploadBinary(
                remotePath,
                fileBytes.sublist(0, end),
                fileOptions: FileOptions(
                  upsert: true,
                  cacheControl: '3600',
                  contentType: mimeType ?? 'application/octet-stream',
                ),
              );
        }

        uploadedBytes = end;

        await _queueService.updateProgress(
          operationId: operationId,
          progressBytes: uploadedBytes,
          totalBytes: fileSize,
        );

        _emitProgress(
          UploadProgress(
            operationId: operationId,
            bytesUploaded: uploadedBytes,
            totalBytes: fileSize,
            percentage: (uploadedBytes / fileSize * 100).toInt(),
            isComplete: uploadedBytes >= fileSize,
          ),
        );

        if (i < totalChunks - 1) {
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }

      final publicUrl = _supabase.storage.from(bucket).getPublicUrl(remotePath);
      return publicUrl;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Chunked upload failed: $e',
        exception: e,
        type: ErrorType.network,
        context: 'ResumableUploadService._uploadChunked',
      );
      rethrow;
    }
  }

  void _emitProgress(UploadProgress progress) {
    if (!_progressController.isClosed) {
      _progressController.add(progress);
    }
  }

  void dispose() {
    _progressController.close();
  }
}

class UploadProgress {
  final String operationId;
  final int bytesUploaded;
  final int totalBytes;
  final int percentage;
  final bool isComplete;

  const UploadProgress({
    required this.operationId,
    required this.bytesUploaded,
    required this.totalBytes,
    required this.percentage,
    required this.isComplete,
  });
}
