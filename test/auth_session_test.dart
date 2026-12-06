import 'dart:async';
import 'dart:convert';

import 'package:fdh/shared/services/auth/session_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Builds a fake JWT whose payload carries the given expiry (seconds
/// since epoch). The gotrue Session reads expiresAt from this claim.
String fakeJwt({required int exp}) {
  String encode(Map<String, dynamic> json) =>
      base64Url.encode(utf8.encode(jsonEncode(json)));
  final header = encode({'alg': 'HS256', 'typ': 'JWT'});
  final payload = encode({'exp': exp, 'sub': 'user-1'});
  return '$header.$payload.signature';
}

Session fakeSession({required int expiresInSeconds}) {
  final exp =
      DateTime.now().millisecondsSinceEpoch ~/ 1000 + expiresInSeconds;
  return Session(
    accessToken: fakeJwt(exp: exp),
    tokenType: 'bearer',
    refreshToken: 'fake-refresh-token',
    user: const User(
      id: 'user-1',
      appMetadata: {},
      userMetadata: {},
      aud: 'authenticated',
      createdAt: '2026-01-01T00:00:00Z',
    ),
  );
}

/// Scriptable fake of the Supabase auth client for session tests.
class FakeSessionPort implements SessionRefreshPort {
  FakeSessionPort({Session? session}) : _session = session;

  Session? _session;

  /// Errors thrown by refresh, in order. Empty means success.
  final List<Object> refreshErrors = [];

  /// Refreshed session returned on success, if set.
  Session? refreshedSession;

  int refreshCalls = 0;
  int signOutCalls = 0;

  @override
  Session? get currentSession => _session;

  set session(Session? value) => _session = value;

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    refreshCalls++;
    if (refreshErrors.isNotEmpty) {
      throw refreshErrors.removeAt(0);
    }
    final next = refreshedSession ?? fakeSession(expiresInSeconds: 3600);
    _session = next;
    return AuthResponse(session: next);
  }

  @override
  Future<void> signOut() async {
    signOutCalls++;
    _session = null;
  }
}

SessionManager makeManager(
  FakeSessionPort port, {
  int maxAttempts = 5,
}) =>
    SessionManager(
      port,
      maxAttempts: maxAttempts,
      delayOverride: (_) => Duration.zero,
    );

