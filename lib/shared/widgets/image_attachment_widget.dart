import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../features/orders/data/db/app_database.dart';
import '../providers/providers.dart';
import '../services/core/permission_manager.dart';
import '../services/media/image_attachment_service.dart';

class ImageAttachmentWidget extends HookConsumerWidget {

  const ImageAttachmentWidget({
    required this.orderId, required this.attachments, super.key,
    this.onAttachmentsChanged,
    this.isTemporary = false,
  });
  final String orderId;
  final List<Attachment> attachments;
  final VoidCallback? onAttachmentsChanged;
  final bool isTemporary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageAttachmentService = ref.read(imageAttachmentServiceProvider);
    final isLoading = useState(false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Attachments (${attachments.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.camera_alt),
                  onPressed: isLoading.value
                      ? null
                      : () => _addImageFromCamera(
                          context,
                          ref,
                          imageAttachmentService,
                          isLoading,
                        ),
                  tooltip: 'Take Photo',
                ),
                IconButton(
                  icon: const Icon(Icons.photo_library),
                  onPressed: isLoading.value
                      ? null
                      : () => _addImageFromGallery(
                          context,
                          ref,
                          imageAttachmentService,
                          isLoading,
                        ),
                  tooltip: 'Choose from Gallery',
                ),
                IconButton(
                  icon: const Icon(Icons.add_photo_alternate),
                  onPressed: isLoading.value
                      ? null
                      : () => _addMultipleImages(
                          context,
                          ref,
                          imageAttachmentService,
                          isLoading,
                        ),
                  tooltip: 'Add Multiple Images',
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (attachments.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              border: Border.all(color: Colors.grey.shade300),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Text(
                'No attachments yet. Tap the camera icon to add images.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemCount: attachments.length,
            itemBuilder: (context, index) {
              final attachment = attachments[index];
              return _buildAttachmentThumbnail(
                context,
                ref,
                imageAttachmentService,
                attachment,
                isLoading,
              );
            },
          ),
      ],
    );
  }

  Widget _buildAttachmentThumbnail(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    Attachment attachment,
    ValueNotifier<bool> isLoading,
  ) => _AttachmentThumbnailWidget(
      attachment: attachment,
      isLoading: isLoading,
      onDelete: () => _deleteAttachment(
        context,
        ref,
        imageAttachmentService,
        attachment,
        isLoading,
      ),
      onPreview: () => _showImagePreview(
        context,
        ref,
        imageAttachmentService,
        attachment,
      ),
    );
class _AttachmentThumbnailWidget extends HookConsumerWidget {
  final Attachment attachment;
  final ValueNotifier<bool> isLoading;
  final VoidCallback onDelete;
  final VoidCallback onPreview;

