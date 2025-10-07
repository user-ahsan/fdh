import 'dart:async';
import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ErrorHandlingService {
  static const String _errorLogKey = 'error_logs';
  static const int _maxErrorLogs = 100;
  static final List<AppError> _errorLogs = [];
  static final StreamController<AppError> _errorController =
      StreamController<AppError>.broadcast();

  // Initialize error handling
  static Future<void> initialize() async {
    // Load error logs from storage
    await _loadErrorLogs();

    // Set up global error handlers
    FlutterError.onError = (FlutterErrorDetails details) {
      _handleFlutterError(details);
    };

    // Set up platform error handler
    PlatformDispatcher.instance.onError = (error, stack) {
      _handlePlatformError(error, stack);
      return true;
    };
  }

  // Handle Flutter framework errors
  static void _handleFlutterError(FlutterErrorDetails details) {
    final error = AppError(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: ErrorType.flutter,
      message: details.exception.toString(),
      stackTrace: details.stack?.toString(),
      timestamp: DateTime.now(),
      context: details.context?.toString(),
    );

    _logError(error);
    _notifyError(error);
  }

  // Handle platform errors
  static void _handlePlatformError(Object error, StackTrace stack) {
    final appError = AppError(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: ErrorType.platform,
      message: error.toString(),
      stackTrace: stack.toString(),
      timestamp: DateTime.now(),
    );

    _logError(appError);
    _notifyError(appError);
  }

  // Handle custom application errors
  static void handleError(
    String message, {
    Object? exception,
    StackTrace? stackTrace,
    ErrorType type = ErrorType.application,
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    final error = AppError(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      type: type,
      message: message,
      exception: exception?.toString(),
      stackTrace: stackTrace?.toString(),
      timestamp: DateTime.now(),
      context: context,
      metadata: metadata,
    );

    _logError(error);
    _notifyError(error);
  }

  // User action logging (console + persisted error log stream)
  static void logUserAction(
    String action, {
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    handleError(
      'Action: $action',
      type: ErrorType.application,
      context: context,
      metadata: metadata,
    );
  }

  // Log error to memory and storage
  static void _logError(AppError error) {
    // Add to memory
    _errorLogs.insert(0, error);

    // Keep only the latest errors
    if (_errorLogs.length > _maxErrorLogs) {
      _errorLogs.removeRange(_maxErrorLogs, _errorLogs.length);
    }

    // Log to console in debug mode
    if (kDebugMode) {
      developer.log(
        error.message,
        name: 'ErrorHandling',
        error: error.exception,
        stackTrace: error.stackTrace != null
            ? StackTrace.fromString(error.stackTrace!)
            : null,
      );
    }

    // Save to storage
    _saveErrorLogs();
  }

  // Notify error to listeners
  static void _notifyError(AppError error) {
    _errorController.add(error);
  }

  // Load error logs from storage
  static Future<void> _loadErrorLogs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final errorLogsJson = prefs.getStringList(_errorLogKey) ?? [];

      _errorLogs.clear();
      for (final errorJson in errorLogsJson) {
        try {
          final error = AppError.fromJson(errorJson);
          _errorLogs.add(error);
        } catch (e) {
          // Skip invalid error logs
          continue;
        }
      }
    } catch (e) {
      // Handle storage loading errors
      print('Failed to load error logs: $e');
    }
  }

  // Save error logs to storage
  static Future<void> _saveErrorLogs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final errorLogsJson = _errorLogs.map((error) => error.toJson()).toList();
      await prefs.setStringList(_errorLogKey, errorLogsJson);
    } catch (e) {
      // Handle storage saving errors
      print('Failed to save error logs: $e');
    }
  }

  // Get error logs
  static List<AppError> getErrorLogs() => List.unmodifiable(_errorLogs);

  // Get recent errors
  static List<AppError> getRecentErrors({int limit = 10}) {
    return _errorLogs.take(limit).toList();
  }

  // Get errors by type
  static List<AppError> getErrorsByType(ErrorType type) {
    return _errorLogs.where((error) => error.type == type).toList();
  }

  // Clear error logs
  static Future<void> clearErrorLogs() async {
    _errorLogs.clear();
    await _saveErrorLogs();
  }

  // Get error stream
  static Stream<AppError> get errorStream => _errorController.stream;

  // Show error dialog
  static void showErrorDialog(
    BuildContext context, {
    required String title,
    required String message,
    String? details,
    VoidCallback? onRetry,
    VoidCallback? onDismiss,
  }) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.error, color: Colors.red),
            const SizedBox(width: 8),
            Text(title),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(message),
            if (details != null) ...[
              const SizedBox(height: 16),
              const Text(
                'Details:',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: Colors.grey[100],
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  details,
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (onRetry != null)
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                onRetry();
              },
              child: const Text('Retry'),
            ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              onDismiss?.call();
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  // Show error snackbar
  static void showErrorSnackBar(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 4),
    VoidCallback? onAction,
    String? actionLabel,
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: Colors.red,
        action: onAction != null && actionLabel != null
            ? SnackBarAction(
                label: actionLabel,
                textColor: Colors.white,
                onPressed: onAction,
              )
            : null,
      ),
    );
  }

  // Show success snackbar
  static void showSuccessSnackBar(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 2),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: Colors.green,
      ),
    );
  }

  // Show info snackbar
  static void showInfoSnackBar(
    BuildContext context, {
    required String message,
    Duration duration = const Duration(seconds: 3),
  }) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        duration: duration,
        backgroundColor: Colors.blue,
      ),
    );
  }

  // Dispose resources
  static void dispose() {
    _errorController.close();
  }
}

