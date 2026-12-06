import 'dart:math';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/network_quality.dart';

enum RetryErrorType {
  transient,
  rateLimit,
  networkSwitch,
  poorQuality,
  permanent,
}

class NetworkRetryStrategy {
  static const Duration _baseDelay = Duration(seconds: 2);
  static const Duration _maxDelay = Duration(seconds: 120);
  static const int _defaultMaxRetries = 5;

  static Duration calculateDelay({
    required int attempt,
    required NetworkQuality quality,
    required RetryErrorType errorType,
  }) {
    Duration baseDelay;

    switch (errorType) {
      case RetryErrorType.transient:
        baseDelay = _exponentialBackoff(attempt);
        break;
      case RetryErrorType.rateLimit:
        baseDelay = _linearBackoff(attempt);
        break;
      case RetryErrorType.networkSwitch:
        return const Duration(seconds: 2);
      case RetryErrorType.poorQuality:
        baseDelay = _extendedBackoff(attempt);
        break;
      case RetryErrorType.permanent:
        return Duration.zero;
    }

    baseDelay = _adjustForQuality(baseDelay, quality);

    final jitter = _calculateJitter(baseDelay);
    return baseDelay + jitter;
  }

  static Duration _exponentialBackoff(int attempt) {
    final delayMs = _baseDelay.inMilliseconds * pow(2, attempt);
    return Duration(
      milliseconds: min(delayMs.toInt(), _maxDelay.inMilliseconds),
    );
  }

  static Duration _linearBackoff(int attempt) {
    final delayMs = 5000 + (attempt * 5000);
    return Duration(milliseconds: min(delayMs, _maxDelay.inMilliseconds));
  }

  static Duration _extendedBackoff(int attempt) {
    final delays = [5000, 15000, 30000, 60000, 120000];
    final index = min(attempt, delays.length - 1);
    return Duration(milliseconds: delays[index]);
  }

  static Duration _adjustForQuality(Duration base, NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return base;
      case NetworkQuality.fair:
        return base * 1.5;
      case NetworkQuality.poor:
        return base * 2;
      case NetworkQuality.offline:
        return const Duration(seconds: 30);
    }
  }

  static Duration _calculateJitter(Duration base) {
    final random = Random();
    final jitterMs = (base.inMilliseconds * 0.1 * random.nextDouble()).round();
    return Duration(milliseconds: jitterMs);
  }

  static bool shouldRetry({
    required Object error,
    required int attemptCount,
    int maxRetries = _defaultMaxRetries,
  }) {
    if (attemptCount >= maxRetries) {
      return false;
    }

    final errorType = classifyError(error);
    return errorType != RetryErrorType.permanent;
  }

  /// HTTP status codes that mean the session itself is rejected.
  /// These must never be retried blindly: the session manager
  /// refreshes the token instead, and a confirmed invalid token ends
  /// the session with a visible error, never a silent logout.
  static bool isAuthErrorStatus(int status) => status == 401 || status == 403;

  /// Classifies an HTTP status code the same way [classifyError]
  /// classifies exceptions, for callers that only have a status.
  static RetryErrorType classifyHttpStatus(int status) {
    if (isAuthErrorStatus(status)) {
      return RetryErrorType.permanent;
    }
    if (status == 429) {
      return RetryErrorType.rateLimit;
    }
    if (status == 500 || status == 502 || status == 503 || status == 504) {
      return RetryErrorType.transient;
    }
    if (status >= 400 && status < 500) {
      return RetryErrorType.permanent;
    }
    return RetryErrorType.transient;
  }

  static RetryErrorType classifyError(Object error) {
    if (error is PostgrestException) {
      final code = error.code;

      if (code == '42804' ||
          code == '42P01' ||
          code == '42703' ||
          code == '42P07' ||
          code == '23505') {
        return RetryErrorType.permanent;
      }

      if (code == '429' || error.message.contains('rate limit')) {
        return RetryErrorType.rateLimit;
      }

      if (code == '401' || code == '403') {
        return RetryErrorType.permanent;
      }

      // A numeric 4xx Postgrest code is a client error, same as the
      // matching HTTP status: permanent, retrying cannot help. This
      // was a bug, code 404 used to fall through to transient.
      final numericCode = int.tryParse(code ?? '');
      if (numericCode != null &&
          numericCode >= 400 &&
          numericCode < 500) {
        return RetryErrorType.permanent;
      }

      if (code == '503' || code == '500' || code == '502') {
        return RetryErrorType.transient;
      }

      return RetryErrorType.transient;
    }

    if (error is AuthException) {
      final code = error.statusCode;
      if (code == '401' || code == '403') {
        return RetryErrorType.permanent;
      }
      return RetryErrorType.transient;
    }

    final text = error.toString().toLowerCase();
    if (text.contains('bad state: cannot add new events after calling close') ||
        text.contains('cannot add new events after calling close')) {
      // A closed stream is a lifecycle bug, not a network failure.
      // Never retry it, the emitter fix guards it instead.
      return RetryErrorType.permanent;
    }

    if (text.contains('socketexception') ||
        text.contains('timeoutexception') ||
        text.contains('handshakeexception') ||
        text.contains('failed host lookup') ||
        text.contains('certificate') ||
        text.contains('ssl') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection timed out')) {
      return RetryErrorType.transient;
    }

    if (error.toString().contains('SocketException') ||
        error.toString().contains('TimeoutException') ||
        error.toString().contains('HandshakeException')) {
      return RetryErrorType.transient;
    }

    if (error.toString().contains('NetworkImageLoadException')) {
      return RetryErrorType.transient;
    }

    return RetryErrorType.permanent;
  }

  static bool shouldPauseUntilBetterNetwork(NetworkQuality quality) => quality == NetworkQuality.offline || quality == NetworkQuality.poor;

  static Future<void> waitForBetterNetwork({
    required NetworkQuality currentQuality,
    Duration maxWait = const Duration(minutes: 5),
  }) async {
    if (!shouldPauseUntilBetterNetwork(currentQuality)) {
      return;
    }

    final startTime = DateTime.now();

    while (DateTime.now().difference(startTime) < maxWait) {
      await Future.delayed(const Duration(seconds: 10));

      final now = DateTime.now();
      if (now.difference(startTime) >= maxWait) {
        break;
      }
    }
  }

  static int recommendMaxRetries(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
      case NetworkQuality.good:
        return 3;
      case NetworkQuality.fair:
        return 5;
      case NetworkQuality.poor:
        return 7;
      case NetworkQuality.offline:
        return 10;
    }
  }

  static Duration recommendTimeout(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
        return const Duration(seconds: 10);
      case NetworkQuality.good:
        return const Duration(seconds: 20);
      case NetworkQuality.fair:
        return const Duration(seconds: 30);
      case NetworkQuality.poor:
        return const Duration(seconds: 60);
      case NetworkQuality.offline:
        return const Duration(seconds: 90);
    }
  }

  static String getUserFriendlyMessage({
    required Object error,
    required int attemptCount,
    required NetworkQuality quality,
  }) {
    final errorType = classifyError(error);

    switch (errorType) {
      case RetryErrorType.transient:
        return 'Network issue detected. Retrying... (Attempt $attemptCount)';
      case RetryErrorType.rateLimit:
        return 'Server is busy. Waiting before retry...';
      case RetryErrorType.networkSwitch:
        return 'Network changed. Resuming...';
      case RetryErrorType.poorQuality:
        return 'Slow network detected. Operation will continue when connection improves.';
      case RetryErrorType.permanent:
        return 'Unable to complete operation. Please check your data and try again.';
    }
  }
}
