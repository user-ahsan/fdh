import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'package:flutter/widgets.dart';
import '../../features/orders/data/db/app_database.dart' as app_db;
import '../../features/orders/data/db/orders_dao.dart';
import '../services/auth/auth_service.dart';
import '../../features/sync/data/sync_service.dart';
import '../services/core/sync_engine.dart';
// import '../services/print_service.dart'; // Temporarily disabled
import '../services/orders/order_service.dart';
import '../../features/orders/data/export/export_import_service.dart';
import '../services/media/image_attachment_service.dart';
import '../../features/sync/data/background_sync_service.dart';
import '../services/core/connectivity_service.dart';
import '../services/core/error_handling_service.dart';
import '../services/core/settings_service.dart';
import '../models/garment_type.dart';
import '../models/order.dart' as models;
import '../services/orders/order_numbering_service.dart';
import '../../features/sync/data/garment_type_sync_service.dart';
import '../../features/sync/data/sync_status_service.dart';
import '../../features/printing/domain/printers/pdf_printer.dart';
import '../../features/printing/domain/printers/printer_interface.dart';
import '../services/notifications/reminder_notification_service.dart';
import '../services/realtime/realtime_sync_service.dart';
import '../services/core/sync_coordinator.dart';
import '../services/network/adaptive_sync_service.dart';
import '../services/database/database_integrity_service.dart';
import '../services/sync/sync_error_recovery.dart';
import '../services/sync/priority_sync_service.dart';
import '../services/network/network_cost_manager.dart';
import '../repositories/order_repository.dart';

export 'corruption_notifier.dart';

bool _ordersListsEqual(List<app_db.Order> a, List<app_db.Order> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i].id != b[i].id ||
        a[i].updatedAt != b[i].updatedAt ||
        a[i].status != b[i].status) {
      return false;
    }
  }
  return true;
}

// Filter class for order history
class OrderHistoryFilters {
  final String query;
  final String status;
  final DateTime? startDate;
  final DateTime? endDate;
  final String sortBy;
  final String sortOrder;

  const OrderHistoryFilters({
    required this.query,
    required this.status,
    this.startDate,
    this.endDate,
    required this.sortBy,
    required this.sortOrder,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is OrderHistoryFilters &&
        other.query == query &&
        other.status == status &&
        other.startDate == startDate &&
        other.endDate == endDate &&
        other.sortBy == sortBy &&
        other.sortOrder == sortOrder;
  }

  @override
  int get hashCode {
    return Object.hash(query, status, startDate, endDate, sortBy, sortOrder);
  }
}

// Database providers
final databaseProvider = Provider<app_db.AppDatabase>((ref) {
  return app_db.AppDatabase.instance;
});

final appDatabaseProvider = Provider<app_db.AppDatabase>((ref) {
  return app_db.AppDatabase.instance;
});

// Database initialization provider to ensure DB is ready
final databaseInitializedProvider = FutureProvider<bool>((ref) async {
  try {
    await app_db.AppDatabase.ensureInitialized();
    return true;
  } catch (e) {
    // If database initialization fails, return false
    return false;
  }
});

final ordersDaoProvider = Provider<OrdersDao>((ref) {
  final db = ref.read(databaseProvider);
  return db.ordersDao;
});

// Repository providers
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return OrderRepository(ordersDao);
});

// Supabase client provider
final supabaseClientProvider = Provider<SupabaseClient>((ref) {
  return Supabase.instance.client;
});

// Service providers
final authServiceProvider = Provider<AuthService>((ref) {
  final supabase = ref.read(supabaseClientProvider);
  return AuthService(supabase);
});

final syncServiceProvider = Provider<SyncService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final supabase = ref.read(supabaseClientProvider);
  return SyncService(ordersDao, supabase);
});

final syncEngineProvider = Provider((ref) {
  final database = ref.read(databaseProvider);
  final supabase = ref.read(supabaseClientProvider);
  return SyncEngine(database: database, client: supabase);
});

// Temporarily disabled for build compatibility
// final printServiceProvider = Provider<PrintService>((ref) {
//   final ordersDao = ref.read(ordersDaoProvider);
//   return PrintService(ordersDao);
// });

