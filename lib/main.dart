import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:sentry_flutter/sentry_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features/orders/data/db/app_database.dart';
import 'features/orders/presentation/screens/auth/login_screen.dart';
import 'features/orders/presentation/screens/orders/tabbed_home_screen.dart';
import 'features/orders/presentation/screens/tools/tools_screen.dart';
import 'features/sync/data/background_sync_service.dart';
import 'shared/config/supabase_config.dart';
import 'shared/providers/network_operations_provider.dart';
import 'shared/providers/providers.dart';
import 'shared/services/core/app_initialization_service.dart';
import 'shared/services/core/connectivity_service.dart';
import 'shared/services/core/error_handling_service.dart';
import 'shared/services/core/performance_logger.dart';
import 'shared/services/core/settings_service.dart';
import 'shared/services/core/user_action_logger.dart';
import 'shared/services/notifications/notification_providers.dart';
import 'shared/services/notifications/reminder_notification_service.dart';
import 'shared/widgets/cross_platform_connectivity_widget.dart';
import 'shared/widgets/cross_platform_error_boundary.dart';
import 'shared/widgets/splash_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  const supabaseUrl = SupabaseConfig.url;
  const supabaseAnonKey = SupabaseConfig.anonKey;

  _validateSupabaseKeyIsAnon(supabaseAnonKey);

  await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);

  await ErrorHandlingService.initialize();

  await SentryFlutter.init(
    (options) {
      options.dsn = 'https://c6df84b77e4c321cce78088cea30f9c1@o4510428682715136.ingest.us.sentry.io/4510428683763712';
      // Set tracesSampleRate to 1.0 to capture 100% of transactions for tracing.
      // We recommend adjusting this value in production.
      options.tracesSampleRate = 1.0;
      // The sampling rate for profiling is relative to tracesSampleRate
      // Setting to 1.0 will profile 100% of sampled transactions:
      options.profilesSampleRate = 1.0;
    },
    appRunner: () => runApp(SentryWidget(child: const ProviderScope(child: DulhaHouseApp()))),
  );
}

class DulhaHouseApp extends ConsumerStatefulWidget {
  const DulhaHouseApp({super.key});

  @override
  ConsumerState<DulhaHouseApp> createState() => _DulhaHouseAppState();
}