// Error types
enum ErrorType {
  flutter,
  platform,
  application,
  network,
  database,
  authentication,
  sync,
  validation,
  file,
  unknown,
}

// App error model
class AppError {
  final String id;
  final ErrorType type;
  final String message;
  final String? exception;
  final String? stackTrace;
  final DateTime timestamp;
  final String? context;
  final Map<String, dynamic>? metadata;

  AppError({
    required this.id,
    required this.type,
    required this.message,
    this.exception,
    this.stackTrace,
    required this.timestamp,
    this.context,
    this.metadata,
  });

  // Convert to JSON
  String toJson() {
    return '''
    {
      "id": "$id",
      "type": "${type.name}",
      "message": "${message.replaceAll('"', '\\"')}",
      "exception": ${exception != null ? '"${exception!.replaceAll('"', '\\"')}"' : 'null'},
      "stackTrace": ${stackTrace != null ? '"${stackTrace!.replaceAll('"', '\\"')}"' : 'null'},
      "timestamp": "${timestamp.toIso8601String()}",
      "context": ${context != null ? '"${context!.replaceAll('"', '\\"')}"' : 'null'},
      "metadata": ${metadata != null ? '${_mapToJson(metadata!)}' : 'null'}
    }
    ''';
  }

  // Convert from JSON
  factory AppError.fromJson(String json) {
    // Simple JSON parsing - in production, use a proper JSON library
    final id = _extractString(json, 'id') ?? '';
    final typeStr = _extractString(json, 'type') ?? 'unknown';
    final message = _extractString(json, 'message') ?? '';
    final exception = _extractString(json, 'exception');
    final stackTrace = _extractString(json, 'stackTrace');
    final timestampStr = _extractString(json, 'timestamp') ?? '';
    final context = _extractString(json, 'context');

    return AppError(
      id: id,
      type: ErrorType.values.firstWhere(
        (e) => e.name == typeStr,
        orElse: () => ErrorType.unknown,
      ),
      message: message,
      exception: exception,
      stackTrace: stackTrace,
      timestamp: DateTime.tryParse(timestampStr) ?? DateTime.now(),
      context: context,
    );
  }

  // Helper method to extract string from JSON
  static String? _extractString(String json, String key) {
    final pattern = RegExp('"$key":\\s*"([^"]*)"');
    final match = pattern.firstMatch(json);
    return match?.group(1);
  }

  // Helper method to convert map to JSON
  static String _mapToJson(Map<String, dynamic> map) {
    final entries = map.entries
        .map((e) => '"${e.key}": "${e.value}"')
        .join(',');
    return '{$entries}';
  }

  // Get formatted error message
  String getFormattedMessage() {
    final buffer = StringBuffer();
    buffer.writeln('Error: $message');

    if (exception != null) {
      buffer.writeln('Exception: $exception');
    }

    if (context != null) {
      buffer.writeln('Context: $context');
    }

    buffer.writeln('Time: ${timestamp.toLocal()}');
    buffer.writeln('Type: ${type.name}');

    return buffer.toString();
  }

  // Get short error message
  String getShortMessage() {
    return message.length > 100 ? '${message.substring(0, 100)}...' : message;
  }
}

// Error boundary widget
class ErrorBoundary extends StatefulWidget {
  final Widget child;
  final Widget Function(BuildContext context, AppError error)? errorBuilder;
  final VoidCallback? onError;

  const ErrorBoundary({
    Key? key,
    required this.child,
    this.errorBuilder,
    this.onError,
  }) : super(key: key);

  @override
  State<ErrorBoundary> createState() => _ErrorBoundaryState();
}

class _ErrorBoundaryState extends State<ErrorBoundary> {
  AppError? _error;

  @override
  void initState() {
    super.initState();
    ErrorHandlingService.errorStream.listen((error) {
      if (mounted) {
        setState(() {
          _error = error;
        });
        widget.onError?.call();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      if (widget.errorBuilder != null) {
        return widget.errorBuilder!(context, _error!);
      }

      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                'Something went wrong',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Text(
                  _error!.getShortMessage(),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _error = null;
                  });
                },
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      );
    }

    return widget.child;
  }
}