final orderServiceProvider = Provider<OrderService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final syncService = ref.read(syncServiceProvider);
  final orderNumberingService = ref.read(orderNumberingServiceProvider);
  final notificationLogsDao = ref.read(databaseProvider).notificationLogsDao;
  return OrderService(
    ordersDao,
    syncService,
    orderNumberingService,
    notificationLogsDao: notificationLogsDao,
  );
});

final exportImportServiceProvider = Provider<ExportImportService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ExportImportService(ordersDao);
});

final orderNumberingServiceProvider = Provider<OrderNumberingService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final supabase = ref.read(supabaseClientProvider);
  return OrderNumberingService(ordersDao, supabase);
});

final imageAttachmentServiceProvider = Provider<ImageAttachmentService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ImageAttachmentService(ordersDao);
});

// Lightweight attachments preview (first up to 3 attachments) per order - optimized with auto-dispose
final attachmentsPreviewProvider = FutureProvider.autoDispose
    .family<List<app_db.Attachment>, String>((ref, orderId) async {
      ref.onDispose(() {
        print('[Provider] Disposing attachmentsPreviewProvider for: $orderId');
      });

      final ordersDao = ref.read(ordersDaoProvider);
      final all = await ordersDao.getAttachmentsForOrder(orderId);
      if (all.isEmpty) return const <app_db.Attachment>[];
      final limit = all.length < 3 ? all.length : 3;
      return all.sublist(0, limit);
    });

// Garment count per order - optimized with auto-dispose
final garmentCountProvider = FutureProvider.autoDispose.family<int, String>((
  ref,
  orderId,
) async {
  ref.onDispose(() {
    print('[Provider] Disposing garmentCountProvider for: $orderId');
  });

  final ordersDao = ref.read(ordersDaoProvider);
  final orderWithGarments = await ordersDao.getOrderByIdWithGarments(orderId);
  return orderWithGarments?.garments.length ?? 0;
});

// Garments for order (full details including type and quantity) - optimized with auto-dispose
final garmentsForOrderProvider = FutureProvider.autoDispose
    .family<List<models.Garment>, String>((ref, orderId) async {
      ref.onDispose(() {
        print('[Provider] Disposing garmentsForOrderProvider for: $orderId');
      });

      final ordersDao = ref.read(ordersDaoProvider);
      final orderWithGarments = await ordersDao.getOrderByIdWithGarments(
        orderId,
      );
      return orderWithGarments?.garments ?? [];
    });

// Background sync providers
final backgroundSyncEnabledProvider = FutureProvider<bool>((ref) async {
  return await BackgroundSyncService.isBackgroundSyncEnabled();
});

final lastBackgroundSyncProvider = FutureProvider<DateTime?>((ref) async {
  return await BackgroundSyncService.getLastSyncTime();
});

final syncNeededProvider = FutureProvider<bool>((ref) async {
  return await BackgroundSyncService.isSyncNeeded();
});

// Connectivity providers
final connectivityStatusProvider = Provider<bool>((ref) {
  return ConnectivityService.isConnected;
});

final connectionQualityProvider = FutureProvider<ConnectionQuality>((
  ref,
) async {
  return await ConnectivityService.getConnectionQuality();
});

final connectionDurationProvider = Provider<Duration?>((ref) {
  return ConnectivityService.connectionDuration;
});

// Error handling providers
final errorLogsProvider = Provider<List<AppError>>((ref) {
  return ErrorHandlingService.getErrorLogs();
});

final recentErrorsProvider = Provider.family<List<AppError>, int>((ref, limit) {
  return ErrorHandlingService.getRecentErrors(limit: limit);
});

final errorsByTypeProvider = Provider.family<List<AppError>, ErrorType>((
  ref,
  type,
) {
  return ErrorHandlingService.getErrorsByType(type);
});

final errorStreamProvider = StreamProvider<AppError>((ref) {
  return ErrorHandlingService.errorStream;
});

// Auth state providers
final authStateProvider = StreamProvider<AuthState>((ref) {
  final authService = ref.read(authServiceProvider);
  return authService.authStateChanges;
});

final currentUserProvider = Provider<User?>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.when(
    data: (authState) => authState.session?.user,
    loading: () => null,
    error: (_, __) => null,
  );
});