/// Validate Supabase key role is 'anon' to avoid accidental service-role exposure in client apps.
/// Supabase JWT payload contains a 'role' claim. We decode header.payload (base64url) safely.
void _validateSupabaseKeyIsAnon(String key) {
  try {
    final parts = key.split('.');
    if (parts.length < 2) return; // Not a JWT-like string; skip
    String normalize(String s) => base64.normalize(s.replaceAll('-', '+').replaceAll('_', '/'));

    final payloadJson = utf8.decode(base64.decode(normalize(parts[1])));
    final roleMatch = RegExp(r'"role"\s*:\s*"([^"]+)"').firstMatch(payloadJson);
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
  Widget build(BuildContext context) => Consumer(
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

class AuthWrapper extends HookConsumerWidget {
  const AuthWrapper({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasInitialized = useState(false);
    final dbInitialized = useState(false);
    final dbInitializing = useState(false);
    final showContinueOffline = useState(false);
    final isOfflineMode = useState(false);
    final servicesInitialized = useState(false);
    final showSplash = useState(true);

    final isAuthenticated = ref.watch(isAuthenticatedProvider);
    final authState = ref.watch(authStateProvider);

    // Setup initial delay and services
    useEffect(() {
      PerformanceLogger.startTiming('UI.initState');

      WidgetsBinding.instance.addPostFrameCallback((_) async { // Made callback async
        PerformanceLogger.endTiming('UI.initState');
        PerformanceLogger.startTiming('UI.firstFrameRender');

        // Database Init
        if (!dbInitializing.value && !dbInitialized.value) {
          dbInitializing.value = true;
          // Run database initialization asynchronously to avoid blocking UI
          try {
            PerformanceLogger.startTiming('UI.databaseInit');
            await AppDatabase.ensureInitialized();
            PerformanceLogger.endTiming('UI.databaseInit');
            if (context.mounted) {
              dbInitialized.value = true;
              dbInitializing.value = false;
            }
          } catch (e) {
            PerformanceLogger.endTiming('UI.databaseInit', context: 'failed');
            ErrorHandlingService.handleError(
              'Database initialization error: $e',
              exception: e,
              type: ErrorType.database,
              context: 'AuthWrapper._initializeDatabase',
            );
            if (context.mounted) dbInitializing.value = false;
          }
        }

        // Splash Timer
        Future.delayed(const Duration(milliseconds: 500), () {
          if (context.mounted) {
            PerformanceLogger.startTiming('UI.splashDismiss');
            showSplash.value = false;
            PerformanceLogger.endTiming('UI.splashDismiss');
          }
        });

        // Other tasks
        SchedulerBinding.instance.addPostFrameCallback((_) {
          PerformanceLogger.endTiming('UI.firstFrameRender');

          // Auth check timer
          Future.delayed(const Duration(seconds: 2), () {
            if (context.mounted && !hasInitialized.value && !isOfflineMode.value) {
              showContinueOffline.value = true;
            }
          });

          // Deferred services init
          SchedulerBinding.instance.addPostFrameCallback((_) {
            if (!servicesInitialized.value && context.mounted) {
              servicesInitialized.value = true;
              _initializeCriticalServices(ref, context, isOfflineMode.value);
            }
          });
        });
      });

      return null;
    }, const []);

    // Listen to Auth State
    ref.listen<AsyncValue<AuthState>>(authStateProvider, (prev, next) {
      next.whenData((state) {
        if (state.session != null && !hasInitialized.value && !isOfflineMode.value) {
          hasInitialized.value = true;
        } else if (state.session == null && hasInitialized.value) {
          hasInitialized.value = false;
        }
      });
    });

    if (showSplash.value || !dbInitialized.value) {
      return const SplashScreen(message: 'Initializing...');
    }

    if (isAuthenticated || isOfflineMode.value) {
      return const TabbedHomeScreen();
    }

    if (authState.isLoading && !showContinueOffline.value) {
      return const SplashScreen(message: 'Checking authentication...');
    }

    if (authState.isLoading && showContinueOffline.value) {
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
                    onPressed: () => isOfflineMode.value = true,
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

  Future<void> _initializeCriticalServices(WidgetRef ref, BuildContext context, bool isOfflineMode) async {
    PerformanceLogger.startTiming('Services.initialization');

    final criticalFutures = <Future<void>>[];

    PerformanceLogger.startTiming('Services.userActionLogger');
    UserActionLogger.init();
    PerformanceLogger.endTiming('Services.userActionLogger');

    criticalFutures.add(
      () async {
        PerformanceLogger.startTiming('Services.settings');
        await SettingsService.initialize();
        PerformanceLogger.endTiming('Services.settings');
      }().catchError((e) {
        PerformanceLogger.endTiming('Services.settings', context: 'failed');
        ErrorHandlingService.handleError(
          'Settings service initialization failed: $e',
          exception: e,
          context: 'AuthWrapper._initializeCriticalServices',
        );
      }),
    );

    criticalFutures.add(
      () async {
        PerformanceLogger.startTiming('Services.connectivity');
        await ConnectivityService.initialize();
        PerformanceLogger.endTiming('Services.connectivity');
      }().catchError((e) {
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
      () async {
        PerformanceLogger.startTiming('Services.networkProcessor');
        final processor = ref.read(networkProcessorProvider);
        processor.start();
        PerformanceLogger.endTiming('Services.networkProcessor');
      }().catchError((e) {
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

    await Future.wait(criticalFutures);
    PerformanceLogger.endTiming('Services.initialization');
    PerformanceLogger.endTiming('App.totalStartup');

    if (context.mounted) {
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null && !isOfflineMode) {
        PerformanceLogger.logMemoryUsage(
          context: 'Before background data sync',
        );

        Future.delayed(const Duration(seconds: 1), () {
          if (context.mounted) {
            BackgroundSyncService.markStartupComplete();
            _initializeBackgroundServices(ref, context);
          }
        });

        Future.delayed(const Duration(seconds: 1), () {
          if (context.mounted) {
            SettingsService.settingsChanges
                .where(
                  (event) =>
                      event.key == 'business_logo' ||
                      event.key == 'pdf_header_path',
                )
                .listen((event) {
                  if (context.mounted) {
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
                context: 'AuthWrapper._initializeCriticalServices',
              );
            });
          }
        });
      }
    }
  }

  void _initializeBackgroundServices(WidgetRef ref, BuildContext context) {
    Future.microtask(() async {
      if (!context.mounted) return;

      final backgroundFutures = <Future<void>>[];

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
            context: 'AuthWrapper._initializeBackgroundServices',
          );
        }),
      );

      backgroundFutures.add(
        Future.microtask(() async {
          PerformanceLogger.startTiming('Services.notifications');
          final notificationService = ReminderNotificationService();
          await notificationService.initialize();

          final notificationLogsDao = ref.read(notificationLogsDaoProvider);

          notificationService.logNotificationCallback =
              ({
                required orderId,
                required notificationId,
                required title,
                required body,
                required scheduledAt,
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

          notificationService.notificationTapCallback = (orderId) {};

          PerformanceLogger.endTiming('Services.notifications');
        }).catchError((e) {
          PerformanceLogger.endTiming(
            'Services.notifications',
            context: 'failed',
          );
          ErrorHandlingService.handleError(
            'Notification service initialization failed: $e',
            exception: e,
            context: 'AuthWrapper._initializeBackgroundServices',
          );
        }),
      );

      await Future.wait(backgroundFutures);

      if (context.mounted) {
        _initializeRealtimeAndIntegrityServices(ref, context);
      }
    });
  }

  void _initializeRealtimeAndIntegrityServices(WidgetRef ref, BuildContext context) {
    Future.microtask(() async {
      if (!context.mounted) return;

      final futures = <Future<void>>[];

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

      Future.delayed(const Duration(seconds: 30), () {
        if (context.mounted) {
          _checkDatabaseIntegrityIfNeeded(ref);
        }
      });

      await Future.wait(futures);
    }).catchError((e) {
      ErrorHandlingService.handleError(
        'Critical services initialization failed: $e',
        exception: e,
        context: 'AuthWrapper._initializeRealtimeAndIntegrityServices',
      );
    });
  }

  Future<void> _checkDatabaseIntegrityIfNeeded(WidgetRef ref) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final lastCheck = prefs.getInt('last_integrity_check');
      final now = DateTime.now().millisecondsSinceEpoch;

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
}
