import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class PermissionManager {
  static bool _isDialogOpen = false;

  static Future<void> showPermissionHelp(
    BuildContext context, {
    required String title,
    required String message,
  }) async {
    if (_isDialogOpen || !context.mounted) return;
    _isDialogOpen = true;
    try {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Row(
            children: const [
              Icon(Icons.lock),
              SizedBox(width: 8),
              Text('Permission required'),
            ],
          ),
          content: SingleChildScrollView(child: Text('$title\n\n$message')),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } finally {
      _isDialogOpen = false;
    }
  }

  static Future<void> handleMediaPermissionError(
    BuildContext context,
    Object error, {
    required bool isCamera,
  }) async {
    String platformNotes = '';
    if (Platform.isAndroid) {
      platformNotes = isCamera
          ? '• Ensure Camera permission is granted in App Settings.\n• On Android 13+, Photos permission (READ_MEDIA_IMAGES) is required for gallery.'
          : '• Ensure Photos/Media permission is granted in App Settings.\n• On Android 13+, Photos permission (READ_MEDIA_IMAGES) is required.';
    } else if (Platform.isIOS) {
      platformNotes = isCamera
          ? '• Enable Camera access in Settings > Privacy > Camera for this app.'
          : '• Enable Photos access in Settings > Privacy > Photos for this app.';
    } else {
      platformNotes =
          '• On this platform, the OS prompt or picker dialog handles permissions.';
    }

    final title = isCamera
        ? 'Camera access is needed'
        : 'Photo library access is needed';
    final message = _messageFor(error, fallback: platformNotes);
    await showPermissionHelp(context, title: title, message: message);
  }

  static String _messageFor(Object error, {required String fallback}) {
    if (error is PlatformException) {
      return 'Code: ${error.code}\n${error.message ?? ''}\n\n$fallback';
    }
    return fallback;
  }
}
