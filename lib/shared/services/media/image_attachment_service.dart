import 'dart:io';
import 'dart:developer' as developer;
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'package:drift/drift.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as path;
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../core/error_handling_service.dart';

class ImageAttachmentService {
  final OrdersDao _ordersDao;
  final ImagePicker _imagePicker = ImagePicker();
  final SupabaseClient _supabase = Supabase.instance.client;
  static final Map<String, List<Attachment>> _temporaryStore = {};
  static final Set<String> _uploadingAttachmentIds = <String>{};

  // Storage bucket name for attachments (use existing Supabase bucket)
  static const String _storageBucketName = 'attachments';

  // Maximum file size (10MB)
  static const int _maxFileSize = 10 * 1024 * 1024;

  // Thumbnail dimensions
  static const int _thumbnailWidth = 300;
  static const int _thumbnailHeight = 300;

  ImageAttachmentService(this._ordersDao);

  // Pick image from camera
  Future<File?> pickImageFromCamera() async {
    try {
      developer.log('Opening camera to capture image', name: 'ImageAttach');
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
        preferredCameraDevice: CameraDevice.rear,
      );

      if (image != null) {
        final file = File(image.path);
        await _validateImageFile(file);
        developer.log(
          'Camera image captured: ${file.path}',
          name: 'ImageAttach',
        );
        return file;
      }
      return null;
    } catch (e) {
      throw ImageAttachmentException('Failed to capture image: $e');
    }
  }

  // Pick image from gallery
  Future<File?> pickImageFromGallery() async {
    try {
      developer.log('Opening gallery to pick image', name: 'ImageAttach');
      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      if (image != null) {
        final file = File(image.path);
        await _validateImageFile(file);
        developer.log(
          'Gallery image selected: ${file.path}',
          name: 'ImageAttach',
        );
        return file;
      }
      return null;
    } catch (e) {
      throw ImageAttachmentException('Failed to pick image from gallery: $e');
    }
  }

  // Pick multiple images
  Future<List<File>> pickMultipleImages() async {
    try {
      developer.log(
        'Opening gallery to pick multiple images',
        name: 'ImageAttach',
      );
      final List<XFile> images = await _imagePicker.pickMultiImage(
        imageQuality: 85,
        maxWidth: 1920,
        maxHeight: 1080,
      );

      final List<File> validatedFiles = [];
      for (final image in images) {
        final file = File(image.path);
        await _validateImageFile(file);
        validatedFiles.add(file);
      }
      developer.log(
        'Picked ${validatedFiles.length} images',
        name: 'ImageAttach',
      );

      return validatedFiles;
    } catch (e) {
      throw ImageAttachmentException('Failed to pick multiple images: $e');
    }
  }

  // Save image to local storage and create attachment record
  Future<Attachment> saveImageAttachment({
    required String orderId,
    required File imageFile,
    String? description,
    bool isTemporary = false,
  }) async {
    try {
      // Validate the image file
      await _validateImageFile(imageFile);
      developer.log(
        'Saving image for order $orderId (temporary=$isTemporary)',
        name: 'ImageAttach',
      );

      // Generate unique filename (store as JPEG to match compression)
      final attachmentId = const Uuid().v4();
      const outputExtension = 'jpg';
      final fileName = '$attachmentId.$outputExtension';

      // Get app documents directory
      final appDir = await getApplicationDocumentsDirectory();
      final attachmentsDir = Directory(path.join(appDir.path, 'attachments'));

      // Create attachments directory if it doesn't exist
      if (!await attachmentsDir.exists()) {
        await attachmentsDir.create(recursive: true);
      }

      // Compress and save image
      final compressedFile = await _compressImage(
        imageFile,
        attachmentsDir.path,
        fileName,
      );
      developer.log(
        'Compressed image saved: ${compressedFile.path}',
        name: 'ImageAttach',
      );

      // Generate thumbnail
      final thumbnailFile = await _generateThumbnail(
        compressedFile,
        attachmentsDir.path,
        attachmentId,
      );
      developer.log(
        'Thumbnail generated: ${thumbnailFile.path}',
        name: 'ImageAttach',
      );

      // Create attachment record
      final attachment = Attachment(
        id: attachmentId,
        orderId: orderId,
        fileName: fileName,
        filePath: compressedFile.path,
        thumbnailPath: thumbnailFile.path,
        fileSize: await compressedFile.length(),
        thumbnailSize: await thumbnailFile.length(),
        mimeType: _getMimeType(outputExtension),
        createdAt: DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
        uploaded: false,
        thumbnailUploaded: false,
        remoteUrl: null,
        thumbnailRemoteUrl: null,
        syncStatus: isTemporary ? 'local' : 'pending',
        retryCount: 0,
      );

      // Save to database only if not temporary; otherwise buffer in temp store
      if (!isTemporary) {
        await _ordersDao.insertAttachment(
          AttachmentsCompanion(
            id: Value(attachment.id),
            orderId: Value(attachment.orderId),
            fileName: Value(attachment.fileName),
            filePath: Value(attachment.filePath),
            thumbnailPath: Value(attachment.thumbnailPath),
            fileSize: Value(attachment.fileSize),
            thumbnailSize: Value(attachment.thumbnailSize),
            mimeType: Value(attachment.mimeType),
            createdAt: Value(attachment.createdAt),
            updatedAt: Value(attachment.updatedAt),
            uploaded: Value(attachment.uploaded),
            thumbnailUploaded: Value(attachment.thumbnailUploaded),
            remoteUrl: Value(attachment.remoteUrl),
            thumbnailRemoteUrl: Value(attachment.thumbnailRemoteUrl),
            syncStatus: Value(attachment.syncStatus),
            retryCount: Value(attachment.retryCount),
          ),
        );
        developer.log(
          'Attachment inserted into DB: ${attachment.id}',
          name: 'ImageAttach',
        );
        // Auto-upload immediately for non-temporary attachments
        Future.microtask(() async {
          try {
            await uploadAttachmentToSupabase(attachment);
            await _pushUpdatedAttachmentsJson(attachment.orderId);
          } catch (e) {
            developer.log(
              'Auto-upload (non-temporary) failed: $e',
              name: 'ImageAttach',
              level: 900,
            );
          }
        });
      } else {
        final list = _temporaryStore.putIfAbsent(orderId, () => <Attachment>[]);
        list.add(attachment);
        developer.log(
          'Attachment added to temporary buffer: ${attachment.id}',
          name: 'ImageAttach',
        );
      }

      return attachment;
    } catch (e) {
      throw ImageAttachmentException('Failed to save image attachment: $e');
    }
  }

  // Upload attachment to Supabase storage
  Future<String> uploadAttachmentToSupabase(Attachment attachment) async {
    try {
      // Short-circuit if already uploaded
      if (attachment.uploaded && attachment.remoteUrl != null) {
        return attachment.remoteUrl!;
      }

      // Prevent duplicate concurrent uploads of the same attachment
      if (_uploadingAttachmentIds.contains(attachment.id)) {
        // Return existing URL if set, or throw to skip duplicate
        if (attachment.remoteUrl != null) return attachment.remoteUrl!;
        throw ImageAttachmentException('Upload already in progress');
      }
      _uploadingAttachmentIds.add(attachment.id);

      // Validate user session and ownership
      final session = _supabase.auth.currentSession;
      if (session == null) {
        throw ImageAttachmentException('User not authenticated');
      }

      final order = await _ordersDao.getOrderById(attachment.orderId);
      if (order == null) {
        throw ImageAttachmentException('Order not found');
      }

      developer.log(
        'Uploading attachment ${attachment.id} to Supabase',
        name: 'ImageAttach',
      );
      final file = File(attachment.filePath);
      if (!await file.exists()) {
        throw ImageAttachmentException('Attachment file not found');
      }

      final fileBytes = await file.readAsBytes();
      final userId = session.user.id;
      final fileName = '$userId/${attachment.orderId}/${attachment.fileName}';

      // Upload main image to Supabase storage
      await _supabase.storage
          .from(_storageBucketName)
          .uploadBinary(
            fileName,
            fileBytes,
            fileOptions: const FileOptions(
              upsert: true,
              cacheControl: '3600',
              contentType: 'image/jpeg',
            ),
          );
      developer.log('Main image uploaded: $fileName', name: 'ImageAttach');

      // Use signed URL instead of public URL for security
      final signedUrl = await _supabase.storage
          .from(_storageBucketName)
          .createSignedUrl(fileName, 31536000);
      final publicUrl = signedUrl;

      String? thumbnailPublicUrl;

      // Upload thumbnail if it exists
      if (attachment.thumbnailPath != null) {
        final thumbnailFile = File(attachment.thumbnailPath!);
        if (await thumbnailFile.exists()) {
          final thumbnailBytes = await thumbnailFile.readAsBytes();
          final session = _supabase.auth.currentSession;
          final userId = session!.user.id;
          final thumbnailFileName =
              '$userId/${attachment.orderId}/${attachment.id}_thumb.jpg';

          await _supabase.storage
              .from(_storageBucketName)
              .uploadBinary(
                thumbnailFileName,
                thumbnailBytes,
                fileOptions: const FileOptions(
                  upsert: true,
                  cacheControl: '3600',
                  contentType: 'image/jpeg',
                ),
              );
          developer.log(
            'Thumbnail uploaded: $thumbnailFileName',
            name: 'ImageAttach',
          );

          final thumbnailSignedUrl = await _supabase.storage
              .from(_storageBucketName)
              .createSignedUrl(thumbnailFileName, 31536000);
          thumbnailPublicUrl = thumbnailSignedUrl;
        }
      }

      // Update attachment with remote URLs
      await _ordersDao.updateAttachment(
        AttachmentsCompanion(
          id: Value(attachment.id),
          uploaded: const Value(true),
          thumbnailUploaded: Value(thumbnailPublicUrl != null),
          remoteUrl: Value(publicUrl),
          thumbnailRemoteUrl: Value(thumbnailPublicUrl),
          syncStatus: const Value('synced'),
        ),
      );
      developer.log(
        'Attachment updated as synced: ${attachment.id}',
        name: 'ImageAttach',
      );
      ErrorHandlingService.logUserAction(
        'AttachmentUploaded',
        context: 'ImageAttach',
        metadata: {
          'attachmentId': attachment.id,
          'orderId': attachment.orderId,
          'fileName': attachment.fileName,
        },
      );

      return publicUrl;
    } catch (e) {
      developer.log(
        'Upload failed for ${attachment.id}: $e',
        name: 'ImageAttach',
        level: 1000,
      );
      ErrorHandlingService.handleError(
        'Attachment upload failed: $e',
        type: ErrorType.network,
        context: 'ImageAttach.uploadAttachmentToSupabase',
        metadata: {
          'attachmentId': attachment.id,
          'orderId': attachment.orderId,
        },
      );
      // Update sync status to failed
      await _ordersDao.updateAttachment(
        AttachmentsCompanion(
          id: Value(attachment.id),
          syncStatus: const Value('failed'),
          errorMessage: Value(e.toString()),
          retryCount: Value(attachment.retryCount + 1),
        ),
      );

      throw ImageAttachmentException(
        'Failed to upload attachment to Supabase: $e',
      );
    } finally {
      _uploadingAttachmentIds.remove(attachment.id);
    }
  }

  // Download attachment from Supabase storage
  Future<Uint8List> downloadAttachmentFromSupabase(String remoteUrl) async {
    try {
      final response = await _supabase.storage
          .from(_storageBucketName)
          .download(remoteUrl);

      return response;
    } catch (e) {
      throw ImageAttachmentException(
        'Failed to download attachment from Supabase: $e',
      );
    }
  }

  // Get attachment file
  Future<File?> getAttachmentFile(Attachment attachment) async {
    try {
      final file = File(attachment.filePath);
      if (await file.exists()) {
        return file;
      }

      // Fallback: try downloading from remote URL if available
      if (attachment.remoteUrl != null) {
        try {
          final appDir = await getApplicationDocumentsDirectory();
          final attachmentsDir = Directory('${appDir.path}/attachments');
          if (!await attachmentsDir.exists()) {
            await attachmentsDir.create(recursive: true);
          }
          final destPath = path.join(attachmentsDir.path, attachment.fileName);
          final bytes = await _downloadBytes(attachment.remoteUrl!);
          final out = File(destPath);
          await out.writeAsBytes(bytes);
          try {
            await _ordersDao.updateAttachment(
              AttachmentsCompanion(
                id: Value(attachment.id),
                filePath: Value(out.path),
                fileSize: Value(bytes.length),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          } catch (_) {}
          return out;
        } catch (_) {}
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // Delete attachment
  Future<void> deleteAttachment(Attachment attachment) async {
    try {
      // Delete local file
      final file = File(attachment.filePath);
      if (await file.exists()) {
        await file.delete();
      }

      // Delete thumbnail if exists
      final String thumbPath =
          attachment.thumbnailPath ?? _getThumbnailPath(attachment.filePath);
      final thumbnailFile = File(path.normalize(thumbPath));
      if (await thumbnailFile.exists()) {
        await thumbnailFile.delete();
      }

      // Delete from Supabase storage if uploaded
      if (attachment.uploaded && attachment.remoteUrl != null) {
        try {
          final session = _supabase.auth.currentSession;
          if (session != null) {
            final userId = session.user.id;
            await _supabase.storage.from(_storageBucketName).remove([
              '$userId/${attachment.orderId}/${attachment.fileName}',
            ]);
          }
        } catch (e) {
          // Log error but don't fail the operation
          developer.log(
            'Failed to delete from Supabase storage: $e',
            name: 'ImageAttach',
            level: 1000,
          );
        }
      }

      // Delete from database
      await _ordersDao.deleteAttachment(attachment.id);
    } catch (e) {
      throw ImageAttachmentException('Failed to delete attachment: $e');
    }
  }

  // Compress image
  Future<File> compressImage(File imageFile) async {
    try {
      final bytes = await imageFile.readAsBytes();
      final image = img.decodeImage(bytes);

      if (image == null) {
        throw ImageAttachmentException('Failed to decode image');
      }

      // Resize if too large
      img.Image resizedImage = image;
      if (image.width > 1920 || image.height > 1080) {
        resizedImage = img.copyResize(
          image,
          width: image.width > image.height ? 1920 : null,
          height: image.height > image.width ? 1080 : null,
          maintainAspect: true,
        );
      }

      // Compress with quality
      final compressedBytes = img.encodeJpg(resizedImage, quality: 85);

      final compressedFile = File(imageFile.path);
      await compressedFile.writeAsBytes(compressedBytes);

      return compressedFile;
    } catch (e) {
      throw ImageAttachmentException('Failed to compress image: $e');
    }
  }

  // Get image thumbnail
  Future<File?> getImageThumbnail(File imageFile) async {
    try {
      final thumbnailPath = _getThumbnailPath(imageFile.path);
      final thumbnailFile = File(thumbnailPath);

      if (await thumbnailFile.exists()) {
        return thumbnailFile;
      }

      return await _generateThumbnail(
        imageFile,
        path.dirname(thumbnailPath),
        path.basenameWithoutExtension(thumbnailPath),
      );
    } catch (e) {
      return null;
    }
  }

  // Save temporary attachments to database when order is created
  Future<void> saveTemporaryAttachments(
    String tempOrderId,
    String realOrderId,
  ) async {
    try {
      // Get all temporary attachments for this order
      final tempAttachments = await _getTemporaryAttachments(tempOrderId);

      developer.log(
        'Saving ${tempAttachments.length} temporary attachments for order $realOrderId',
        name: 'ImageAttach',
      );

      if (tempAttachments.isEmpty) {
        developer.log(
          'No temporary attachments found for tempOrderId: $tempOrderId',
          name: 'ImageAttach',
        );
        return;
      }

      for (final attachment in tempAttachments) {
        developer.log(
          'Persisting attachment: ${attachment.fileName} (${attachment.id})',
          name: 'ImageAttach',
        );

        // Update the order ID and save to database with pending status
        try {
          await _ordersDao.insertAttachment(
            AttachmentsCompanion(
              id: Value(attachment.id),
              orderId: Value(realOrderId),
              fileName: Value(attachment.fileName),
              filePath: Value(attachment.filePath),
              thumbnailPath: Value(attachment.thumbnailPath),
              fileSize: Value(attachment.fileSize),
              thumbnailSize: Value(attachment.thumbnailSize),
              mimeType: Value(attachment.mimeType),
              createdAt: Value(attachment.createdAt),
              updatedAt: Value(DateTime.now().toUtc()),
              uploaded: const Value(false), // updated after successful upload
              thumbnailUploaded: const Value(false),
              remoteUrl: const Value(null),
              thumbnailRemoteUrl: const Value(null),
              syncStatus: const Value('pending'), // pending for sync
              retryCount: const Value(0),
            ),
          );
        } catch (e) {
          // Likely duplicate (same attachment id). Skip to avoid duplicates.
          developer.log(
            'Skipping duplicate temp attachment insert: ${attachment.id}',
            name: 'ImageAttach',
          );
          // Ensure existing record is linked to real order and marked pending
          try {
            await _ordersDao.updateAttachment(
              AttachmentsCompanion(
                id: Value(attachment.id),
                orderId: Value(realOrderId),
                uploaded: const Value(false),
                thumbnailUploaded: const Value(false),
                syncStatus: const Value('pending'),
                updatedAt: Value(DateTime.now().toUtc()),
              ),
            );
          } catch (_) {}
        }
        developer.log(
          'Temp attachment persisted successfully: ${attachment.id}',
          name: 'ImageAttach',
        );

        // Upload this attachment in background using the real orderId
        try {
          final effective = Attachment(
            id: attachment.id,
            orderId: realOrderId,
            fileName: attachment.fileName,
            filePath: attachment.filePath,
            thumbnailPath: attachment.thumbnailPath,
            mimeType: attachment.mimeType,
            fileSize: attachment.fileSize,
            thumbnailSize: attachment.thumbnailSize,
            uploaded: false,
            thumbnailUploaded: false,
            remoteUrl: null,
            thumbnailRemoteUrl: null,
            syncStatus: 'pending',
            errorMessage: null,
            retryCount: 0,
            createdAt: attachment.createdAt,
            updatedAt: DateTime.now().toUtc(),
          );
          Future.microtask(() async {
            try {
              await uploadAttachmentToSupabase(effective);
            } catch (e) {
              developer.log(
                'Immediate upload (temp→real) failed: $e',
                name: 'ImageAttach',
                level: 900,
              );
            }
          });
        } catch (e) {
          developer.log(
            'Immediate upload (temp→real) failed: $e',
            name: 'ImageAttach',
            level: 900,
          );
        }
      }
      _temporaryStore.remove(tempOrderId);

      developer.log(
        'All temporary attachments saved and temp store cleared',
        name: 'ImageAttach',
      );

      Future.microtask(() async {
        try {
          await _pushUpdatedAttachmentsJson(realOrderId);
        } catch (e) {
          developer.log(
            'Push attachments JSON failed: $e',
            name: 'ImageAttach',
            level: 900,
          );
        }
      });
    } catch (e) {
      developer.log(
        'Failed to save temporary attachments: $e',
        name: 'ImageAttach',
        level: 1000,
      );
      throw Exception('Failed to save temporary attachments: $e');
    }
  }

  // Get temporary attachments (stored in memory or temp storage)
  Future<List<Attachment>> _getTemporaryAttachments(String tempOrderId) async {
    return List<Attachment>.unmodifiable(
      _temporaryStore[tempOrderId] ?? const <Attachment>[],
    );
  }

  // Public method to get temporary attachments
  Future<List<Attachment>> getTemporaryAttachments(String tempOrderId) async {
    return _getTemporaryAttachments(tempOrderId);
  }

  // Push updated attachments JSON to server for an order
  Future<void> _pushUpdatedAttachmentsJson(String localOrderId) async {
    try {
      final currentAttachments = await _ordersDao.getAttachmentsForOrder(
        localOrderId,
      );

      final attachmentsJson = currentAttachments
          .map(
            (a) => {
              'file_name': a.fileName,
              'file_path': a.filePath,
              'mime_type': a.mimeType,
              'file_size': a.fileSize,
              'uploaded': a.uploaded,
              'remote_url': a.remoteUrl,
            },
          )
          .toList();

      final session = Supabase.instance.client.auth.currentSession;
      // Prefer updating by remote server id if available
      final order = await _ordersDao.getOrderById(localOrderId);
      final String? remoteId = order?.remoteId;
      final uuidRe = RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
        caseSensitive: false,
      );

      if (remoteId != null && uuidRe.hasMatch(remoteId)) {
        await _supabase
            .from('orders')
            .update({
              'attachments': attachmentsJson,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('id', remoteId)
            .maybeSingle();
      } else if (uuidRe.hasMatch(localOrderId)) {
        await _supabase
            .from('orders')
            .update({
              'attachments': attachmentsJson,
              'updated_at': DateTime.now().toUtc().toIso8601String(),
            })
            .eq('local_id', localOrderId)
            .maybeSingle();

        if (session != null) {
          await _supabase
              .from('orders')
              .update({
                'attachments': attachmentsJson,
                'updated_at': DateTime.now().toUtc().toIso8601String(),
              })
              .eq('local_id', localOrderId)
              .eq('owner', session.user.id)
              .select('id')
              .maybeSingle();
        }
      } // else: skip to avoid invalid uuid errors
    } catch (e) {
      // keep silent; attachment upload status remains local
    }
  }

  // Helper method to get MIME type
  String _getMimeType(String extension) {
    switch (extension.toLowerCase()) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'gif':
        return 'image/gif';
      case 'webp':
        return 'image/webp';
      default:
        return 'image/jpeg';
    }
  }

  // Validate image file
  Future<void> _validateImageFile(File file) async {
    if (!await file.exists()) {
      throw ImageAttachmentException('Image file does not exist');
    }

    final fileSize = await file.length();
    if (fileSize > _maxFileSize) {
      throw ImageAttachmentException(
        'Image file is too large. Maximum size is ${_maxFileSize ~/ (1024 * 1024)}MB',
      );
    }

    if (fileSize == 0) {
      throw ImageAttachmentException('Image file is empty');
    }

    // Try to decode the image to validate it's a valid image
    try {
      final bytes = await file.readAsBytes();
      final image = img.decodeImage(bytes);
      if (image == null) {
        throw ImageAttachmentException('Invalid image file');
      }
    } catch (e) {
      throw ImageAttachmentException('Invalid image file: $e');
    }
  }

  // Compress image in background isolate to avoid UI jank
  Future<File> _compressImage(
    File imageFile,
    String outputDir,
    String fileName,
  ) async {
    try {
      final outPath = await compute(_compressImageIsolate, <String, String>{
        'imagePath': imageFile.path,
        'outputDir': outputDir,
        'fileName': fileName,
      });
      return File(outPath);
    } catch (e) {
      throw ImageAttachmentException('Failed to compress image: $e');
    }
  }

  // Generate thumbnail in background isolate to avoid UI jank
  Future<File> _generateThumbnail(
    File imageFile,
    String outputDir,
    String attachmentId,
  ) async {
    try {
      final outPath = await compute(_generateThumbnailIsolate, <String, String>{
        'imagePath': imageFile.path,
        'outputDir': outputDir,
        'attachmentId': attachmentId,
      });
      return File(outPath);
    } catch (e) {
      throw ImageAttachmentException('Failed to generate thumbnail: $e');
    }
  }

  // Get thumbnail path
  String _getThumbnailPath(String imagePath) {
    final dir = path.dirname(imagePath);
    final name = path.basenameWithoutExtension(imagePath);
    return '$dir/${name}_thumb.jpg';
  }

  // Upload all pending attachments for an order
  Future<void> uploadPendingAttachments(String orderId) async {
    try {
      final attachments = await _ordersDao.getAttachmentsForOrder(orderId);
      final pendingAttachments = attachments.where((a) => !a.uploaded).toList();

      developer.log(
        'Found ${pendingAttachments.length} pending attachments for order $orderId',
        name: 'ImageAttach',
      );

      for (final attachment in pendingAttachments) {
        try {
          developer.log(
            'Uploading attachment ${attachment.fileName} (${attachment.id})',
            name: 'ImageAttach',
          );
          await uploadAttachmentToSupabase(attachment);
        } catch (e) {
          // Log error but continue with other attachments
          developer.log(
            'Failed to upload attachment ${attachment.id}: $e',
            name: 'ImageAttach',
            level: 1000,
          );
        }
      }
    } catch (e) {
      throw ImageAttachmentException(
        'Failed to upload pending attachments: $e',
      );
    }
  }

  // Get attachment thumbnail
  Future<File?> getAttachmentThumbnail(Attachment attachment) async {
    try {
      // Prefer stored thumbnailPath when available
      final String expectedThumbPath =
          attachment.thumbnailPath ?? _getThumbnailPath(attachment.filePath);
      final File thumbFile = File(path.normalize(expectedThumbPath));

      if (await thumbFile.exists()) {
        return thumbFile;
      }
      // Only generate thumbnail from local original if available
      final File imageFile = File(attachment.filePath);
      if (await imageFile.exists()) {
        final generated = await _generateThumbnail(
          imageFile,
          path.dirname(expectedThumbPath),
          attachment.id,
        );
        // Persist generated thumbnail path and size
        try {
          final size = await generated.length();
          await _ordersDao.updateAttachment(
            AttachmentsCompanion(
              id: Value(attachment.id),
              thumbnailPath: Value(generated.path),
              thumbnailSize: Value(size),
              updatedAt: Value(DateTime.now().toUtc()),
            ),
          );
        } catch (_) {}
        return generated;
      }

      return null;
    } catch (e) {
      return null;
    }
  }

  // Force-refresh attachments for an order: ensure local files and thumbnails exist.
  Future<void> refreshAttachmentsForOrder(String orderId) async {
    final attachments = await _ordersDao.getAttachmentsForOrder(orderId);
    // Process in small batches to keep UI responsive
    const int batchSize = 2;
    for (int i = 0; i < attachments.length; i += batchSize) {
      final batch = attachments.sublist(
        i,
        i + batchSize > attachments.length ? attachments.length : i + batchSize,
      );
      await Future.wait(
        batch.map((a) async {
          try {
            // Ensure original file exists locally
            File file = File(a.filePath);
            if (!await file.exists() &&
                a.remoteUrl != null &&
                a.remoteUrl!.isNotEmpty) {
              final appDir = await getApplicationDocumentsDirectory();
              final attachmentsDir = Directory(
                path.join(appDir.path, 'attachments'),
              );
              if (!await attachmentsDir.exists()) {
                await attachmentsDir.create(recursive: true);
              }
              final destPath = path.join(attachmentsDir.path, a.fileName);
              final destDir = Directory(path.dirname(destPath));
              if (!await destDir.exists()) {
                await destDir.create(recursive: true);
              }
              final bytes = await _downloadBytes(a.remoteUrl!);
              file = File(destPath);
              await file.writeAsBytes(bytes);
              await _ordersDao.updateAttachment(
                AttachmentsCompanion(
                  id: Value(a.id),
                  filePath: Value(file.path),
                  fileSize: Value(bytes.length),
                  updatedAt: Value(DateTime.now().toUtc()),
                ),
              );
            }

            // Ensure thumbnail exists locally
            final expectedThumbPath =
                a.thumbnailPath ?? _getThumbnailPath(file.path);
            final thumbFile = File(path.normalize(expectedThumbPath));
            if (!await thumbFile.exists()) {
              if (a.thumbnailRemoteUrl != null &&
                  a.thumbnailRemoteUrl!.isNotEmpty) {
                final thumbDir = Directory(path.dirname(expectedThumbPath));
                if (!await thumbDir.exists()) {
                  await thumbDir.create(recursive: true);
                }
                final bytes = await _downloadBytes(a.thumbnailRemoteUrl!);
                await thumbFile.writeAsBytes(bytes);
                await _ordersDao.updateAttachment(
                  AttachmentsCompanion(
                    id: Value(a.id),
                    thumbnailPath: Value(thumbFile.path),
                    thumbnailSize: Value(bytes.length),
                    updatedAt: Value(DateTime.now().toUtc()),
                  ),
                );
              } else if (await file.exists()) {
                final generated = await _generateThumbnail(
                  file,
                  path.dirname(expectedThumbPath),
                  a.id,
                );
                final size = await generated.length();
                await _ordersDao.updateAttachment(
                  AttachmentsCompanion(
                    id: Value(a.id),
                    thumbnailPath: Value(generated.path),
                    thumbnailSize: Value(size),
                    updatedAt: Value(DateTime.now().toUtc()),
                  ),
                );
              }
            }
          } catch (_) {}
        }),
      );
      // Yield back to event loop between batches
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  // Download helper
  Future<Uint8List> _downloadBytes(String url) async {
    final uri = Uri.parse(url);
    final client = HttpClient();
    try {
      final request = await client.getUrl(uri);
      final response = await request.close();
      if (response.statusCode != 200) {
        throw ImageAttachmentException('HTTP ${response.statusCode}');
      }
      final bytes = await consolidateHttpClientResponseBytes(response);
      return Uint8List.fromList(bytes);
    } finally {
      client.close(force: true);
    }
  }

  // Best-effort: delete all remote files for all attachments
  Future<void> deleteAllRemoteAttachments() async {
    try {
      final session = _supabase.auth.currentSession;
      if (session == null) return;

      final userId = session.user.id;
      final orders = await _ordersDao.getAllOrders();
      for (final o in orders) {
        final atts = await _ordersDao.getAttachmentsForOrder(o.id);
        for (final a in atts) {
          try {
            await _supabase.storage.from(_storageBucketName).remove([
              '$userId/${a.orderId}/${a.fileName}',
              '$userId/${a.orderId}/${a.id}_thumb.jpg',
            ]);
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}

// Custom exception class for image attachment errors
class ImageAttachmentException implements Exception {
  final String message;
  final String? code;

  const ImageAttachmentException(this.message, [this.code]);

  @override
  String toString() => 'ImageAttachmentException: $message';
}

// Isolate helpers
Future<String> _compressImageIsolate(Map<String, String> args) async {
  final imagePath = args['imagePath']!;
  final outputDir = args['outputDir']!;
  final fileName = args['fileName']!;
  final bytes = await File(imagePath).readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ImageAttachmentException('Failed to decode image');
  }
  img.Image resized = decoded;
  if (decoded.width > 1920 || decoded.height > 1080) {
    resized = img.copyResize(
      decoded,
      width: decoded.width > decoded.height ? 1920 : null,
      height: decoded.height > decoded.width ? 1080 : null,
      maintainAspect: true,
    );
  }
  final compressedBytes = img.encodeJpg(resized, quality: 85);
  final outPath = '$outputDir/$fileName';
  final outFile = File(outPath);
  await outFile.writeAsBytes(compressedBytes);
  return outPath;
}

Future<String> _generateThumbnailIsolate(Map<String, String> args) async {
  final imagePath = args['imagePath']!;
  final outputDir = args['outputDir']!;
  final attachmentId = args['attachmentId']!;
  final bytes = await File(imagePath).readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw ImageAttachmentException('Failed to decode image for thumbnail');
  }
  final thumb = img.copyResize(
    decoded,
    width: ImageAttachmentService._thumbnailWidth,
    height: ImageAttachmentService._thumbnailHeight,
    maintainAspect: true,
  );
  final thumbBytes = img.encodeJpg(thumb, quality: 80);
  final outPath = '$outputDir/${attachmentId}_thumb.jpg';
  final outFile = File(outPath);
  await outFile.writeAsBytes(thumbBytes);
  return outPath;
}
