import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'features/orders/presentation/screens/auth/login_screen.dart';
import 'features/orders/presentation/screens/orders/tabbed_home_screen.dart';
import 'shared/widgets/cross_platform_error_boundary.dart';
import 'shared/widgets/cross_platform_connectivity_widget.dart';
import 'shared/providers/providers.dart';
import 'features/sync/data/background_sync_service.dart';
import 'shared/services/core/connectivity_service.dart';
import 'shared/services/core/error_handling_service.dart';
import 'shared/services/core/app_initialization_service.dart';
import 'shared/services/core/settings_service.dart';
import 'features/orders/data/db/app_database.dart';
import 'shared/services/core/user_action_logger.dart';
import 'shared/widgets/splash_screen.dart';
import 'shared/services/notifications/reminder_notification_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Initialize Supabase
  print('🚀 [MAIN] Initializing Supabase...');
  const supabaseUrl = 'https://wvyufvouxqhmzaakvaca.supabase.co';
  const supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Ind2eXVmdm91eHFobXphYWt2YWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc5MjI5NDUsImV4cCI6MjA3MzQ5ODk0NX0.yQ15Eb1L-xy6lSLQbIfLhzDLn1xFwIvjshyR7mpNCio';

  _validateSupabaseKeyIsAnon(supabaseAnonKey);

  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);

  print('✅ [MAIN] Supabase initialized successfully');

  // Initialize background sync
  await BackgroundSyncService.initialize();

  // Initialize connectivity monitoring
  await ConnectivityService.initialize();

  // Initialize error handling
  await ErrorHandlingService.initialize();

  // Global user action logger (pointer + navigation)
  UserActionLogger.init();

  // Initialize settings service
  await SettingsService.initialize();

  // Initialize notification service
  print('🔔 [MAIN] Initializing notification service...');
  try {
    await ReminderNotificationService().initialize();
    print('✅ [MAIN] Notification service initialized');
  } catch (e) {
    print('⚠️ [MAIN] Notification service initialization failed: $e');
  }

  // Avoid heavy work before first frame; AuthWrapper will initialize app data
  print(
    '🔍 [MAIN] Skipping pre-frame app initialization (handled in AuthWrapper)',
  );

  runApp(const ProviderScope(child: DulhaHouseApp()));
}

class DulhaHouseApp extends ConsumerStatefulWidget {
  const DulhaHouseApp({Key? key}) : super(key: key);

  @override
  ConsumerState<DulhaHouseApp> createState() => _DulhaHouseAppState();
}

/// Validate Supabase key role is 'anon' to avoid accidental service-role exposure in client apps.
/// Supabase JWT payload contains a 'role' claim. We decode header.payload (base64url) safely.
void _validateSupabaseKeyIsAnon(String key) {
  try {
    final parts = key.split('.');
    if (parts.length < 2) return; // Not a JWT-like string; skip
    String normalize(String s) {
      return base64.normalize(s.replaceAll('-', '+').replaceAll('_', '/'));
    }

    final payloadJson = utf8.decode(base64.decode(normalize(parts[1])));
    final roleMatch = RegExp('"role"\s*:\s*"([^"]+)"').firstMatch(payloadJson);
    final role = roleMatch?.group(1);
    if (role != null && role.toLowerCase() != 'anon') {
      ErrorHandlingService.handleError(
        'Supabase key role is not anon',
        type: ErrorType.authentication,
        context: 'main._validateSupabaseKeyIsAnon',
        metadata: {'role': role},
      );
    }
  } catch (e) {
    // Do not crash; just log
    ErrorHandlingService.handleError(
      'Failed to validate Supabase key role: $e',
      type: ErrorType.authentication,
      context: 'main._validateSupabaseKeyIsAnon',
    );
  }
}

class _DulhaHouseAppState extends ConsumerState<DulhaHouseApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    // Initialize app lifecycle management
    AppLifecycleManager.initialize();
    ConnectivityManager.initialize();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLifecycleManager.dispose();
    ConnectivityManager.dispose();
    ConnectivityService.dispose();
    ErrorHandlingService.dispose();
    // Close database connection
    AppDatabase.instance.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLifecycleManager.handleAppLifecycleState(state);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: CrossPlatformConnectivityWidget(
        child: Consumer(
          builder: (context, ref, child) {
            final theme = ref.watch(themeProvider);
            return MaterialApp(
              title: 'DulhaHouse Order Management',
              theme: theme,
              home: const CrossPlatformErrorBoundary(child: AuthWrapper()),
              debugShowCheckedModeBanner: false,
              navigatorObservers: [LoggingNavigatorObserver()],
            );
          },
        ),
      ),
    );
  }
}

class AuthWrapper extends ConsumerStatefulWidget {
  const AuthWrapper({Key? key}) : super(key: key);

  @override
  ConsumerState<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends ConsumerState<AuthWrapper> {
  bool _hasInitialized = false;

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final authState = ref.watch(authStateProvider);

    // Initialize app data when user becomes authenticated (only if not already initialized)
    authState.whenData((authState) async {
      print('🔄 [AUTH_WRAPPER] Auth state changed');
      print('📊 [AUTH_WRAPPER] Session exists: ${authState.session != null}');
      print('🔧 [AUTH_WRAPPER] Already initialized: $_hasInitialized');

      if (authState.session != null && !_hasInitialized) {
        print('✅ [AUTH_WRAPPER] User authenticated, initializing app data...');
        _hasInitialized = true;
        // User is authenticated, initialize app data
        try {
          await AppInitializationService().initialize();
          print('✅ [AUTH_WRAPPER] App data initialization completed');
        } catch (e) {
          // Log error but don't crash the app
          print('❌ [AUTH_WRAPPER] App initialization error: $e');
        }
      } else if (authState.session == null && _hasInitialized) {
        // User logged out, reset initialization flag
        print(
          '🚪 [AUTH_WRAPPER] User logged out, resetting initialization flag',
        );
        _hasInitialized = false;
      } else if (authState.session != null && _hasInitialized) {
        print('ℹ️ [AUTH_WRAPPER] User already authenticated and initialized');
      } else {
        print('ℹ️ [AUTH_WRAPPER] User not authenticated');
      }
    });

    // Show loading while checking authentication
    if (authState.isLoading) {
      return const SplashScreen();
    }

    return isAuthenticated ? const TabbedHomeScreen() : const LoginScreen();
  }
}
