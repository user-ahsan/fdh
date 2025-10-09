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

  const supabaseUrl = 'https://wvyufvouxqhmzaakvaca.supabase.co';
  const supabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Ind2eXVmdm91eHFobXphYWt2YWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NTc5MjI5NDUsImV4cCI6MjA3MzQ5ODk0NX0.yQ15Eb1L-xy6lSLQbIfLhzDLn1xFwIvjshyR7mpNCio';

  _validateSupabaseKeyIsAnon(supabaseAnonKey);

  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);

  await ErrorHandlingService.initialize();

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
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLifecycleManager.dispose();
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
  bool _dbInitialized = false;
  bool _showContinueOffline = false;
  bool _isOfflineMode = false;
  bool _servicesInitialized = false;
  bool _showSplash = true;

  @override
  void initState() {
    super.initState();
    _initializeDatabase();
    _startAuthCheckTimer();
    _initializeDeferredServices();
    _startSplashTimer();
  }

  void _startSplashTimer() {
    Future.delayed(const Duration(milliseconds: 150), () {
      if (mounted) {
        setState(() {
          _showSplash = false;
        });
      }
    });
  }

  Future<void> _initializeDatabase() async {
    try {
      await AppDatabase.ensureInitialized();
      if (mounted) {
        setState(() {
          _dbInitialized = true;
        });
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Database initialization error: $e',
        exception: e,
        type: ErrorType.database,
        context: 'AuthWrapper._initializeDatabase',
      );
    }
  }

  void _initializeDeferredServices() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_servicesInitialized && mounted) {
        _servicesInitialized = true;

        final initFutures = <Future<void>>[];

        initFutures.add(
          SettingsService.initialize().catchError((e) {
            ErrorHandlingService.handleError(
              'Settings service initialization failed: $e',
              exception: e,
              type: ErrorType.application,
              context: 'AuthWrapper._initializeDeferredServices',
            );
          }),
        );

        UserActionLogger.init();

        initFutures.add(
          BackgroundSyncService.initialize().catchError((e) {
            ErrorHandlingService.handleError(
              'Background sync service initialization failed: $e',
              exception: e,
              type: ErrorType.application,
              context: 'AuthWrapper._initializeDeferredServices',
            );
          }),
        );

        initFutures.add(
          ConnectivityService.initialize().catchError((e) {
            ErrorHandlingService.handleError(
              'Connectivity service initialization failed: $e',
              exception: e,
              type: ErrorType.network,
              context: 'AuthWrapper._initializeDeferredServices',
            );
          }),
        );

        initFutures.add(
          ReminderNotificationService().initialize().catchError((e) {
            ErrorHandlingService.handleError(
              'Notification service initialization failed: $e',
              exception: e,
              type: ErrorType.application,
              context: 'AuthWrapper._initializeDeferredServices',
            );
          }),
        );

        await Future.wait(initFutures, eagerError: false);

        if (mounted) {
          final session = Supabase.instance.client.auth.currentSession;
          if (session != null && !_isOfflineMode) {
            AppInitializationService().initialize().catchError((e) {
              ErrorHandlingService.handleError(
                'App initialization failed: $e',
                exception: e,
                type: ErrorType.application,
                context: 'AuthWrapper._initializeDeferredServices',
              );
            });
          }
        }
      }
    });
  }

  void _startAuthCheckTimer() {
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted && !_hasInitialized && !_isOfflineMode) {
        setState(() {
          _showContinueOffline = true;
        });
      }
    });
  }

  void _continueOffline() {
    setState(() {
      _isOfflineMode = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final authState = ref.watch(authStateProvider);

    authState.whenData((authState) async {
      if (authState.session != null && !_hasInitialized && !_isOfflineMode) {
        _hasInitialized = true;
        if (mounted) {
          setState(() {});
        }
      } else if (authState.session == null && _hasInitialized) {
        _hasInitialized = false;
        if (mounted) {
          setState(() {});
        }
      }
    });

    if (_showSplash || !_dbInitialized) {
      return const SplashScreen(message: 'Initializing...');
    }

    if (isAuthenticated || _isOfflineMode) {
      return const TabbedHomeScreen();
    }

    if (authState.isLoading && !_showContinueOffline) {
      return const TabbedHomeScreen();
    }

    if (authState.isLoading && _showContinueOffline) {
      return Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Theme.of(context).colorScheme.surface,
                    Theme.of(context).colorScheme.surfaceContainerHighest,
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Checking authentication...',
                    style: TextStyle(fontSize: 16),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton.icon(
                    onPressed: _continueOffline,
                    icon: const Icon(Icons.offline_bolt),
                    label: const Text('Continue Offline'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 32,
                        vertical: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return const LoginScreen();
  }
}
