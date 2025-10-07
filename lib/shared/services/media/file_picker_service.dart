import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import '../core/error_handling_service.dart';

class FilePickerService {
  // Platform-specific file picker implementation
  static Future<FilePickerResult?> pickFiles({
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    bool allowMultiple = false,
  }) async {
    try {
      // Check if we're on a supported platform
      if (kIsWeb) {
        // Web platform - use web-specific implementation
        return await FilePicker.platform.pickFiles(
          type: type,
          allowedExtensions: allowedExtensions,
          allowMultiple: allowMultiple,
        );
      } else {
        // Mobile platforms - use standard implementation
        return await FilePicker.platform.pickFiles(
          type: type,
          allowedExtensions: allowedExtensions,
          allowMultiple: allowMultiple,
        );
      }
    } catch (e) {
      // Handle platform-specific errors gracefully
      ErrorHandlingService.handleError(
        'File picker error: $e',
        exception: e,
        type: ErrorType.application,
        context: 'FilePickerService.pickFiles',
      );
      return null;
    }
  }

  // Pick images specifically
  static Future<FilePickerResult?> pickImages({
    bool allowMultiple = false,
  }) async {
    return await pickFiles(type: FileType.image, allowMultiple: allowMultiple);
  }

  // Pick documents
  static Future<FilePickerResult?> pickDocuments({
    List<String>? allowedExtensions,
    bool allowMultiple = false,
  }) async {
    return await pickFiles(
      type: FileType.custom,
      allowedExtensions: allowedExtensions,
      allowMultiple: allowMultiple,
    );
  }

  // Check if file picker is supported on current platform
  static bool get isSupported {
    // File picker is supported on all platforms including web
    return true;
  }

  // Save file dialog: returns selected full path including file name
  static Future<String?> saveFile({
    String? dialogTitle,
    String? fileName,
    List<String>? allowedExtensions,
    String? initialDirectory,
    Uint8List? bytes,
  }) async {
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: dialogTitle,
        fileName: fileName,
        type: allowedExtensions == null ? FileType.any : FileType.custom,
        allowedExtensions: allowedExtensions,
        initialDirectory: initialDirectory,
        bytes: bytes,
      );
      return path;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Save file error: $e',
        exception: e,
        type: ErrorType.application,
        context: 'FilePickerService.saveFile',
      );
      return null;
    }
  }

  // Pick a directory (desktop/mobile platforms)
  static Future<String?> pickDirectory({String? dialogTitle}) async {
    try {
      final dir = await FilePicker.platform.getDirectoryPath(
        dialogTitle: dialogTitle,
      );
      return dir;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Pick directory error: $e',
        exception: e,
        type: ErrorType.application,
        context: 'FilePickerService.pickDirectory',
      );
      return null;
    }
  }
}
