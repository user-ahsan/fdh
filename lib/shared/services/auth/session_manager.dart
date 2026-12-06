import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../realtime/realtime_status_emitter.dart';

/// Outcome of a session refresh attempt.
enum SessionRefreshOutcome {
  /// A valid session is present, no refresh was needed.
  valid,

  /// The token was refreshed successfully.
  refreshed,

  /// No session exists at all, nothing to refresh.
  noSession,

  /// Refresh failed for a transient reason (network down, timeout,
  /// server 5xx). The local session is kept, the user stays signed in
  /// and offline work continues. Never a reason to sign out.
  transientFailure,

  /// Refresh failed because the refresh token itself is invalid or
  /// revoked (HTTP 401, 403, invalid refresh token). The user must
  /// sign in again, but only after a visible error is shown.
  invalidSession,
}

/// A visible session problem that the UI must show to the user.
/// Sessions must never expire silently, so every failure that needs
/// the user to act is published here instead of logging the user out.
class SessionError {
  const SessionError({
    required this.kind,
    required this.message,
    this.isTransient = false,
  });

  /// Kind is one of: refreshFailed, sessionExpired, offline.
  final String kind;

  /// Human readable message safe to show in a SnackBar or dialog.
  final String message;

  /// True when the problem may resolve itself once the network
  /// returns. Transient errors never sign the user out.
  final bool isTransient;
}

/// Result of [SessionManager.ensureSession].
class SessionEnsureResult {
  const SessionEnsureResult({
    required this.outcome,
    this.error,
    this.attempts = 0,
  });

  final SessionRefreshOutcome outcome;
  final SessionError? error;

  /// Number of refresh attempts made during this call.
  final int attempts;

  /// True when the app may keep working with the current session,
  /// including offline with a stale but usable local session.
  bool get sessionUsable =>
      outcome == SessionRefreshOutcome.valid ||
      outcome == SessionRefreshOutcome.refreshed ||
      outcome == SessionRefreshOutcome.transientFailure;

  /// True only when the session is definitely gone and the user must
  /// sign in again.
  bool get mustSignInAgain =>
      outcome == SessionRefreshOutcome.invalidSession ||
      outcome == SessionRefreshOutcome.noSession;
}

/// Small port over the Supabase auth client so session refresh logic
/// can be unit tested with a fake instead of a live Supabase client.
abstract class SessionRefreshPort {
  Session? get currentSession;

  /// Refreshes the session. Throws on failure.
  Future<AuthResponse> refreshSession([String? refreshToken]);

  /// Signs the user out. Only ever called from an explicit user
  /// action, never from a refresh failure path.
  Future<void> signOut();
}

/// Production port backed by a real Supabase client.
class SupabaseSessionRefreshPort implements SessionRefreshPort {
  SupabaseSessionRefreshPort(this._client);

  final SupabaseClient _client;

  @override
  Session? get currentSession => _client.auth.currentSession;

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) =>
      _client.auth.refreshSession(refreshToken);

  @override
  Future<void> signOut() => _client.auth.signOut();
}

/// Owns session lifetime for the app.
///
/// Rules enforced here:
/// - The session is refreshed on app start.
/// - Refresh failures are retried with exponential backoff.
/// - A transient failure never signs the user out and never clears
///   the local session, so offline use keeps working.
/// - Only a confirmed invalid refresh token ends the session, and
///   even then a visible [SessionError] is emitted first so the
///   logout is never silent.
/// - This class never calls signOut on its own.
class SessionManager {
  SessionManager(
    this._port, {
    Duration baseDelay = const Duration(seconds: 1),
    Duration maxDelay = const Duration(seconds: 30),
    int maxAttempts = 5,
    Duration Function(int attempt)? delayOverride,
    Random? random,
  })  : _baseDelay = baseDelay,
        _maxDelay = maxDelay,
        _maxAttempts = maxAttempts,
        _delayOverride = delayOverride,
        _random = random ?? Random();

  final SessionRefreshPort _port;
  final Duration _baseDelay;
  final Duration _maxDelay;
  final int _maxAttempts;
  final Duration Function(int attempt)? _delayOverride;
  final Random _random;

  final RealtimeStatusEmitter<SessionError> _errorEmitter =
      RealtimeStatusEmitter<SessionError>();

  /// Stream of visible session problems. The UI listens to this and
  /// shows a SnackBar or dialog. Never closes unexpectedly.
  Stream<SessionError> get sessionErrors => _errorEmitter.stream;

  bool _disposed = false;
  bool get isDisposed => _disposed;

