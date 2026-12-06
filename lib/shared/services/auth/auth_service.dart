import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/detailed_logger.dart';
import '../validation/input_validation_service.dart';
import 'session_manager.dart';

export 'session_manager.dart'
    show SessionError, SessionEnsureResult, SessionRefreshOutcome;

/// AuthService owns sign in, sign up and explicit sign out.
///
/// Session lifetime is handled by [SessionManager]:
/// - The session is refreshed on app start with retries.
/// - A transient refresh failure never signs the user out and never
///   clears the local session, so offline use keeps working.
/// - Only a confirmed invalid refresh token ends the session, and a
///   visible [SessionError] is emitted first so the logout is never
///   silent. [signOut] is only ever called from an explicit user
///   action (a logout button), never from an error path.
class AuthService {
  AuthService(this._supabase)
      : _sessionManager = SessionManager(
          SupabaseSessionRefreshPort(_supabase),
        );

  final SupabaseClient _supabase;
  final SessionManager _sessionManager;

  // Simple rate limiting - in production, this should be in Redis/database
  static final Map<String, _RateLimitEntry> _rateLimitCache = {};
  static const int _maxAttempts = 5;
  static const Duration _rateLimitWindow = Duration(minutes: 15);

  // Rate limiting helper class
  static void _recordFailedAttempt(String key) {
    final now = DateTime.now();
    final entry = _rateLimitCache[key] ?? _RateLimitEntry(0, now);

    // Reset counter if window has passed
    if (now.difference(entry.firstAttempt) > _rateLimitWindow) {
      entry.attempts = 0;
      entry.firstAttempt = now;
    }

    entry.attempts++;
    _rateLimitCache[key] = entry;
  }

  static bool _isRateLimited(String key) {
    final entry = _rateLimitCache[key];
    if (entry == null) return false;

    final now = DateTime.now();

    // Reset if window has passed
    if (now.difference(entry.firstAttempt) > _rateLimitWindow) {
      _rateLimitCache.remove(key);
      return false;
    }

    return entry.attempts >= _maxAttempts;
  }

  static void _recordSuccessfulAttempt(String key) {
    // Clear rate limit on successful auth
    _rateLimitCache.remove(key);
  }

  User? get currentUser => _supabase.auth.currentUser;

  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;

  /// Visible session problems. The UI listens to this and shows a
  /// SnackBar or dialog. Sessions never expire silently.
  Stream<SessionError> get sessionErrors => _sessionManager.sessionErrors;

  /// Ensures a usable session at app start. Refreshes an expiring
  /// token with retries. A transient failure keeps the local session
  /// usable offline and never signs the user out.
  Future<SessionEnsureResult> ensureSessionOnStartup() =>
      _sessionManager.ensureSession();

  /// Refreshes the session with exponential backoff retries.
  Future<SessionEnsureResult> refreshSessionWithRetry() =>
      _sessionManager.refreshWithRetry();

  SessionManager get sessionManager => _sessionManager;

  Future<void> dispose() => _sessionManager.dispose();

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      // Validate inputs before sending to Supabase
      final validatedEmail = InputValidationService.validateEmail(email);
      final validatedPassword = InputValidationService.validatePassword(
        password,
      );

      // Check rate limiting for this email
      if (_isRateLimited(validatedEmail)) {
        throw const AuthException(
          'Too many failed attempts. Please wait 15 minutes before trying again.',
        );
      }

      final response = await _supabase.auth.signInWithPassword(
        email: validatedEmail,
        password: validatedPassword,
      );

      // Clear rate limit on successful authentication
      _recordSuccessfulAttempt(validatedEmail);

      return response;
    } catch (e) {
      // Record failed attempt for rate limiting
      if (e.toString().contains('Invalid login credentials')) {
        _recordFailedAttempt(email);
      }

      // Log error but don't expose details to caller
      DetailedLogger.error('Authentication failed', exception: e);
      throw AuthException(_getUserFriendlyErrorMessage(e.toString()));
    }
  }

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      // Validate inputs before sending to Supabase
      final validatedEmail = InputValidationService.validateEmail(email);
      final validatedPassword = InputValidationService.validatePassword(
        password,
      );

      // Check rate limiting for this email (same limits for sign up)
      if (_isRateLimited('signup_$validatedEmail')) {
        throw const AuthException(
          'Too many signup attempts. Please wait 15 minutes before trying again.',
        );
      }

      final response = await _supabase.auth.signUp(
        email: validatedEmail,
        password: validatedPassword,
      );

      return response;
    } catch (e) {
      // Record failed attempt for rate limiting
      if (e.toString().contains('Invalid') ||
          e.toString().contains('already registered')) {
        _recordFailedAttempt('signup_$email');
      }

      // Log error but don't expose details to caller
      DetailedLogger.error('Sign up failed', exception: e);
      throw AuthException(_getUserFriendlyErrorMessage(e.toString()));
    }
  }

  Future<void> signOut() async {
    try {
      // Sign out from Supabase
      await _supabase.auth.signOut();

      // Ensure session is completely cleared
      final session = _supabase.auth.currentSession;
      if (session != null) {
        // Force sign out if session still exists
        await _supabase.auth.signOut();
      }
    } catch (e) {
      throw const AuthException('Failed to sign out');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      // Validate email before sending reset link
      final validatedEmail = InputValidationService.validateEmail(email);

      await _supabase.auth.resetPasswordForEmail(
        validatedEmail,
        redirectTo: 'io.supabase.fdh://reset-password/',
      );
    } catch (e) {
      // Log error but don't expose details to caller
      DetailedLogger.error('Password reset failed', exception: e);
      throw AuthException(_getUserFriendlyErrorMessage(e.toString()));
    }
  }

  bool get isSignedIn => currentUser != null;

  String? get userId => currentUser?.id;

  String? get userEmail => currentUser?.email;

  String _getUserFriendlyErrorMessage(String error) {
    // Convert technical error messages to user-friendly ones
    if (error.contains('Invalid login credentials')) {
      return 'Invalid email or password. Please check and try again.';
    }
    if (error.contains('Email not confirmed')) {
      return 'Please check your email and click the confirmation link.';
    }
    if (error.contains('Too many requests')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (error.contains('Signup is disabled')) {
      return 'Account registration is currently disabled.';
    }
    if (error.contains('Password should be at least')) {
      return 'Password must be at least 6 characters long.';
    }
    if (error.contains('Invalid email')) {
      return 'Please enter a valid email address.';
    }
    if (error.contains('Email rate limit exceeded')) {
      return 'Too many emails sent. Please wait before trying again.';
    }
    if (error.contains('User already registered')) {
      return 'An account with this email already exists.';
    }
    // Return a generic message for unknown errors
    return 'An error occurred. Please try again.';
  }
}

class _RateLimitEntry {

  _RateLimitEntry(this.attempts, this.firstAttempt);
  int attempts;
  DateTime firstAttempt;
}

class AuthException implements Exception {
  const AuthException(this.message);
  final String message;

  @override
  String toString() => 'AuthException: $message';
}