  const _AttachmentThumbnailWidget({
    required this.attachment,
    required this.isLoading,
    required this.onDelete,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageAttachmentService = ref.read(imageAttachmentServiceProvider);

    // Cache the futures so they don't re-run on every parent widget rebuild.
    final thumbnailFuture = useMemoized(
      () => imageAttachmentService.getAttachmentThumbnail(attachment),
      [attachment.id, attachment.updatedAt],
    );
    final mainFileFuture = useMemoized(
      () => imageAttachmentService.getAttachmentFile(attachment),
      [attachment.id, attachment.updatedAt],
    );

    // Wrap in useFuture for reactivity
    final thumbnailSnapshot = useFuture(thumbnailFuture);

    return GestureDetector(
      onTap: onPreview,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Builder(
                builder: (context) {
                  if (thumbnailSnapshot.connectionState == ConnectionState.waiting) {
                    return ColoredBox(
                      color: Colors.grey.shade200,
                      child: const Center(
                        child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                          ),
                        ),
                      ),
                    );
                  } else if (thumbnailSnapshot.hasData && thumbnailSnapshot.data != null) {
                    return Image.file(
                      thumbnailSnapshot.data!,
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: double.infinity,
                      cacheWidth: 300, // Downsample image for memory optimization
                      errorBuilder: (context, error, stackTrace) => FutureBuilder<File?>(
                          future: mainFileFuture,
                          builder: (context, mainSnapshot) {
                            if (mainSnapshot.connectionState == ConnectionState.waiting) {
                              return ColoredBox(
                                color: Colors.grey.shade200,
                                child: const Center(
                                  child: SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      valueColor: AlwaysStoppedAnimation<Color>(Colors.grey),
                                    ),
                                  ),
                                ),
                              );
                            } else if (mainSnapshot.hasData && mainSnapshot.data != null) {
                              return Image.file(
                                mainSnapshot.data!,
                                fit: BoxFit.cover,
                                width: double.infinity,
                                height: double.infinity,
                                cacheWidth: 300, // Downsample image
                              );
                            } else {
                              return ColoredBox(
                                color: Colors.grey.shade200,
                                child: const Icon(
                                  Icons.image,
                                  color: Colors.grey,
                                  size: 32,
                                ),
                              );
                            }
                          },
                        ),
                    );
                  } else {
                    return ColoredBox(
                      color: Colors.grey.shade200,
                      child: const Icon(
                        Icons.image,
                        color: Colors.grey,
                        size: 32,
                      ),
                    );
                  }
                },
              ),
            ),
            Positioned(
              top: 4,
              right: 4,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  shape: BoxShape.circle,
                ),
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 16),
                  onPressed: isLoading.value ? null : onDelete,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 24,
                    minHeight: 24,
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                decoration: const BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(8),
                    bottomRight: Radius.circular(8),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      formatFileSize(attachment.fileSize),
                      style: const TextStyle(color: Colors.white, fontSize: 10),
                      textAlign: TextAlign.center,
                    ),
                    if (attachment.syncStatus == 'uploading')
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '${bytes}B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)}KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
  }
}

  Future<void> _addImageFromCamera(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    ValueNotifier<bool> isLoading,
  ) async {
    isLoading.value = true;
    try {
      final imageFile = await imageAttachmentService.pickImageFromCamera();
      if (imageFile != null && context.mounted) {
        await _saveImageAttachment(
          context,
          ref,
          imageAttachmentService,
          imageFile,
        );
      }
    } catch (e) {
      await PermissionManager.handleMediaPermissionError(
        context,
        e,
        isCamera: true,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to capture image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _addImageFromGallery(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    ValueNotifier<bool> isLoading,
  ) async {
    isLoading.value = true;
    try {
      final imageFile = await imageAttachmentService.pickImageFromGallery();
      if (imageFile != null && context.mounted) {
        await _saveImageAttachment(
          context,
          ref,
          imageAttachmentService,
          imageFile,
        );
      }
    } catch (e) {
      await PermissionManager.handleMediaPermissionError(
        context,
        e,
        isCamera: false,
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _addMultipleImages(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    ValueNotifier<bool> isLoading,
  ) async {
    isLoading.value = true;
    try {
      final imageFiles = await imageAttachmentService.pickMultipleImages();
      for (final imageFile in imageFiles) {
        if (context.mounted) {
          await _saveImageAttachment(
            context,
            ref,
            imageAttachmentService,
            imageFile,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to pick images: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _saveImageAttachment(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    File imageFile,
  ) async {
    try {
      await imageAttachmentService.saveImageAttachment(
        orderId: orderId,
        imageFile: imageFile,
        isTemporary: isTemporary,
      );

      // Refresh attachments
      onAttachmentsChanged?.call();
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save image: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }

  Future<void> _deleteAttachment(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    Attachment attachment,
    ValueNotifier<bool> isLoading,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Attachment'),
        content: const Text('Are you sure you want to delete this image?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed ?? false) {
      isLoading.value = true;
      try {
        await imageAttachmentService.deleteAttachment(attachment);

        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Attachment deleted successfully'),
              backgroundColor: Colors.green,
            ),
          );
        }

        // Refresh attachments
        onAttachmentsChanged?.call();
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to delete attachment: $e'),
              backgroundColor: Colors.red,
            ),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }
  }

  void _showImagePreview(
    BuildContext context,
    WidgetRef ref,
    ImageAttachmentService imageAttachmentService,
    Attachment attachment,
  ) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: FutureBuilder<File?>(
          future: imageAttachmentService.getAttachmentFile(attachment),
          builder: (context, snapshot) {
            if (snapshot.hasData && snapshot.data != null) {
              return Stack(
                children: [
                  Center(
                    child: InteractiveViewer(child: Image.file(snapshot.data!)),
                  ),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  // File info
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.all(16),
                      decoration: const BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.only(
                          bottomLeft: Radius.circular(8),
                          bottomRight: Radius.circular(8),
                        ),
                      ),
                      child: Text(
                        '${attachment.fileName} (${_formatFileSize(attachment.fileSize)})',
                        style: const TextStyle(color: Colors.white),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              );
            } else {
              return const Center(child: CircularProgressIndicator());
            }
          },
        ),
      ),
    );
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) {
      return '${bytes}B';
    } else if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)}KB';
    } else {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
    }
  }

  // Removed status badge text/color; using spinner instead when processing
}