  /// Delay before retry [attempt] (1 based). Exponential backoff with
  /// up to 25 percent jitter, capped at [_maxDelay].
  Duration delayForAttempt(int attempt) {
    if (_delayOverride != null) {
      return _delayOverride(attempt);
    }
    final exponentialMs =
        _baseDelay.inMilliseconds * (1 << (attempt - 1).clamp(0, 10));
    final cappedMs = exponentialMs.clamp(
      _baseDelay.inMilliseconds,
      _maxDelay.inMilliseconds,
    );
    final jitterMs = (_random.nextDouble() * cappedMs * 0.25).round();
    return Duration(milliseconds: cappedMs + jitterMs);
  }

  /// True when [error] means the refresh token itself is rejected.
  /// Only these errors end a session.
  static bool isInvalidSessionError(Object error) {
    final text = error.toString().toLowerCase();
    if (error is AuthException) {
      final code = error.statusCode;
      if (code == '401' || code == '403') {
        return true;
      }
    }
    return text.contains('invalid refresh token') ||
        text.contains('refresh token not found') ||
        text.contains('refresh token expired') ||
        text.contains('invalid_grant') ||
        text.contains('session expired') ||
        text.contains('token expired') && text.contains('refresh');
  }

  /// True when [error] is transient: network down, timeout, DNS,
  /// TLS handshake, or a server 5xx. These must never sign out.
  static bool isTransientError(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('socketexception') ||
        text.contains('timeoutexception') ||
        text.contains('handshakeexception') ||
        text.contains('clientexception') ||
        text.contains('network is unreachable') ||
        text.contains('failed host lookup') ||
        text.contains('connection refused') ||
        text.contains('connection reset') ||
        text.contains('connection timed out') ||
        text.contains('500') ||
        text.contains('502') ||
        text.contains('503') ||
        text.contains('504');
  }

  /// Ensures a usable session at app start.
  ///
  /// - No session: returns [SessionRefreshOutcome.noSession].
  /// - Session valid for more than 60 seconds: returns valid.
  /// - Session expired or expiring soon: refreshes with retries.
  /// - Transient refresh failure: keeps the local session, emits a
  ///   visible error, returns transientFailure. Never signs out.
  /// - Invalid refresh token: emits a visible error, returns
  ///   invalidSession. The caller shows the login screen.
  Future<SessionEnsureResult> ensureSession() async {
    if (_disposed) {
      return const SessionEnsureResult(
        outcome: SessionRefreshOutcome.transientFailure,
      );
    }

    final session = _port.currentSession;
    if (session == null) {
      return const SessionEnsureResult(
        outcome: SessionRefreshOutcome.noSession,
      );
    }

    final expiresAt = session.expiresAt;
    final nowSeconds = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final needsRefresh = expiresAt == null || expiresAt - nowSeconds < 60;
    if (!needsRefresh) {
      return const SessionEnsureResult(
        outcome: SessionRefreshOutcome.valid,
      );
    }

    return refreshWithRetry();
  }

  /// Refreshes the session, retrying transient failures with
  /// exponential backoff up to [_maxAttempts] times.
  Future<SessionEnsureResult> refreshWithRetry() async {
    var attempts = 0;

    while (attempts < _maxAttempts) {
      attempts++;
      try {
        final response = await _port.refreshSession();
        if (response.session != null) {
          return SessionEnsureResult(
            outcome: SessionRefreshOutcome.refreshed,
            attempts: attempts,
          );
        }
      } catch (e) {
        if (isInvalidSessionError(e)) {
          final error = SessionError(
            kind: 'sessionExpired',
            message:
                'Your session has expired. Please sign in again to continue.',
          );
          _errorEmitter.emit(error);
          return SessionEnsureResult(
            outcome: SessionRefreshOutcome.invalidSession,
            error: error,
            attempts: attempts,
          );
        }
        if (attempts >= _maxAttempts) {
          break;
        }
        if (!isTransientError(e)) {
          break;
        }
      }

      if (attempts < _maxAttempts) {
        await Future.delayed(delayForAttempt(attempts));
      }
    }

    final error = SessionError(
      kind: 'refreshFailed',
      message:
          'Could not refresh your session. You are still signed in and can keep working offline. We will retry when the connection returns.',
      isTransient: true,
    );
    _errorEmitter.emit(error);
    return SessionEnsureResult(
      outcome: SessionRefreshOutcome.transientFailure,
      error: error,
      attempts: attempts,
    );
  }

  /// Idempotent dispose. Never throws.
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _errorEmitter.dispose();
  }
}