final isAuthenticatedProvider = Provider<bool>((ref) {
  final user = ref.watch(currentUserProvider);
  return user != null;
});

// Order data providers with distinct to prevent duplicate emissions and throttling
final activeOrdersStreamProvider =
    StreamProvider.autoDispose<List<app_db.Order>>((ref) async* {
      try {
        final dbInitialized = await ref.watch(
          databaseInitializedProvider.future,
        );
        if (!dbInitialized) {
          yield <app_db.Order>[];
          return;
        }

        final ordersDao = ref.read(ordersDaoProvider);
        List<app_db.Order>? previousOrders;
        DateTime? lastEmit;

        await for (final orders in ordersDao.watchActiveOrders()) {
          // Throttle emissions to 500ms to reduce rebuilds
          final now = DateTime.now();
          if (lastEmit != null &&
              now.difference(lastEmit) < const Duration(milliseconds: 500)) {
            continue;
          }

          // Skip duplicate emissions
          if (previousOrders != null &&
              _ordersListsEqual(previousOrders, orders)) {
            continue;
          }

          previousOrders = List.from(orders);
          lastEmit = now;
          yield orders;
        }
      } catch (e) {
        yield <app_db.Order>[];
      }
    });

final completedOrdersStreamProvider =
    StreamProvider.autoDispose<List<app_db.Order>>((ref) async* {
      try {
        final dbInitialized = await ref.watch(
          databaseInitializedProvider.future,
        );
        if (!dbInitialized) {
          yield <app_db.Order>[];
          return;
        }

        final ordersDao = ref.read(ordersDaoProvider);
        List<app_db.Order>? previousOrders;
        DateTime? lastEmit;

        await for (final orders in ordersDao.watchCompletedOrders()) {
          // Throttle emissions to 500ms
          final now = DateTime.now();
          if (lastEmit != null &&
              now.difference(lastEmit) < const Duration(milliseconds: 500)) {
            continue;
          }

          // Skip duplicate emissions
          if (previousOrders != null &&
              _ordersListsEqual(previousOrders, orders)) {
            continue;
          }

          previousOrders = List.from(orders);
          lastEmit = now;
          yield orders;
        }
      } catch (e) {
        yield <app_db.Order>[];
      }
    });

final allOrdersStreamProvider = StreamProvider.autoDispose<List<app_db.Order>>((
  ref,
) async* {
  try {
    final dbInitialized = await ref.watch(databaseInitializedProvider.future);
    if (!dbInitialized) {
      yield <app_db.Order>[];
      return;
    }

    final ordersDao = ref.read(ordersDaoProvider);
    List<app_db.Order>? previousOrders;
    DateTime? lastEmit;

    await for (final orders in ordersDao.watchAllOrders()) {
      // Throttle emissions to 500ms
      final now = DateTime.now();
      if (lastEmit != null &&
          now.difference(lastEmit) < const Duration(milliseconds: 500)) {
        continue;
      }

      // Skip duplicate emissions
      if (previousOrders != null && _ordersListsEqual(previousOrders, orders)) {
        continue;
      }

      previousOrders = List.from(orders);
      lastEmit = now;
      yield orders;
    }
  } catch (e) {
    yield <app_db.Order>[];
  }
});

// Optimized with auto-dispose to prevent memory leaks
final orderByIdProvider = FutureProvider.autoDispose
    .family<app_db.Order?, String>((ref, orderId) async {
      ref.onDispose(() {
        print('[Provider] Disposing orderByIdProvider for: $orderId');
      });

      final ordersDao = ref.read(ordersDaoProvider);
      return await ordersDao.getOrderById(orderId);
    });

// Statistics providers
final totalOrdersCountProvider = FutureProvider<int>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ordersDao.getTotalOrdersCount();
});

final activeOrdersCountProvider = FutureProvider<int>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ordersDao.getActiveOrdersCount();
});

final pendingSyncCountProvider = FutureProvider<int>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ordersDao.getPendingSyncCount();
});

final syncedCountProvider = FutureProvider<int>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return ordersDao.getSyncedCount();
});

// Sync status providers
final syncStatusProvider = StateProvider<String>((ref) => 'idle');

final lastSyncTimeProvider = StateProvider<DateTime?>((ref) => null);

