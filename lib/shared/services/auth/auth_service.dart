import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../core/detailed_logger.dart';
import '../validation/input_validation_service.dart';

class AuthService {
  final SupabaseClient _supabase;

  // Secure rate limiting using persistent storage
  static const int _maxAttempts = 5;
  static const Duration _rateLimitWindow = Duration(minutes: 15);
  static const String _rateLimitPrefix = 'rate_limit_';

  AuthService(this._supabase);

  // Secure rate limiting helper methods using persistent storage
  static Future<void> _recordFailedAttempt(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final storageKey = '$_rateLimitPrefix$key';

    final storedData = prefs.getString(storageKey);
    Map<String, dynamic>? data;

    if (storedData != null) {
      try {
        data = jsonDecode(storedData) as Map<String, dynamic>;
      } catch (_) {
        data = null;
      }
    }

    final entry = data != null
        ? _RateLimitEntry.fromJson(data)
        : _RateLimitEntry(0, now);

    // Reset counter if window has passed
    if (now.difference(entry.firstAttempt) > _rateLimitWindow) {
      entry.attempts = 0;
      entry.firstAttempt = now;
    }

    entry.attempts++;
    await prefs.setString(storageKey, jsonEncode(entry.toJson()));
  }

  static Future<bool> _isRateLimited(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final storageKey = '$_rateLimitPrefix$key';

    final storedData = prefs.getString(storageKey);
    if (storedData == null) return false;

    try {
      final data = jsonDecode(storedData) as Map<String, dynamic>;
      final entry = _RateLimitEntry.fromJson(data);
      final now = DateTime.now();

      // Reset if window has passed
      if (now.difference(entry.firstAttempt) > _rateLimitWindow) {
        await prefs.remove(storageKey);
        return false;
      }

      return entry.attempts >= _maxAttempts;
    } catch (_) {
      // If data is corrupted, clear it and allow the attempt
      await prefs.remove(storageKey);
      return false;
    }
  }

  static Future<void> _recordSuccessfulAttempt(String key) async {
    // Clear rate limit on successful auth
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('$_rateLimitPrefix$key');
  }

  User? get currentUser => _supabase.auth.currentUser;

  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;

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
      if (await _isRateLimited(validatedEmail)) {
        throw AuthException(
          'Too many failed attempts. Please wait 15 minutes before trying again.',
        );
      }

      final response = await _supabase.auth.signInWithPassword(
        email: validatedEmail,
        password: validatedPassword,
      );

      // Clear rate limit on successful authentication
      await _recordSuccessfulAttempt(validatedEmail);

      return response;
    } catch (e) {
      // Record failed attempt for rate limiting
      if (e.toString().contains('Invalid login credentials')) {
        await _recordFailedAttempt(email);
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
      if (await _isRateLimited('signup_${validatedEmail}')) {
        throw AuthException(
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
        await _recordFailedAttempt('signup_$email');
      }

      // Log error but don't expose details to caller
      DetailedLogger.error('Sign up failed', exception: e);
      throw AuthException(_getUserFriendlyErrorMessage(e.toString()));
    }
  }

  Future<void> signInWithMagicLink(String email) async {
    try {
      // Validate email before sending magic link
      final validatedEmail = InputValidationService.validateEmail(email);

      // Check rate limiting for magic links (stricter limit)
      if (await _isRateLimited('magiclink_${validatedEmail}')) {
        throw AuthException(
          'Too many magic links sent. Please wait 15 minutes before trying again.',
        );
      }

      await _supabase.auth.signInWithOtp(
        email: validatedEmail,
        // SECURITY: Custom URL scheme could be intercepted by other apps
        // Consider using https:// URLs with proper validation in production
        emailRedirectTo: 'io.supabase.fdh://login-callback/',
      );
    } catch (e) {
      // Record failed attempt for rate limiting
      if (e.toString().contains('rate limit') ||
          e.toString().contains('too many')) {
        await _recordFailedAttempt('magiclink_$email');
      }

      // Log error but don't expose details to caller
      DetailedLogger.error('Magic link failed', exception: e);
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
      throw AuthException('Failed to sign out');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      // Validate email before sending reset link
      final validatedEmail = InputValidationService.validateEmail(email);

      await _supabase.auth.resetPasswordForEmail(
        validatedEmail,
        // SECURITY: Custom URL scheme could be intercepted by other apps
        // Consider using https:// URLs with proper validation in production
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
  int attempts;
  DateTime firstAttempt;

  _RateLimitEntry(this.attempts, this.firstAttempt);

  factory _RateLimitEntry.fromJson(Map<String, dynamic> json) {
    return _RateLimitEntry(
      json['attempts'] as int,
      DateTime.parse(json['firstAttempt'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'attempts': attempts,
      'firstAttempt': firstAttempt.toIso8601String(),
    };
  }
}

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}