void main() {
  group('SessionManager, expired token', () {
    test('expired token triggers a refresh', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -10),
      );
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      expect(port.refreshCalls, 1);
      await manager.dispose();
    });

    test('token expiring within 60 seconds triggers a refresh', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: 30),
      );
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      await manager.dispose();
    });

    test('token valid for hours does not refresh', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: 3600),
      );
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.valid);
      expect(port.refreshCalls, 0);
      await manager.dispose();
    });

    test('token expiring in exactly 61 seconds does not refresh', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: 61),
      );
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.valid);
      await manager.dispose();
    });

    test('no session returns noSession and never refreshes', () async {
      final port = FakeSessionPort();
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.noSession);
      expect(result.mustSignInAgain, isTrue);
      expect(port.refreshCalls, 0);
      await manager.dispose();
    });

    test('refresh returning no session is treated as transient failure',
        () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshedSession = null;
      final manager = SessionManager(
        _NoSessionRefreshPort(port),
        maxAttempts: 2,
        delayOverride: (_) => Duration.zero,
      );
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.transientFailure);
      expect(result.sessionUsable, isTrue);
      expect(port.signOutCalls, 0);
      await manager.dispose();
    });
  });

  group('SessionManager, refresh failure and retry', () {
    test('transient failure is retried until success', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.addAll([
        Exception('SocketException: Failed host lookup'),
        Exception('TimeoutException after 0:00:10'),
      ]);
      final manager = makeManager(port);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      expect(result.attempts, 3);
      expect(port.signOutCalls, 0);
      await manager.dispose();
    });

    test('persistent transient failure returns transientFailure, not logout',
        () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.addAll(
        List.filled(5, Exception('SocketException: network unreachable')),
      );
      final manager = makeManager(port, maxAttempts: 5);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.transientFailure);
      expect(result.attempts, 5);
      expect(result.sessionUsable, isTrue);
      expect(result.mustSignInAgain, isFalse);
      expect(port.signOutCalls, 0);
      expect(port.currentSession, isNotNull);
      await manager.dispose();
    });

    test('transient failure emits a visible session error', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.addAll(
        List.filled(5, Exception('SocketException: network unreachable')),
      );
      final manager = makeManager(port, maxAttempts: 2);
      final errors = <SessionError>[];
      manager.sessionErrors.listen(errors.add);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.transientFailure);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(errors, hasLength(1));
      expect(errors.first.kind, 'refreshFailed');
      expect(errors.first.isTransient, isTrue);
      expect(errors.first.message, isNotEmpty);
      await manager.dispose();
    });

    test('invalid refresh token ends the session with a visible error',
        () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.add(
        const AuthException(
          'Invalid Refresh Token: Refresh Token Not Found',
          statusCode: '401',
        ),
      );
      final manager = makeManager(port);
      final errors = <SessionError>[];
      manager.sessionErrors.listen(errors.add);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.invalidSession);
      expect(result.mustSignInAgain, isTrue);
      expect(result.attempts, 1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(errors, hasLength(1));
      expect(errors.first.kind, 'sessionExpired');
      expect(errors.first.isTransient, isFalse);
      // The manager itself never signs out, the UI decides.
      expect(port.signOutCalls, 0);
      await manager.dispose();
    });

    test('403 refresh failure is treated as invalid session', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.add(
        const AuthException('Forbidden', statusCode: '403'),
      );
      final manager = makeManager(port);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.invalidSession);
      await manager.dispose();
    });

    test('500 refresh failure is transient and retried', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.addAll([
        Exception('HTTP 500 Internal Server Error'),
        Exception('HTTP 503 Service Unavailable'),
      ]);
      final manager = makeManager(port);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      expect(result.attempts, 3);
      expect(port.signOutCalls, 0);
      await manager.dispose();
    });

    test('max attempts respected, no infinite retry', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.addAll(
        List.filled(20, Exception('SocketException: down')),
      );
      final manager = makeManager(port, maxAttempts: 3);
      final result = await manager.refreshWithRetry();
      expect(result.attempts, 3);
      expect(port.refreshCalls, 3);
      await manager.dispose();
    });
  });

  group('SessionManager, offline open', () {
    test('offline open with a valid session keeps working', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: 3600),
      );
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.valid);
      expect(result.sessionUsable, isTrue);
      await manager.dispose();
    });

    test('offline open with an expired token keeps the local session',
        () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -100),
      );
      port.refreshErrors.addAll(
        List.filled(5, Exception('SocketException: Failed host lookup')),
      );
      final manager = makeManager(port, maxAttempts: 3);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.transientFailure);
      expect(result.sessionUsable, isTrue);
      expect(port.currentSession, isNotNull);
      expect(port.signOutCalls, 0);
      await manager.dispose();
    });

    test('offline open with no session does not crash', () async {
      final port = FakeSessionPort();
      final manager = makeManager(port);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.noSession);
      await manager.dispose();
    });

    test('DNS failure on refresh is transient', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.add(Exception('Failed host lookup: example.com'));
      final manager = makeManager(port, maxAttempts: 2);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      await manager.dispose();
    });

    test('SSL handshake failure on refresh is transient', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: -5),
      );
      port.refreshErrors.add(
        Exception('HandshakeException: Connection terminated during handshake'),
      );
      final manager = makeManager(port, maxAttempts: 2);
      final result = await manager.refreshWithRetry();
      expect(result.outcome, SessionRefreshOutcome.refreshed);
      await manager.dispose();
    });
  });

  group('SessionManager, error classification', () {
    test('isInvalidSessionError detects invalid refresh token variants',
        () {
      expect(
        SessionManager.isInvalidSessionError(
          const AuthException('Invalid Refresh Token', statusCode: '401'),
        ),
        isTrue,
      );
      expect(
        SessionManager.isInvalidSessionError(
          Exception('refresh token not found'),
        ),
        isTrue,
      );
      expect(
        SessionManager.isInvalidSessionError(
          Exception('invalid_grant: refresh token expired'),
        ),
        isTrue,
      );
      expect(
        SessionManager.isInvalidSessionError(
          Exception('SocketException: down'),
        ),
        isFalse,
      );
      expect(
        SessionManager.isInvalidSessionError(Exception('HTTP 500')),
        isFalse,
      );
    });

    test('isTransientError detects network and server errors', () {
      for (final text in [
        'SocketException: Failed host lookup',
        'TimeoutException after 0:00:10',
        'HandshakeException: handshake error',
        'ClientException: Connection closed',
        'Network is unreachable',
        'Connection refused',
        'HTTP 500',
        'HTTP 502',
        'HTTP 503',
        'HTTP 504',
      ]) {
        expect(
          SessionManager.isTransientError(Exception(text)),
          isTrue,
          reason: text,
        );
      }
      expect(
        SessionManager.isTransientError(
          const AuthException('bad credentials', statusCode: '401'),
        ),
        isFalse,
      );
    });

    test('backoff delay grows with attempt and stays capped', () {
      final manager = SessionManager(
        FakeSessionPort(),
        baseDelay: const Duration(seconds: 1),
        maxDelay: const Duration(seconds: 30),
      );
      final d1 = manager.delayForAttempt(1);
      final d2 = manager.delayForAttempt(2);
      final d3 = manager.delayForAttempt(3);
      expect(d2.inMilliseconds, greaterThan(d1.inMilliseconds));
      expect(d3.inMilliseconds, greaterThan(d2.inMilliseconds));
      final d10 = manager.delayForAttempt(10);
      expect(d10.inMilliseconds, lessThanOrEqualTo(37500));
    });

    test('dispose is idempotent and stops further work', () async {
      final port = FakeSessionPort(
        session: fakeSession(expiresInSeconds: 3600),
      );
      final manager = makeManager(port);
      await manager.dispose();
      await manager.dispose();
      expect(manager.isDisposed, isTrue);
      final result = await manager.ensureSession();
      expect(result.outcome, SessionRefreshOutcome.transientFailure);
      expect(port.refreshCalls, 0);
    });
  });
}

/// Port wrapper whose refresh always returns a response with no
/// session, to test the no-session refresh path.
class _NoSessionRefreshPort implements SessionRefreshPort {
  _NoSessionRefreshPort(this._inner);

  final FakeSessionPort _inner;

  @override
  Session? get currentSession => _inner.currentSession;

  @override
  Future<AuthResponse> refreshSession([String? refreshToken]) async {
    _inner.refreshCalls++;
    return AuthResponse();
  }

  @override
  Future<void> signOut() => _inner.signOut();
}