// Sync status service provider
final syncStatusServiceProvider = Provider<SyncStatusService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final supabase = Supabase.instance.client;
  return SyncStatusService(ordersDao, supabase);
});

// Database sync status provider - check once on demand, no continuous polling
final databaseSyncStatusProvider = FutureProvider<String>((ref) async {
  final syncStatusService = ref.read(syncStatusServiceProvider);
  final connectivity = ref.watch(connectivityStatusProvider);

  if (!connectivity) {
    return 'error';
  }

  try {
    final result = await syncStatusService.checkSyncStatus();
    if (result.lastSyncTime != null) {
      ref.read(cloudLastSyncProvider.notifier).state = result.lastSyncTime;
    }
    return result.status;
  } catch (_) {
    return 'error';
  }
});

// Last sync time from cloud database
final cloudLastSyncProvider = StateProvider<DateTime?>((ref) => null);

// Search and filter providers
final searchQueryProvider = StateProvider<String>((ref) => '');

final orderFilterProvider = StateProvider<String>((ref) => 'all');

// Filtered orders provider for order history
final filteredOrdersProvider =
    FutureProvider.family<List<app_db.Order>, OrderHistoryFilters>((
      ref,
      filters,
    ) async {
      final ordersDao = ref.read(ordersDaoProvider);
      return await ordersDao.searchOrdersWithFilters(
        query: filters.query.isEmpty ? null : filters.query,
        status: filters.status == 'all' ? null : filters.status,
        startDate: filters.startDate,
        endDate: filters.endDate,
        sortBy: filters.sortBy,
        sortOrder: filters.sortOrder,
      );
    });

// Garment type sync providers
final garmentTypeSyncServiceProvider = Provider<GarmentTypeSyncService>((ref) {
  return GarmentTypeSyncService();
});

final garmentTypeSyncStatusProvider =
    FutureProvider.family<GarmentTypeSyncStatus, String>((
      ref,
      garmentTypeId,
    ) async {
      final syncService = ref.watch(garmentTypeSyncServiceProvider);
      return await syncService.getGarmentTypeSyncStatus(garmentTypeId);
    });

final allGarmentTypeSyncStatusesProvider =
    FutureProvider<Map<String, GarmentTypeSyncStatus>>((ref) async {
      final syncService = ref.watch(garmentTypeSyncServiceProvider);
      return await syncService.getAllGarmentTypeSyncStatuses();
    });

// Garment types provider (merged built-ins + custom, active-first then sortOrder)
final garmentTypesProvider = Provider<List<GarmentType>>((ref) {
  final all = SettingsService.getAllGarmentTypes();
  final List<GarmentType> copy = List<GarmentType>.from(all);
  copy.sort((a, b) {
    if (a.isActive != b.isActive) {
      return a.isActive ? -1 : 1;
    }
    return a.sortOrder.compareTo(b.sortOrder);
  });
  return copy;
});

// Theme providers
final themeModeProvider = StateProvider<String>(
  (ref) => SettingsService.themeMode,
);
final timeBasedThemeProvider = StateProvider<bool>(
  (ref) => SettingsService.timeBasedTheme,
);

// Theme data providers
final themeProvider = Provider<ThemeData>((ref) {
  final themeMode = ref.watch(themeModeProvider);
  final timeBasedTheme = ref.watch(timeBasedThemeProvider);
  final platformBrightness = ref
      .watch(platformBrightnessProvider)
      .maybeWhen(
        data: (b) => b,
        orElse: () =>
            WidgetsBinding.instance.platformDispatcher.platformBrightness,
      );

  // Determine effective theme mode
  String effectiveThemeMode = themeMode;
  if (timeBasedTheme) {
    // Tick every minute to re-evaluate time-based theme
    ref.watch(timeTickerProvider);
    effectiveThemeMode = _getTimeBasedTheme();
  }

  switch (effectiveThemeMode) {
    case 'light':
      return _lightTheme;
    case 'dark':
      return _darkTheme;
    case 'system':
    default:
      return platformBrightness == Brightness.dark ? _darkTheme : _lightTheme;
  }
});

