import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/detailed_logger.dart';

class AuthService {
  final SupabaseClient _supabase;

  AuthService(this._supabase);

  User? get currentUser => _supabase.auth.currentUser;

  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;

  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    DetailedLogger.methodEntry('signInWithEmail', params: {'email': email});

    try {
      DetailedLogger.auth('Attempting to sign in with email: $email');
      final response = await _supabase.auth.signInWithPassword(
        email: email,
        password: password,
      );

      DetailedLogger.success('Sign in successful');
      DetailedLogger.auth('User ID: ${response.user?.id}');
      DetailedLogger.auth('User Email: ${response.user?.email}');
      DetailedLogger.auth('Session expires at: ${response.session?.expiresAt}');

      DetailedLogger.methodExit(
        'signInWithEmail',
        result: {
          'user_id': response.user?.id,
          'email': response.user?.email,
          'session_expires': response.session?.expiresAt,
        },
      );

      return response;
    } catch (e) {
      DetailedLogger.error('Sign in failed: $e', exception: e);
      DetailedLogger.methodExit(
        'signInWithEmail',
        result: {'error': e.toString()},
      );
      throw AuthException('Failed to sign in: ${e.toString()}');
    }
  }

  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      return await _supabase.auth.signUp(email: email, password: password);
    } catch (e) {
      throw AuthException('Failed to sign up: ${e.toString()}');
    }
  }

  Future<void> signInWithMagicLink(String email) async {
    try {
      await _supabase.auth.signInWithOtp(
        email: email,
        emailRedirectTo: 'io.supabase.fdh://login-callback/',
      );
    } catch (e) {
      throw AuthException('Failed to send magic link: ${e.toString()}');
    }
  }

  Future<void> signOut() async {
    try {
      print('🚪 [AUTH] Attempting to sign out...');
      // Sign out from Supabase
      await _supabase.auth.signOut();
      print('✅ [AUTH] First sign out completed');

      // Ensure session is completely cleared
      final session = _supabase.auth.currentSession;
      print(
        '🔍 [AUTH] Session after first sign out: ${session != null ? 'EXISTS' : 'NULL'}',
      );
      if (session != null) {
        print('🔄 [AUTH] Forcing second sign out...');
        // Force sign out if session still exists
        await _supabase.auth.signOut();
        print('✅ [AUTH] Second sign out completed');
      }

      final finalSession = _supabase.auth.currentSession;
      print(
        '🔍 [AUTH] Final session status: ${finalSession != null ? 'EXISTS' : 'NULL'}',
      );
      print('✅ [AUTH] Sign out process completed');
    } catch (e) {
      print('❌ [AUTH] Sign out failed: $e');
      throw AuthException('Failed to sign out: ${e.toString()}');
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      await _supabase.auth.resetPasswordForEmail(
        email,
        redirectTo: 'io.supabase.fdh://reset-password/',
      );
    } catch (e) {
      throw AuthException('Failed to send password reset: ${e.toString()}');
    }
  }

  bool get isSignedIn => currentUser != null;

  String? get userId => currentUser?.id;

  String? get userEmail => currentUser?.email;
}

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);

  @override
  String toString() => 'AuthException: $message';
}
