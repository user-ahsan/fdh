import 'dart:developer' as developer;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/core/error_handling_service.dart';

/// Cross-platform error boundary widget that handles errors gracefully
class CrossPlatformErrorBoundary extends StatefulWidget {

  const CrossPlatformErrorBoundary({
    required this.child, super.key,
    this.fallback,
    this.errorTitle,
    this.errorMessage,
  });
  final Widget child;
  final Widget? fallback;
  final String? errorTitle;
  final String? errorMessage;

  @override
  State<CrossPlatformErrorBoundary> createState() =>
      _CrossPlatformErrorBoundaryState();
}

class _CrossPlatformErrorBoundaryState
    extends State<CrossPlatformErrorBoundary> {
  bool hasError = false;
  String? errorDetails;
  FlutterExceptionHandler? _previousHandler;
  // Keep a reference to restore platform onError
  bool Function(Object, StackTrace)? _prevPlatformOnError;

  @override
  void initState() {
    super.initState();

    // Set up error handling for different platforms
    if (kDebugMode) {
      _previousHandler = FlutterError.onError;
      FlutterError.onError = (details) {
        if (!mounted) {
          _previousHandler?.call(details);
          return;
        }
        // Print to console and forward to error handling service
        developer.log(
          'FlutterError: ${details.exceptionAsString()}',
          name: 'ErrorBoundary',
          error: details.exception,
          stackTrace: details.stack,
        );
        ErrorHandlingService.handleError(
          'Flutter build error',
          exception: details.exception,
          stackTrace: details.stack,
          context: 'CrossPlatformErrorBoundary',
        );
        // Defer state update to avoid setState during build
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            hasError = true;
            errorDetails = details.toString();
          });
        });
      };

      // Capture uncaught async errors via PlatformDispatcher
      _prevPlatformOnError = ui.PlatformDispatcher.instance.onError;
      ui.PlatformDispatcher.instance.onError =
          (error, stack) {
            developer.log(
              'PlatformDispatcher error: $error',
              name: 'ErrorBoundary',
              error: error,
              stackTrace: stack,
            );
            ErrorHandlingService.handleError(
              'PlatformDispatcher error',
              exception: error,
              stackTrace: stack,
              context: 'CrossPlatformErrorBoundary',
            );
            if (mounted) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!mounted) return;
                setState(() {
                  hasError = true;
                  errorDetails = 'Unhandled error: $error\n$stack';
                });
              });
            }
            return _prevPlatformOnError?.call(error, stack) ?? true; // handled
          };
    }
  }

  @override
  void dispose() {
    if (kDebugMode) {
      // Restore previous handler to avoid stale closures calling setState
      FlutterError.onError = _previousHandler;
      _previousHandler = null;
      ui.PlatformDispatcher.instance.onError = _prevPlatformOnError;
      _prevPlatformOnError = null;
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (hasError) {
      return _buildErrorWidget();
    }

    return widget.child;
  }

  Widget _buildErrorWidget() {
    if (widget.fallback != null) {
      return widget.fallback!;
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Error'),
        backgroundColor: Colors.red,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error_outline, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text(
                widget.errorTitle ?? 'Something went wrong',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                widget.errorMessage ??
                    'An unexpected error occurred. Please try again.',
                style: const TextStyle(fontSize: 16),
                textAlign: TextAlign.center,
              ),
              if (kDebugMode && errorDetails != null) ...[
                const SizedBox(height: 16),
                const Text(
                  'Debug Information:',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.grey[200],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    errorDetails!,
                    style: const TextStyle(
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    hasError = false;
                    errorDetails = null;
                  });
                },
                child: const Text('Try Again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Simple error boundary for specific widgets
class ErrorBoundary extends StatelessWidget {

  const ErrorBoundary({required this.child, super.key, this.errorBuilder});
  final Widget child;
  final Widget Function(String error)? errorBuilder;

  @override
  Widget build(BuildContext context) => CrossPlatformErrorBoundary(
      fallback: errorBuilder != null
          ? Builder(builder: (context) => errorBuilder!('An error occurred'))
          : null,
      child: child,
    );
}