// Time-based theme logic
// Automatically uses device's local timezone (no manual configuration needed)
String _getTimeBasedTheme() {
  final now = DateTime.now(); // Uses device's local timezone automatically
  final hour = now.hour;

  // Switch to dark mode at 5:30 PM (17:30) and light mode at 5:30 AM (5:30)
  // Times are based on device's local timezone
  if (hour >= 17 || hour < 5) {
    return 'dark';
  } else if (hour == 5) {
    // At 5 AM, check if it's past 5:30
    if (now.minute >= 30) {
      return 'light';
    } else {
      return 'dark';
    }
  } else if (hour == 17) {
    // At 5 PM, check if it's past 5:30
    if (now.minute >= 30) {
      return 'dark';
    } else {
      return 'light';
    }
  } else {
    return 'light';
  }
}

// Stream of platform brightness changes (system theme changes)
final platformBrightnessProvider = StreamProvider<Brightness>((ref) async* {
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  // Emit initial value
  yield dispatcher.platformBrightness;
  // Bridge callback to stream
  final controller = StreamController<Brightness>();
  void listener() {
    controller.add(dispatcher.platformBrightness);
  }

  dispatcher.onPlatformBrightnessChanged = listener;
  ref.onDispose(() {
    controller.close();
    // Do not clear the global listener to avoid clobbering others
  });
  yield* controller.stream;
});

// Minute ticker to refresh time-based theme decisions
final timeTickerProvider = StreamProvider<DateTime>((ref) async* {
  // Emit immediately
  yield DateTime.now();
  yield* Stream<DateTime>.periodic(
    const Duration(minutes: 1),
    (_) => DateTime.now(),
  );
});

final darkThemeProvider = Provider<ThemeData>((ref) {
  return _darkTheme;
});

// Light theme
final _lightTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF1976D2), // Blue
    brightness: Brightness.light,
  ),
  appBarTheme: const AppBarTheme(centerTitle: true, elevation: 2),
  cardTheme: CardThemeData(
    elevation: 2,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(width: 2),
    ),
  ),
);

// Dark theme
final _darkTheme = ThemeData(
  useMaterial3: true,
  colorScheme: ColorScheme.fromSeed(
    seedColor: const Color(0xFF1976D2), // Blue
    brightness: Brightness.dark,
  ),
  appBarTheme: const AppBarTheme(centerTitle: true, elevation: 2),
  cardTheme: CardThemeData(
    elevation: 2,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(8),
      borderSide: const BorderSide(width: 2),
    ),
  ),
);

// PDF Printer Provider
final pdfPrinterProvider = Provider<PrinterInterface>((ref) {
  return PdfPrinter();
});

// Notification service provider
final reminderNotificationServiceProvider =
    Provider<ReminderNotificationService>((ref) {
      return ReminderNotificationService();
    });

// Realtime sync service provider
final realtimeSyncServiceProvider = Provider<RealtimeSyncService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final supabase = Supabase.instance.client;
  return RealtimeSyncService(ordersDao, supabase);
});

// Sync coordinator provider
final syncCoordinatorProvider = Provider<SyncCoordinator>((ref) {
  return SyncCoordinator();
});

// Adaptive sync service provider
final adaptiveSyncServiceProvider = Provider<AdaptiveSyncService>((ref) {
  final syncService = ref.read(syncServiceProvider);
  final ordersDao = ref.read(ordersDaoProvider);
  return AdaptiveSyncService(syncService, ordersDao);
});

// Database integrity service provider
final databaseIntegrityServiceProvider = Provider<DatabaseIntegrityService>((
  ref,
) {
  final database = ref.read(databaseProvider);
  return DatabaseIntegrityService(database);
});

// Sync error recovery provider
final syncErrorRecoveryProvider = Provider<SyncErrorRecovery>((ref) {
  final syncService = ref.read(syncServiceProvider);
  final authService = ref.read(authServiceProvider);
  final ordersDao = ref.read(ordersDaoProvider);
  return SyncErrorRecovery(syncService, authService, ordersDao);
});

// Priority sync service provider
final prioritySyncServiceProvider = Provider<PrioritySyncService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final syncService = ref.read(syncServiceProvider);
  return PrioritySyncService(ordersDao, syncService);
});

// Network cost manager provider
final networkCostManagerProvider = Provider<NetworkCostManager>((ref) {
  return NetworkCostManager();
});
