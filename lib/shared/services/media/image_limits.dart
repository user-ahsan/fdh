// Image size and format limits, one place, so the picker, the
// compressor, and the uploader all enforce the same rules and show the
// same user visible errors. Nothing here silently drops an image.
library;

import 'dart:io';

import 'package:path/path.dart' as path;

class ImageLimits {
  ImageLimits._();

  /// Maximum file size accepted anywhere in the app, 10 MB.
  static const int maxFileSizeBytes = 10 * 1024 * 1024;

  /// Maximum dimension after compression, matches the picker limits.
  static const int maxWidth = 1920;
  static const int maxHeight = 1080;

  /// JPEG quality used for compression.
  static const int jpegQuality = 85;

  /// Formats the app accepts. HEIC is not accepted because the in app
  /// decoder cannot reliably read it on every device.
  static const List<String> allowedExtensions = <String>[
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
  ];

  static String get maxSizeLabel => '10 MB';

  static String get allowedFormatsLabel => 'JPG, PNG, or WebP';

  /// Returns a human readable error when [file] breaks a limit, or null
  /// when the file is acceptable. Extension and size are checked here,
  /// content decoding is checked by the attachment service.
  static String? validateFile(File file, int fileSizeBytes) {
    final ext = path.extension(file.path).toLowerCase();
    if (!allowedExtensions.contains(ext)) {
      return 'That file is a $ext file. Please pick a JPG, PNG, or WebP photo.';
    }
    if (fileSizeBytes == 0) {
      return 'That image file is empty.';
    }
    if (fileSizeBytes > maxFileSizeBytes) {
      return 'Image is too large. Maximum size is $maxSizeLabel.';
    }
    return null;
  }
}
