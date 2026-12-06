// Tests for OTP removal: the login screen is email and password only.
// No magic link button, no OTP helper, no signInWithOtp anywhere in the
// login screen or in AuthService. Password sign in and sign up stay.
import 'dart:io';

import 'package:fdh/features/orders/presentation/screens/auth/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _initTestSupabase() async {
  try {
    await Supabase.initialize(
      url: 'https://wvyufvouxqhmzaakvaca.supabase.co',
      anonKey: 'test-anon-key',
    );
  } catch (_) {
    // Already initialised by an earlier test in this process.
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _initTestSupabase();
  });

  group('OTP and magic link removal, source', () {
    test('login screen has no magic link or OTP reference', () {
      final source = File(
        'lib/features/orders/presentation/screens/auth/login_screen.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('Magic')));
      expect(source, isNot(contains('magic')));
      expect(source, isNot(contains('OTP')));
      expect(source, isNot(contains('Otp')));
      expect(source, isNot(contains('signInWithOtp')));
      expect(source, isNot(contains('Send Magic Link')));
    });

    test('AuthService has no magic link or OTP sign in', () {
      final source = File(
        'lib/shared/services/auth/auth_service.dart',
      ).readAsStringSync();
      expect(source, isNot(contains('signInWithMagicLink')));
      expect(source, isNot(contains('signInWithOtp')));
      expect(source, isNot(contains('magiclink_')));
      expect(source, isNot(contains('Magic link')));
      expect(source, isNot(contains('magic link')));
      // Password sign in and sign up stay.
      expect(source, contains('signInWithEmail'));
      expect(source, contains('signUpWithEmail'));
      expect(source, contains('signInWithPassword'));
    });
  });

  group('Login screen, email and password only', () {
    Widget app(Widget child) =>
        const ProviderScope(child: MaterialApp(home: LoginScreen()));

    testWidgets('shows Email, Password, Sign In, no magic link', (
      tester,
    ) async {
      await tester.pumpWidget(app(const LoginScreen()));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text("Don't have an account? Sign Up"), findsOneWidget);
      expect(find.text('Send Magic Link'), findsNothing);
      expect(find.text('Magic Link'), findsNothing);
      expect(find.text('OTP'), findsNothing);
      expect(find.text('DulhaHouse'), findsOneWidget);
      expect(find.text('Order Management System'), findsOneWidget);
    });

    testWidgets('sign up toggle still works, still no magic link', (
      tester,
    ) async {
      await tester.pumpWidget(app(const LoginScreen()));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text("Don't have an account? Sign Up"));
      await tester.pump();
      expect(find.text('Sign Up'), findsOneWidget);
      expect(find.text('Already have an account? Sign In'), findsOneWidget);
      expect(find.text('Send Magic Link'), findsNothing);
      await tester.tap(find.text('Already have an account? Sign In'));
      await tester.pump();
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Send Magic Link'), findsNothing);
    });

    testWidgets('empty sign in shows the fill in fields error', (
      tester,
    ) async {
      await tester.pumpWidget(app(const LoginScreen()));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.text('Sign In'));
      await tester.pump();
      expect(find.text('Please fill in all fields'), findsOneWidget);
      expect(find.text('Send Magic Link'), findsNothing);
    });
  });
}
