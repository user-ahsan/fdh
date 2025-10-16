import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'features/orders/presentation/screens/auth/login_screen.dart';
import 'features/orders/presentation/screens/orders/tabbed_home_screen.dart';
import 'features/orders/presentation/screens/tools/tools_screen.dart';
import 'shared/widgets/cross_platform_error_boundary.dart';
import 'shared/widgets/cross_platform_connectivity_widget.dart';
import 'shared/providers/providers.dart';
import 'features/sync/data/background_sync_service.dart';
import 'shared/services/core/connectivity_service.dart';
import 'shared/services/core/error_handling_service.dart';
import 'shared/services/core/app_initialization_service.dart';
import 'shared/services/core/settings_service.dart';
import 'shared/services/core/performance_logger.dart';
import 'features/orders/data/db/app_database.dart';
import 'shared/services/core/user_action_logger.dart';
import 'shared/widgets/splash_screen.dart';
import 'shared/services/notifications/reminder_notification_service.dart';
import 'shared/services/notifications/notification_providers.dart';
import 'shared/providers/network_operations_provider.dart';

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

    // Track total app startup time
    PerformanceLogger.startTiming('App.totalStartup');

    // Initialize app lifecycle management
    AppLifecycleManager.initialize();

    // Start memory monitoring for better performance tracking
    PerformanceLogger.startMemoryMonitoring();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppLifecycleManager.dispose();
    ConnectivityService.dispose();
    ErrorHandlingService.dispose();

    // Stop memory monitoring
    PerformanceLogger.stopMemoryMonitoring();

    try {
      final realtimeService = ref.read(realtimeSyncServiceProvider);
      realtimeService.dispose();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to dispose realtime service: $e',
        exception: e,
        type: ErrorType.application,
        context: '_DulhaHouseAppState.dispose',
      );
    }

    AppDatabase.instance.close();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLifecycleManager.handleAppLifecycleState(state);
  }

  @override
  Widget build(BuildContext context) {
    return Consumer(
      builder: (context, ref, child) {
        final theme = ref.watch(themeProvider);
        return MaterialApp(
          title: 'DulhaHouse Order Management',
          theme: theme,
          home: const CrossPlatformConnectivityWidget(
            child: CrossPlatformErrorBoundary(child: AuthWrapper()),
          ),
          debugShowCheckedModeBanner: false,
          navigatorObservers: [LoggingNavigatorObserver()],
        );
      },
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
  bool _dbInitializing = false;
  bool _showContinueOffline = false;
  bool _isOfflineMode = false;
  bool _servicesInitialized = false;
  bool _showSplash = true;
  StreamSubscription<SettingsChangeEvent>? _settingsDownloadSubscription;

  @override
  void initState() {
    super.initState();
    PerformanceLogger.startTiming('UI.initState');

    // Minimize work in post-frame callback - only critical initialization
    WidgetsBinding.instance.addPostFrameCallback((_) {
      PerformanceLogger.endTiming('UI.initState');
      PerformanceLogger.startTiming('UI.firstFrameRender');

      // Critical only: database and splash
      _initializeDatabase();
      _startSplashTimer();

      // Everything else deferred using proper frame scheduling
      SchedulerBinding.instance.addPostFrameCallback((_) {
        PerformanceLogger.endTiming('UI.firstFrameRender');
        _startAuthCheckTimer();
        _initializeDeferredServices();
      });
    });
  }

  void _startSplashTimer() {
    // Increased from 300ms to 500ms to ensure smooth first render
    Future.delayed(const Duration(milliseconds: 500), () {
      if (mounted) {
        PerformanceLogger.startTiming('UI.splashDismiss');
        setState(() {
          _showSplash = false;
        });
        PerformanceLogger.endTiming('UI.splashDismiss');
      }
    });
  }

  Future<void> _initializeDatabase() async {
    if (_dbInitializing || _dbInitialized) {
      PerformanceLogger.logMemoryUsage(
        context: 'DB init skipped (already done)',
      );
      return;
    }

    _dbInitializing = true;

    // Run database initialization in microtask to avoid blocking UI
    try {
      PerformanceLogger.startTiming('UI.databaseInit');
      await Future.microtask(() => AppDatabase.ensureInitialized());
      PerformanceLogger.endTiming('UI.databaseInit');
      if (mounted) {
        setState(() {
          _dbInitialized = true;
        });
      }
    } catch (e) {
      PerformanceLogger.endTiming('UI.databaseInit', context: 'failed');
      ErrorHandlingService.handleError(
        'Database initialization error: $e',
        exception: e,
        type: ErrorType.database,
        context: 'AuthWrapper._initializeDatabase',
      );
    } finally {
      _dbInitializing = false;
    }
  }

  void _initializeDeferredServices() {
    // Use proper frame scheduling instead of microtask
    SchedulerBinding.instance.addPostFrameCallback((_) {
      // Allow UI to stabilize (wait 2 frames)
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!_servicesInitialized && mounted) {
          _servicesInitialized = true;
          _initializeCriticalServices();
        }
      });
    });
  }

  Future<void> _initializeCriticalServices() async {
    PerformanceLogger.startTiming('Services.initialization');

    // Stage 1: Critical services in parallel (Settings, Connectivity, NetworkProcessor)
    final criticalFutures = <Future<void>>[];

    // Initialize user action logger synchronously (lightweight)
    PerformanceLogger.startTiming('Services.userActionLogger');
    UserActionLogger.init();
    PerformanceLogger.endTiming('Services.userActionLogger');

    // Run all critical services in parallel
    criticalFutures.add(
      Future.microtask(() async {
        PerformanceLogger.startTiming('Services.settings');
        await SettingsService.initialize();
        PerformanceLogger.endTiming('Services.settings');
      }).catchError((e) {
        PerformanceLogger.endTiming('Services.settings', context: 'failed');
        ErrorHandlingService.handleError(
          'Settings service initialization failed: $e',
          exception: e,
          type: ErrorType.application,
          context: 'AuthWrapper._initializeCriticalServices',
        );
      }),
    );

    criticalFutures.add(
      Future.microtask(() async {
        PerformanceLogger.startTiming('Services.connectivity');
        await ConnectivityService.initialize();
        PerformanceLogger.endTiming('Services.connectivity');
      }).catchError((e) {
        PerformanceLogger.endTiming('Services.connectivity', context: 'failed');
        ErrorHandlingService.handleError(
          'Connectivity service initialization failed: $e',
          exception: e,
          type: ErrorType.network,
          context: 'AuthWrapper._initializeCriticalServices',
        );
      }),
    );

    criticalFutures.add(
      Future.microtask(() async {
        PerformanceLogger.startTiming('Services.networkProcessor');
        final processor = ref.read(networkProcessorProvider);
        processor.start();
        PerformanceLogger.endTiming('Services.networkProcessor');
      }).catchError((e) {
        PerformanceLogger.endTiming(
          'Services.networkProcessor',
          context: 'failed',
        );
        ErrorHandlingService.handleError(
          'Network operation processor initialization failed: $e',
          exception: e,
          type: ErrorType.network,
          context: 'AuthWrapper._initializeCriticalServices',
        );
      }),
    );

    // Wait for critical services to complete
    await Future.wait(criticalFutures, eagerError: false);
    PerformanceLogger.endTiming('Services.initialization');

    // End total startup tracking - app is now interactive
    PerformanceLogger.endTiming('App.totalStartup');

    // Stage 2: Background services - defer 5s to ensure UI is fully rendered
    if (mounted) {
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null && !_isOfflineMode) {
        PerformanceLogger.logMemoryUsage(
          context: 'Before background data sync',
        );

        // Defer background services initialization by 5 seconds
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted) {
            // Mark startup phase as complete to enable background sync
            BackgroundSyncService.markStartupComplete();
            _initializeBackgroundServices();
          }
        });

        // Defer data sync by 5 seconds to let UI stabilize
        Future.delayed(const Duration(seconds: 5), () {
          if (mounted) {
            // Listen for settings file downloads and notify user
            _settingsDownloadSubscription = SettingsService.settingsChanges
                .where(
                  (event) =>
                      event.key == 'business_logo' ||
                      event.key == 'pdf_header_path',
                )
                .listen((event) {
                  if (mounted && context.mounted) {
                    final displayName = event.key == 'business_logo'
                        ? 'Business Logo'
                        : 'Header Image';

                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$displayName synced from cloud'),
                        backgroundColor: Colors.green,
                        duration: const Duration(seconds: 3),
                        action: SnackBarAction(
                          label: 'View',
                          textColor: Colors.white,
                          onPressed: () {
                            // Navigate to Tools screen
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => const ToolsScreen(),
                              ),
                            );
                          },
                        ),
                      ),
                    );
                  }
                });

            AppInitializationService().initialize(ref).catchError((e) {
              ErrorHandlingService.handleError(
                'App initialization failed: $e',
                exception: e,
                type: ErrorType.application,
                context: 'AuthWrapper._initializeCriticalServices',
              );
            });
          }
        });
      }
    }
  }

  // Stage 3: Background services initialized after critical services
  void _initializeBackgroundServices() {
    // Run background services in parallel, in microtasks to avoid blocking
    Future.microtask(() async {
      if (!mounted) return;

      final backgroundFutures = <Future<void>>[];

      // BackgroundSync - deferred initialization
      backgroundFutures.add(
        Future.microtask(() async {
          PerformanceLogger.startTiming('Services.backgroundSync');
          await BackgroundSyncService.initialize();
          PerformanceLogger.endTiming('Services.backgroundSync');
        }).catchError((e) {
          PerformanceLogger.endTiming(
            'Services.backgroundSync',
            context: 'failed',
          );
          ErrorHandlingService.handleError(
            'Background sync service initialization failed: $e',
            exception: e,
            type: ErrorType.application,
            context: 'AuthWrapper._initializeBackgroundServices',
          );
        }),
      );

      // Notifications - deferred initialization
      backgroundFutures.add(
        Future.microtask(() async {
          PerformanceLogger.startTiming('Services.notifications');
          final notificationService = ReminderNotificationService();
          await notificationService.initialize();

          final notificationLogsDao = ref.read(notificationLogsDaoProvider);

          notificationService.logNotificationCallback =
              ({
                required String orderId,
                required int notificationId,
                required String title,
                required String body,
                required DateTime scheduledAt,
              }) async {
                try {
                  await notificationLogsDao.createLog(
                    orderId: orderId,
                    notificationId: notificationId,
                    title: title,
                    body: body,
                    scheduledAt: scheduledAt,
                  );
                } catch (e) {
                  ErrorHandlingService.handleError(
                    'Failed to log notification: $e',
                    exception: e,
                    type: ErrorType.database,
                    context:
                        'AuthWrapper._initializeBackgroundServices.logNotification',
                  );
                }
              };

          notificationService.notificationTapCallback = (String orderId) {
            // Navigation will be handled by the NotificationsScreen
          };

          PerformanceLogger.endTiming('Services.notifications');
        }).catchError((e) {
          PerformanceLogger.endTiming(
            'Services.notifications',
            context: 'failed',
          );
          ErrorHandlingService.handleError(
            'Notification service initialization failed: $e',
            exception: e,
            type: ErrorType.application,
            context: 'AuthWrapper._initializeBackgroundServices',
          );
        }),
      );

      // Run background services in parallel
      await Future.wait(backgroundFutures, eagerError: false);

      // Initialize realtime and integrity services after background services
      if (mounted) {
        _initializeRealtimeAndIntegrityServices();
      }
    });
  }

  void _initializeRealtimeAndIntegrityServices() {
    // Run in parallel using microtasks for non-blocking execution
    Future.microtask(() async {
      if (!mounted) return;

      final futures = <Future<void>>[];

      // Realtime sync initialization
      futures.add(
        Future.microtask(() async {
          try {
            PerformanceLogger.startTiming('Services.realtimeSync');
            final realtimeService = ref.read(realtimeSyncServiceProvider);
            await realtimeService.initialize();
            PerformanceLogger.endTiming('Services.realtimeSync');
          } catch (e) {
            PerformanceLogger.endTiming(
              'Services.realtimeSync',
              context: 'failed',
            );
            ErrorHandlingService.handleError(
              'Realtime sync service initialization failed: $e',
              exception: e,
              type: ErrorType.sync,
              context: 'AuthWrapper._initializeRealtimeAndIntegrityServices',
            );
          }
        }),
      );

      // Database integrity check - defer to daily check (30s delay)
      Future.delayed(const Duration(seconds: 30), () {
        if (mounted) {
          _checkDatabaseIntegrityIfNeeded();
        }
      });

      // Run realtime service
      await Future.wait(futures, eagerError: false);
    }).catchError((e) {
      ErrorHandlingService.handleError(
        'Critical services initialization failed: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AuthWrapper._initializeRealtimeAndIntegrityServices',
      );
    });
  }

  // Check database integrity only once per day
  Future<void> _checkDatabaseIntegrityIfNeeded() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastCheck = prefs.getInt('last_integrity_check');
      final now = DateTime.now().millisecondsSinceEpoch;

      // Only check once per day (86400000ms = 24 hours)
      if (lastCheck == null || now - lastCheck > 86400000) {
        PerformanceLogger.startTiming('Services.databaseIntegrity');
        final integrityService = ref.read(databaseIntegrityServiceProvider);
        final result = await integrityService.checkIntegrity();
        PerformanceLogger.endTiming('Services.databaseIntegrity');

        await prefs.setInt('last_integrity_check', now);

        if (!result.isHealthy && result.issues.isNotEmpty) {
          ErrorHandlingService.handleError(
            'Database integrity issues detected: ${result.issues.join(', ')}',
            type: ErrorType.database,
            context: 'AuthWrapper._checkDatabaseIntegrityIfNeeded',
          );

          final repairResult = await integrityService.repairDatabase();
          if (repairResult.success) {
            ErrorHandlingService.handleError(
              'Database repaired successfully: ${repairResult.repairs.join(', ')}',
              type: ErrorType.database,
              context: 'AuthWrapper._checkDatabaseIntegrityIfNeeded.repair',
            );
          }
        }
      }
    } catch (e) {
      PerformanceLogger.endTiming(
        'Services.databaseIntegrity',
        context: 'failed',
      );
      ErrorHandlingService.handleError(
        'Database integrity check failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'AuthWrapper._checkDatabaseIntegrityIfNeeded',
      );
    }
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
  void dispose() {
    _settingsDownloadSubscription?.cancel();
    super.dispose();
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
