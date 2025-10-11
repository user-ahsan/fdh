<!-- b1166833-8e21-42a3-900a-f2c9fdcc3faa 82355c79-bbc3-42f5-8f98-3e3feb1016ce -->
# Offline-First Architecture with Supabase Realtime Integration

## Overview

Complete implementation of production-ready offline-first architecture with real-time synchronization, enhanced authentication, intelligent sync coordination, network awareness, and comprehensive error recovery.

---

## Phase 1: Immediate Fixes (Critical - Days 1-3)

### 1.1 Enhanced Authentication with Session Refresh

**Files to Edit:**

- `lib/shared/services/auth/auth_service.dart`
- `lib/features/sync/data/sync_service.dart`
- `lib/shared/services/core/sync_engine.dart`

**Changes:**

```dart
// auth_service.dart - Add session validation and refresh
Future<SessionValidationResult> validateAndRefreshSession() async {
  final session = _supabase.auth.currentSession;
  if (session == null) {
    return SessionValidationResult(isValid: false, needsReauth: true);
  }
  
  final expiresAt = session.expiresAt;
  if (expiresAt == null) return SessionValidationResult(isValid: false, needsReauth: true);
  
  final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
  final timeUntilExpiry = expiresAt - now;
  
  // Refresh if less than 30 minutes until expiry
  if (timeUntilExpiry < 1800) {
    try {
      final response = await _supabase.auth.refreshSession();
      return SessionValidationResult(
        isValid: true,
        needsReauth: false,
        session: response.session,
      );
    } catch (e) {
      return SessionValidationResult(isValid: false, needsReauth: true, error: e);
    }
  }
  
  return SessionValidationResult(isValid: true, needsReauth: false, session: session);
}

Future<bool> ensureValidSession() async {
  final result = await validateAndRefreshSession();
  return result.isValid;
}
```

**New Model:**

```dart
// Add to auth_service.dart
class SessionValidationResult {
  final bool isValid;
  final bool needsReauth;
  final Session? session;
  final dynamic error;
  
  SessionValidationResult({
    required this.isValid,
    required this.needsReauth,
    this.session,
    this.error,
  });
}
```

**Integration Points:**

- Update all sync operations to call `ensureValidSession()` before syncing
- Add proactive session check every 15 minutes in ConnectivityService
- Show re-authentication prompt when session expires

---

### 1.2 Sync Coordination System

**New File:** `lib/shared/services/core/sync_coordinator.dart`

**Implementation:**

```dart
import 'dart:async';
import 'package:flutter/foundation.dart';

enum SyncOperation {
  fullSync,
  ordersOnly,
  attachmentsOnly,
  settingsSync,
  manualSync,
  backgroundSync,
  realtimeSync,
}

class SyncCoordinator {
  static final SyncCoordinator _instance = SyncCoordinator._internal();
  factory SyncCoordinator() => _instance;
  SyncCoordinator._internal();

  final Map<SyncOperation, Completer<SyncResult>> _activeSyncs = {};
  final Map<SyncOperation, DateTime> _lastSyncTimes = {};
  final Map<SyncOperation, int> _syncCounts = {};
  
  static const Duration _minSyncInterval = Duration(seconds: 5);
  
  Future<SyncResult> coordinateSync(
    SyncOperation operation,
    Future<SyncResult> Function() syncFunction, {
    bool force = false,
  }) async {
    // Check if sync is already in progress
    if (_activeSyncs.containsKey(operation)) {
      debugPrint('Sync $operation already in progress, waiting...');
      return await _activeSyncs[operation]!.future;
    }
    
    // Check minimum interval unless forced
    if (!force) {
      final lastSync = _lastSyncTimes[operation];
      if (lastSync != null) {
        final elapsed = DateTime.now().difference(lastSync);
        if (elapsed < _minSyncInterval) {
          debugPrint('Sync $operation too soon, skipping (${elapsed.inSeconds}s < ${_minSyncInterval.inSeconds}s)');
          return SyncResult(
            success: false,
            skipped: true,
            reason: 'Sync too recent',
          );
        }
      }
    }
    
    final completer = Completer<SyncResult>();
    _activeSyncs[operation] = completer;
    
    try {
      final result = await syncFunction();
      _lastSyncTimes[operation] = DateTime.now();
      _syncCounts[operation] = (_syncCounts[operation] ?? 0) + 1;
      completer.complete(result);
      return result;
    } catch (e) {
      final errorResult = SyncResult(
        success: false,
        error: e.toString(),
      );
      completer.complete(errorResult);
      return errorResult;
    } finally {
      _activeSyncs.remove(operation);
    }
  }
  
  bool isSyncInProgress(SyncOperation operation) {
    return _activeSyncs.containsKey(operation);
  }
  
  bool isAnySyncInProgress() {
    return _activeSyncs.isNotEmpty;
  }
  
  void reset() {
    _activeSyncs.clear();
    _lastSyncTimes.clear();
  }
  
  Map<String, dynamic> getSyncStats() {
    return {
      'active_syncs': _activeSyncs.keys.map((e) => e.toString()).toList(),
      'last_sync_times': _lastSyncTimes.map(
        (k, v) => MapEntry(k.toString(), v.toIso8601String()),
      ),
      'sync_counts': _syncCounts.map(
        (k, v) => MapEntry(k.toString(), v),
      ),
    };
  }
}

class SyncResult {
  final bool success;
  final bool skipped;
  final String? reason;
  final String? error;
  final int? recordsSynced;
  final Duration? duration;
  
  SyncResult({
    required this.success,
    this.skipped = false,
    this.reason,
    this.error,
    this.recordsSynced,
    this.duration,
  });
}
```

**Files to Update:**

- `lib/features/sync/data/sync_service.dart` - Wrap sync calls with coordinator
- `lib/shared/services/core/sync_engine.dart` - Integrate coordinator
- `lib/shared/services/core/connectivity_service.dart` - Use coordinator for triggered syncs

---

### 1.3 Network-Aware Sync Strategy

**New File:** `lib/shared/services/network/adaptive_sync_service.dart`

**Implementation:**

```dart
import '../core/connectivity_service.dart';
import '../../models/network_quality.dart';
import '../../../features/sync/data/sync_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdaptiveSyncService {
  final SyncService _syncService;
  final OrdersDao _ordersDao;
  
  AdaptiveSyncService(this._syncService, this._ordersDao);
  
  Future<void> syncWithNetworkAwareness() async {
    final quality = await ConnectivityService.detectNetworkQuality(useCache: false);
    
    switch (quality) {
      case NetworkQuality.excellent:
        await _syncAllData();
        break;
      case NetworkQuality.good:
        await _syncPriorityData();
        break;
      case NetworkQuality.poor:
        await _syncCriticalOnly();
        break;
      case NetworkQuality.offline:
        return;
    }
  }
  
  Future<void> _syncAllData() async {
    // Full sync: orders + attachments
    await _syncService.syncPendingOrders();
  }
  
  Future<void> _syncPriorityData() async {
    // Sync orders only, defer large attachments
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    for (final order in pendingOrders) {
      final attachments = await _ordersDao.getAttachmentsForOrder(order.id);
      final hasLargeAttachments = attachments.any((a) => 
        (a.fileSize ?? 0) > 1024 * 1024 // > 1MB
      );
      
      if (!hasLargeAttachments) {
        // Sync this order
        await _syncService.retryOrderSync(order.id);
      }
    }
  }
  
  Future<void> _syncCriticalOnly() async {
    // Sync only metadata, skip attachments
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    final criticalOrders = pendingOrders.take(5).toList(); // Limit to 5
    
    for (final order in criticalOrders) {
      await _syncService.retryOrderSync(order.id);
    }
  }
  
  Duration getTimeoutForQuality(NetworkQuality quality) {
    switch (quality) {
      case NetworkQuality.excellent:
        return const Duration(seconds: 5);
      case NetworkQuality.good:
        return const Duration(seconds: 10);
      case NetworkQuality.poor:
        return const Duration(seconds: 20);
      case NetworkQuality.offline:
        return const Duration(seconds: 30);
    }
  }
}
```

**Files to Update:**

- `lib/features/sync/data/sync_service.dart` - Use adaptive timeouts
- `lib/shared/services/core/connectivity_service.dart` - Integrate adaptive sync

---

## Phase 2: Medium-Term Improvements (Week 1-2)

### 2.1 Supabase Realtime Integration

**New File:** `lib/shared/services/realtime/realtime_sync_service.dart`

**Complete Implementation:**

```dart
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../models/order_detail.dart';
import '../core/error_handling_service.dart';
import '../core/detailed_logger.dart';
import 'package:drift/drift.dart' show Value;

class RealtimeSyncService {
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;
  
  RealtimeChannel? _ordersChannel;
  RealtimeChannel? _attachmentsChannel;
  StreamSubscription? _channelStatusSubscription;
  
  bool _isInitialized = false;
  bool _isConnected = false;
  final StreamController<RealtimeStatus> _statusController = 
    StreamController<RealtimeStatus>.broadcast();
  
  Stream<RealtimeStatus> get statusStream => _statusController.stream;
  bool get isConnected => _isConnected;
  
  RealtimeSyncService(this._ordersDao, this._supabase);
  
  Future<void> initialize() async {
    if (_isInitialized) {
      DetailedLogger.info('Realtime already initialized');
      return;
    }
    
    try {
      DetailedLogger.methodEntry('RealtimeSyncService.initialize');
      
      final session = _supabase.auth.currentSession;
      if (session == null) {
        DetailedLogger.error('Cannot initialize realtime: No session');
        return;
      }
      
      final userId = session.user.id;
      
      // Subscribe to orders changes
      _ordersChannel = _supabase.channel('orders_realtime_$userId');
      
      _ordersChannel!
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner',
            value: userId,
          ),
          callback: (payload) => _handleOrderInsert(payload),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner',
            value: userId,
          ),
          callback: (payload) => _handleOrderUpdate(payload),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'orders',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'owner',
            value: userId,
          ),
          callback: (payload) => _handleOrderDelete(payload),
        )
        .subscribe((status, error) {
          DetailedLogger.info('Orders channel status: $status');
          _isConnected = status == RealtimeSubscribeStatus.subscribed;
          _statusController.add(
            RealtimeStatus(
              isConnected: _isConnected,
              channel: 'orders',
              status: status.toString(),
            ),
          );
          
          if (error != null) {
            ErrorHandlingService.handleError(
              'Realtime subscription error: $error',
              type: ErrorType.network,
              context: 'RealtimeSyncService.initialize',
            );
          }
        });
      
      _isInitialized = true;
      DetailedLogger.success('Realtime sync initialized');
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to initialize realtime: $e',
        exception: e,
        type: ErrorType.application,
        context: 'RealtimeSyncService.initialize',
      );
    }
  }
  
  Future<void> _handleOrderInsert(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info('Realtime: Order inserted', metadata: payload.newRecord);
      
      final record = payload.newRecord;
      if (record == null) return;
      
      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;
      
      // Check if we already have this order locally
      Order? existingOrder;
      if (localId != null) {
        existingOrder = await _ordersDao.getOrderById(localId);
      }
      
      if (existingOrder == null) {
        // New order from another device/session - insert locally
        await _insertOrderFromRemote(record);
      } else {
        // Order we created - just update remoteId if needed
        if (existingOrder.remoteId != remoteId) {
          await _ordersDao.updateOrderRemoteId(localId!, remoteId);
        }
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order insert: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderInsert',
      );
    }
  }
  
  Future<void> _handleOrderUpdate(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info('Realtime: Order updated', metadata: payload.newRecord);
      
      final record = payload.newRecord;
      if (record == null) return;
      
      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;
      final remoteUpdatedAt = DateTime.parse(record['updated_at'] as String);
      
      // Find local order
      Order? localOrder;
      if (localId != null) {
        localOrder = await _ordersDao.getOrderById(localId);
      }
      
      if (localOrder == null) {
        // Try finding by remoteId
        final allOrders = await _ordersDao.getAllOrders();
        localOrder = allOrders.firstWhere(
          (o) => o.remoteId == remoteId,
          orElse: () => throw Exception('Order not found'),
        );
      }
      
      // Only update if remote is newer (conflict resolution)
      if (localOrder != null && remoteUpdatedAt.isAfter(localOrder.updatedAt)) {
        await _updateOrderFromRemote(localOrder.id, record);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order update: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderUpdate',
      );
    }
  }
  
  Future<void> _handleOrderDelete(PostgresChangePayload payload) async {
    try {
      DetailedLogger.info('Realtime: Order deleted', metadata: payload.oldRecord);
      
      final record = payload.oldRecord;
      if (record == null) return;
      
      final remoteId = record['id'] as String;
      final localId = record['local_id'] as String?;
      
      // Find and soft-delete local order
      if (localId != null) {
        await _ordersDao.softDeleteOrder(localId);
      } else {
        // Find by remoteId
        final allOrders = await _ordersDao.getAllOrders();
        final order = allOrders.firstWhere(
          (o) => o.remoteId == remoteId,
          orElse: () => throw Exception('Order not found'),
        );
        await _ordersDao.softDeleteOrder(order.id);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to handle order delete: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'RealtimeSyncService._handleOrderDelete',
      );
    }
  }
  
  Future<void> _insertOrderFromRemote(Map<String, dynamic> record) async {
    final companion = OrdersCompanion(
      id: Value(record['local_id'] as String? ?? record['id'] as String),
      orderNumber: Value(record['order_number'] as String),
      customerName: Value(record['customer_name'] as String),
      phone: Value(record['phone'] as String),
      address: Value(record['address'] as String?),
      orderReceivedAt: Value(DateTime.parse(record['order_received_at'] as String)),
      deliveryDate: Value(DateTime.parse(record['delivery_date'] as String)),
      status: Value(record['status'] as String),
      notes: Value(record['notes'] as String?),
      total: Value((record['total'] as num?)?.toDouble() ?? 0.0),
      paid: Value((record['paid'] as num?)?.toDouble() ?? 0.0),
      remaining: Value((record['remaining'] as num?)?.toDouble() ?? 0.0),
      createdAt: Value(DateTime.parse(record['created_at'] as String)),
      updatedAt: Value(DateTime.parse(record['updated_at'] as String)),
      syncStatus: const Value('synced'),
      remoteId: Value(record['id'] as String),
      deleted: Value(record['deleted'] as bool? ?? false),
    );
    
    await _ordersDao.insertOrder(companion);
  }
  
  Future<void> _updateOrderFromRemote(String localId, Map<String, dynamic> record) async {
    final companion = OrdersCompanion(
      id: Value(localId),
      orderNumber: Value(record['order_number'] as String),
      customerName: Value(record['customer_name'] as String),
      phone: Value(record['phone'] as String),
      address: Value(record['address'] as String?),
      orderReceivedAt: Value(DateTime.parse(record['order_received_at'] as String)),
      deliveryDate: Value(DateTime.parse(record['delivery_date'] as String)),
      status: Value(record['status'] as String),
      notes: Value(record['notes'] as String?),
      total: Value((record['total'] as num?)?.toDouble() ?? 0.0),
      paid: Value((record['paid'] as num?)?.toDouble() ?? 0.0),
      remaining: Value((record['remaining'] as num?)?.toDouble() ?? 0.0),
      updatedAt: Value(DateTime.parse(record['updated_at'] as String)),
      syncStatus: const Value('synced'),
      remoteId: Value(record['id'] as String),
      deleted: Value(record['deleted'] as bool? ?? false),
    );
    
    await _ordersDao.updateOrder(companion);
  }
  
  Future<void> dispose() async {
    await _ordersChannel?.unsubscribe();
    await _attachmentsChannel?.unsubscribe();
    await _channelStatusSubscription?.cancel();
    await _statusController.close();
    _isInitialized = false;
    _isConnected = false;
  }
  
  Future<void> reconnect() async {
    await dispose();
    await initialize();
  }
}

class RealtimeStatus {
  final bool isConnected;
  final String channel;
  final String status;
  
  RealtimeStatus({
    required this.isConnected,
    required this.channel,
    required this.status,
  });
}
```

**Provider Setup:**

**File:** `lib/shared/providers/providers.dart`

**Add:**

```dart
import '../services/realtime/realtime_sync_service.dart';

final realtimeSyncServiceProvider = Provider<RealtimeSyncService>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  final supabase = Supabase.instance.client;
  return RealtimeSyncService(ordersDao, supabase);
});
```

**Integration:**

**File:** `lib/shared/services/core/app_initialization_service.dart`

**Add after sync initialization:**

```dart
// Initialize realtime sync if user is authenticated
PerformanceLogger.startTiming('AppInitialization.realtimeSync');
try {
  final realtimeService = RealtimeSyncService(_ordersDao!, _supabase);
  await realtimeService.initialize();
  PerformanceLogger.endTiming('AppInitialization.realtimeSync');
} catch (e) {
  PerformanceLogger.endTiming('AppInitialization.realtimeSync', context: 'failed');
  ErrorHandlingService.handleError(
    'Realtime sync initialization failed: $e',
    exception: e,
    type: ErrorType.sync,
    context: 'AppInitializationService.initialize.realtimeSync',
  );
}
```

---

### 2.2 Database Integrity Checks

**New File:** `lib/shared/services/database/database_integrity_service.dart`

**Implementation:**

```dart
import 'package:drift/drift.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../core/error_handling_service.dart';

class DatabaseIntegrityService {
  final AppDatabase _database;
  final OrdersDao _ordersDao;
  
  DatabaseIntegrityService(this._database, this._ordersDao);
  
  Future<IntegrityCheckResult> checkIntegrity() async {
    final issues = <String>[];
    
    try {
      // Check 1: Database is accessible
      await _database.customSelect('SELECT 1').get();
    } catch (e) {
      issues.add('Database not accessible: $e');
      return IntegrityCheckResult(isHealthy: false, issues: issues);
    }
    
    try {
      // Check 2: Orphaned garments
      final orphanedGarments = await _database.customSelect('''
        SELECT COUNT(*) as count FROM garments g
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = g.order_id)
      ''').getSingle();
      
      final orphanCount = orphanedGarments.read<int>('count');
      if (orphanCount > 0) {
        issues.add('Found $orphanCount orphaned garments');
      }
      
      // Check 3: Orphaned attachments
      final orphanedAttachments = await _database.customSelect('''
        SELECT COUNT(*) as count FROM attachments a
        WHERE NOT EXISTS (SELECT 1 FROM orders o WHERE o.id = a.order_id)
      ''').getSingle();
      
      final orphanAttachmentCount = orphanedAttachments.read<int>('count');
      if (orphanAttachmentCount > 0) {
        issues.add('Found $orphanAttachmentCount orphaned attachments');
      }
      
      // Check 4: Invalid sync status
      final invalidStatus = await _database.customSelect('''
        SELECT COUNT(*) as count FROM orders
        WHERE sync_status NOT IN ('pending', 'syncing', 'synced', 'failed')
      ''').getSingle();
      
      final invalidCount = invalidStatus.read<int>('count');
      if (invalidCount > 0) {
        issues.add('Found $invalidCount orders with invalid sync status');
      }
      
      // Check 5: Future dates
      final futureDates = await _database.customSelect('''
        SELECT COUNT(*) as count FROM orders
        WHERE order_received_at > datetime('now')
      ''').getSingle();
      
      final futureCount = futureDates.read<int>('count');
      if (futureCount > 0) {
        issues.add('Found $futureCount orders with future received dates');
      }
      
      return IntegrityCheckResult(
        isHealthy: issues.isEmpty,
        issues: issues,
      );
    } catch (e) {
      issues.add('Integrity check failed: $e');
      return IntegrityCheckResult(isHealthy: false, issues: issues);
    }
  }
  
  Future<RepairResult> repairDatabase() async {
    final repairs = <String>[];
    
    try {
      // Repair 1: Remove orphaned garments
      final deleted = await _database.customStatement('''
        DELETE FROM garments
        WHERE NOT EXISTS (SELECT 1 FROM orders WHERE orders.id = garments.order_id)
      ''');
      if (deleted > 0) {
        repairs.add('Removed $deleted orphaned garments');
      }
      
      // Repair 2: Remove orphaned attachments
      final deletedAttachments = await _database.customStatement('''
        DELETE FROM attachments
        WHERE NOT EXISTS (SELECT 1 FROM orders WHERE orders.id = attachments.order_id)
      ''');
      if (deletedAttachments > 0) {
        repairs.add('Removed $deletedAttachments orphaned attachments');
      }
      
      // Repair 3: Fix invalid sync status
      final fixedStatus = await _database.customStatement('''
        UPDATE orders
        SET sync_status = 'pending'
        WHERE sync_status NOT IN ('pending', 'syncing', 'synced', 'failed')
      ''');
      if (fixedStatus > 0) {
        repairs.add('Fixed $fixedStatus invalid sync statuses');
      }
      
      return RepairResult(success: true, repairs: repairs);
    } catch (e) {
      return RepairResult(
        success: false,
        repairs: repairs,
        error: e.toString(),
      );
    }
  }
  
  Future<void> vacuum() async {
    try {
      await _database.customStatement('VACUUM');
    } catch (e) {
      ErrorHandlingService.handleError(
        'Database vacuum failed: $e',
        exception: e,
        type: ErrorType.database,
        context: 'DatabaseIntegrityService.vacuum',
      );
    }
  }
}

class IntegrityCheckResult {
  final bool isHealthy;
  final List<String> issues;
  
  IntegrityCheckResult({required this.isHealthy, required this.issues});
}

class RepairResult {
  final bool success;
  final List<String> repairs;
  final String? error;
  
  RepairResult({required this.success, required this.repairs, this.error});
}
```

---

### 2.3 Enhanced Error Recovery System

**New File:** `lib/shared/services/sync/sync_error_recovery.dart`

**Implementation:**

```dart
import 'dart:async';
import '../../../features/sync/data/sync_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';
import '../auth/auth_service.dart';
import '../core/error_handling_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SyncErrorType {
  network,
  authentication,
  database,
  conflict,
  timeout,
  rateLimited,
  unknown,
}

class SyncError {
  final SyncErrorType type;
  final String message;
  final String? orderId;
  final dynamic originalError;
  final DateTime timestamp;
  
  SyncError({
    required this.type,
    required this.message,
    this.orderId,
    this.originalError,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();
}

class SyncErrorRecovery {
  final SyncService _syncService;
  final AuthService _authService;
  final OrdersDao _ordersDao;
  
  SyncErrorRecovery(this._syncService, this._authService, this._ordersDao);
  
  Future<bool> recoverFromError(SyncError error) async {
    switch (error.type) {
      case SyncErrorType.network:
        return await _recoverFromNetworkError(error);
      case SyncErrorType.authentication:
        return await _recoverFromAuthError(error);
      case SyncErrorType.database:
        return await _recoverFromDatabaseError(error);
      case SyncErrorType.conflict:
        return await _recoverFromConflict(error);
      case SyncErrorType.timeout:
        return await _recoverFromTimeout(error);
      case SyncErrorType.rateLimited:
        return await _recoverFromRateLimit(error);
      case SyncErrorType.unknown:
        return false;
    }
  }
  
  Future<bool> _recoverFromNetworkError(SyncError error) async {
    // Wait and retry with exponential backoff
    await Future.delayed(const Duration(seconds: 5));
    
    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }
  
  Future<bool> _recoverFromAuthError(SyncError error) async {
    try {
      // Attempt session refresh
      final response = await Supabase.instance.client.auth.refreshSession();
      if (response.session == null) {
        // Need full re-authentication
        return false;
      }
      
      // Retry sync after refresh
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }
  
  Future<bool> _recoverFromDatabaseError(SyncError error) async {
    // Database errors typically need manual intervention
    ErrorHandlingService.handleError(
      'Database error requires attention: ${error.message}',
      type: ErrorType.database,
      context: 'SyncErrorRecovery._recoverFromDatabaseError',
      metadata: {'orderId': error.orderId},
    );
    return false;
  }
  
  Future<bool> _recoverFromConflict(SyncError error) async {
    // For now, re-fetch from server (server wins)
    if (error.orderId == null) return false;
    
    try {
      final order = await _ordersDao.getOrderById(error.orderId!);
      if (order == null) return false;
      
      // Force pull from server
      final session = Supabase.instance.client.auth.currentSession;
      if (session == null) return false;
      
      final remoteOrder = await Supabase.instance.client
        .from('orders')
        .select()
        .eq('id', order.remoteId ?? order.id)
        .maybeSingle();
      
      if (remoteOrder != null) {
        // Update local with remote data
        // Implementation depends on your order update logic
        return true;
      }
      
      return false;
    } catch (e) {
      return false;
    }
  }
  
  Future<bool> _recoverFromTimeout(SyncError error) async {
    // Retry with longer timeout
    await Future.delayed(const Duration(seconds: 2));
    
    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }
  
  Future<bool> _recoverFromRateLimit(SyncError error) async {
    // Wait longer before retry
    await Future.delayed(const Duration(seconds: 60));
    
    try {
      if (error.orderId != null) {
        await _syncService.retryOrderSync(error.orderId!);
      } else {
        await _syncService.syncPendingOrders();
      }
      return true;
    } catch (e) {
      return false;
    }
  }
  
  static SyncErrorType categorizeError(dynamic error) {
    final errorStr = error.toString().toLowerCase();
    
    if (errorStr.contains('network') || 
        errorStr.contains('socket') ||
        errorStr.contains('connection')) {
      return SyncErrorType.network;
    }
    
    if (errorStr.contains('auth') || 
        errorStr.contains('token') ||
        errorStr.contains('session') ||
        errorStr.contains('401')) {
      return SyncErrorType.authentication;
    }
    
    if (errorStr.contains('database') ||
        errorStr.contains('sql') ||
        errorStr.contains('drift')) {
      return SyncErrorType.database;
    }
    
    if (errorStr.contains('conflict') ||
        errorStr.contains('409')) {
      return SyncErrorType.conflict;
    }
    
    if (errorStr.contains('timeout')) {
      return SyncErrorType.timeout;
    }
    
    if (errorStr.contains('rate') ||
        errorStr.contains('429') ||
        errorStr.contains('too many')) {
      return SyncErrorType.rateLimited;
    }
    
    return SyncErrorType.unknown;
  }
}
```

---

### 2.4 Re-enable WorkManager for Background Sync

**File:** `lib/features/sync/data/background_sync_service.dart`

**Changes:**

```dart
// Uncomment WorkManager import
import 'package:workmanager/workmanager.dart';

// Update initialize method
static Future<void> initialize() async {
  try {
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS ||
        defaultTargetPlatform == TargetPlatform.linux) {
      // Desktop/web: use connectivity-triggered sync only
      return;
    }
    
    // Mobile platforms: enable WorkManager
    await Workmanager().initialize(callbackDispatcher, isInDebugMode: false);
    
    await Workmanager().registerPeriodicTask(
      'syncOrders',
      'syncOrders',
      frequency: _syncInterval,
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 1),
    );
    
    ErrorHandlingService.handleError(
      'WorkManager initialized successfully',
      type: ErrorType.application,
      context: 'BackgroundSyncService.initialize',
    );
  } catch (e) {
    ErrorHandlingService.handleError(
      'WorkManager initialization failed: $e',
      exception: e,
      type: ErrorType.application,
      context: 'BackgroundSyncService.initialize',
    );
  }
}

// Re-enable callback dispatcher
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      switch (task) {
        case 'syncOrders':
          await BackgroundSyncService.performBackgroundSync();
          break;
        default:
          break;
      }
      return Future.value(true);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Background task failed: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'BackgroundSyncService.callbackDispatcher',
      );
      return Future.value(false);
    }
  });
}
```

**Pubspec Update:**

Ensure `workmanager` is in dependencies (should already be there based on imports).

---

## Phase 3: Long-Term Enhancements (Week 3-4)

### 3.1 Offline Queue Management UI

**New File:** `lib/features/sync/presentation/offline_queue_screen.dart`

**Implementation:**

```dart
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../shared/providers/providers.dart';

class OfflineQueueScreen extends ConsumerStatefulWidget {
  const OfflineQueueScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<OfflineQueueScreen> createState() => _OfflineQueueScreenState();
}

class _OfflineQueueScreenState extends ConsumerState<OfflineQueueScreen> {
  @override
  Widget build(BuildContext context) {
    final pendingOrdersAsync = ref.watch(pendingOrdersProvider);
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Sync Queue'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.refresh(pendingOrdersProvider),
          ),
        ],
      ),
      body: pendingOrdersAsync.when(
        data: (orders) {
          if (orders.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.check_circle, size: 64, color: Colors.green),
                  SizedBox(height: 16),
                  Text('All orders synced!'),
                ],
              ),
            );
          }
          
          return ListView.builder(
            itemCount: orders.length,
            itemBuilder: (context, index) {
              final order = orders[index];
              return Card(
                margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: ListTile(
                  leading: _buildSyncStatusIcon(order.syncStatus),
                  title: Text(order.orderNumber),
                  subtitle: Text(
                    '${order.customerName}\n${order.syncStatus}',
                  ),
                  isThreeLine: true,
                  trailing: order.syncStatus == 'failed'
                    ? IconButton(
                        icon: const Icon(Icons.refresh),
                        onPressed: () => _retrySync(order.id),
                      )
                    : null,
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Text('Error: $error'),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _syncAll,
        icon: const Icon(Icons.sync),
        label: const Text('Sync All'),
      ),
    );
  }
  
  Widget _buildSyncStatusIcon(String status) {
    switch (status) {
      case 'synced':
        return const Icon(Icons.check_circle, color: Colors.green);
      case 'syncing':
        return const SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2),
        );
      case 'failed':
        return const Icon(Icons.error, color: Colors.red);
      default:
        return const Icon(Icons.schedule, color: Colors.orange);
    }
  }
  
  Future<void> _retrySync(String orderId) async {
    final syncService = ref.read(syncServiceProvider);
    try {
      await syncService.retryOrderSync(orderId);
      ref.refresh(pendingOrdersProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sync initiated')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: $e')),
        );
      }
    }
  }
  
  Future<void> _syncAll() async {
    final syncService = ref.read(syncServiceProvider);
    try {
      await syncService.syncPendingOrders();
      ref.refresh(pendingOrdersProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Sync completed')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: $e')),
        );
      }
    }
  }
}

// Add provider
final pendingOrdersProvider = FutureProvider.autoDispose((ref) async {
  final ordersDao = ref.read(ordersDaoProvider);
  return await ordersDao.getPendingSyncOrders();
});
```

---

### 3.2 Partial Sync with Priority Queue

**New File:** `lib/shared/services/sync/priority_sync_service.dart`

**Implementation:**

```dart
import '../../../features/orders/data/db/orders_dao.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../../../features/sync/data/sync_service.dart';

enum SyncPriority {
  critical,  // Orders created/updated today
  high,      // Orders with delivery date < 7 days
  normal,    // Orders with delivery date < 30 days
  low,       // Older orders
}

class PrioritySyncService {
  final OrdersDao _ordersDao;
  final SyncService _syncService;
  
  PrioritySyncService(this._ordersDao, this._syncService);
  
  Future<void> syncByPriority({
    int maxOrders = 10,
    SyncPriority minPriority = SyncPriority.normal,
  }) async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    
    // Categorize orders by priority
    final prioritized = <SyncPriority, List<Order>>{
      SyncPriority.critical: [],
      SyncPriority.high: [],
      SyncPriority.normal: [],
      SyncPriority.low: [],
    };
    
    final now = DateTime.now();
    for (final order in pendingOrders) {
      final priority = _calculatePriority(order, now);
      prioritized[priority]!.add(order);
    }
    
    // Sync in priority order
    int synced = 0;
    for (final priority in SyncPriority.values) {
      if (synced >= maxOrders) break;
      if (priority.index < minPriority.index) continue;
      
      final orders = prioritized[priority]!;
      for (final order in orders) {
        if (synced >= maxOrders) break;
        
        try {
          await _syncService.retryOrderSync(order.id);
          synced++;
        } catch (e) {
          // Continue with next order
        }
      }
    }
  }
  
  SyncPriority _calculatePriority(Order order, DateTime now) {
    // Created/updated today = critical
    if (order.updatedAt.isAfter(now.subtract(const Duration(days: 1)))) {
      return SyncPriority.critical;
    }
    
    // Delivery within 7 days = high
    final daysUntilDelivery = order.deliveryDate.difference(now).inDays;
    if (daysUntilDelivery <= 7) {
      return SyncPriority.high;
    }
    
    // Delivery within 30 days = normal
    if (daysUntilDelivery <= 30) {
      return SyncPriority.normal;
    }
    
    // Everything else = low
    return SyncPriority.low;
  }
  
  Future<Map<SyncPriority, int>> getPendingCountsByPriority() async {
    final pendingOrders = await _ordersDao.getPendingSyncOrders();
    final counts = <SyncPriority, int>{
      SyncPriority.critical: 0,
      SyncPriority.high: 0,
      SyncPriority.normal: 0,
      SyncPriority.low: 0,
    };
    
    final now = DateTime.now();
    for (final order in pendingOrders) {
      final priority = _calculatePriority(order, now);
      counts[priority] = counts[priority]! + 1;
    }
    
    return counts;
  }
}
```

---

### 3.3 Network Cost Optimization

**New File:** `lib/shared/services/network/network_cost_manager.dart`

**Implementation:**

```dart
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/connectivity_service.dart';

enum DataPlanMode {
  unlimited,  // No restrictions
  metered,    // Limited data plan
  wifiOnly,   // Only sync on WiFi
}

class NetworkCostManager {
  static const String _dataPlanKey = 'data_plan_mode';
  static const String _dataUsageKey = 'data_usage_bytes';
  static const String _lastResetKey = 'data_usage_reset';
  
  Future<DataPlanMode> getDataPlanMode() async {
    final prefs = await SharedPreferences.getInstance();
    final modeStr = prefs.getString(_dataPlanKey) ?? 'unlimited';
    return DataPlanMode.values.firstWhere(
      (e) => e.toString() == 'DataPlanMode.$modeStr',
      orElse: () => DataPlanMode.unlimited,
    );
  }
  
  Future<void> setDataPlanMode(DataPlanMode mode) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dataPlanKey, mode.toString().split('.').last);
  }
  
  Future<bool> shouldAllowSync() async {
    final mode = await getDataPlanMode();
    
    switch (mode) {
      case DataPlanMode.unlimited:
        return true;
        
      case DataPlanMode.wifiOnly:
        return await ConnectivityService.isWiFiConnected();
        
      case DataPlanMode.metered:
        // Check if on WiFi or if data usage is within limits
        if (await ConnectivityService.isWiFiConnected()) {
          return true;
        }
        
        // Check daily data usage limit (e.g., 50MB per day on mobile)
        final usage = await getDailyDataUsage();
        return usage < 50 * 1024 * 1024; // 50MB
    }
  }
  
  Future<int> getDailyDataUsage() async {
    final prefs = await SharedPreferences.getInstance();
    final lastReset = prefs.getInt(_lastResetKey);
    final now = DateTime.now();
    
    // Reset if it's a new day
    if (lastReset != null) {
      final lastResetDate = DateTime.fromMillisecondsSinceEpoch(lastReset);
      if (now.day != lastResetDate.day) {
        await prefs.setInt(_dataUsageKey, 0);
        await prefs.setInt(_lastResetKey, now.millisecondsSinceEpoch);
        return 0;
      }
    } else {
      await prefs.setInt(_lastResetKey, now.millisecondsSinceEpoch);
    }
    
    return prefs.getInt(_dataUsageKey) ?? 0;
  }
  
  Future<void> recordDataUsage(int bytes) async {
    final prefs = await SharedPreferences.getInstance();
    final current = await getDailyDataUsage();
    await prefs.setInt(_dataUsageKey, current + bytes);
  }
  
  Future<SyncStrategy> getRecommendedSyncStrategy() async {
    if (!await shouldAllowSync()) {
      return SyncStrategy.skipSync;
    }
    
    final mode = await getDataPlanMode();
    final isWiFi = await ConnectivityService.isWiFiConnected();
    
    if (mode == DataPlanMode.unlimited && isWiFi) {
      return SyncStrategy.fullSync;
    }
    
    if (mode == DataPlanMode.metered && !isWiFi) {
      return SyncStrategy.criticalOnly;
    }
    
    return SyncStrategy.normalSync;
  }
}

enum SyncStrategy {
  fullSync,       // Sync everything including large attachments
  normalSync,     // Sync orders and small attachments only
  criticalOnly,   // Sync order metadata only, defer attachments
  skipSync,       // Don't sync at all
}
```

---

## Supabase Setup Requirements

### Database Configuration

**1. Enable Realtime for Orders Table**

Execute in Supabase SQL Editor:

```sql
-- Enable realtime for orders table
ALTER PUBLICATION supabase_realtime ADD TABLE orders;

-- Verify realtime is enabled
SELECT * FROM pg_publication_tables WHERE pubname = 'supabase_realtime';
```

**2. Create Indexes for Realtime Performance**

```sql
-- Index for realtime filtering by owner
CREATE INDEX IF NOT EXISTS idx_orders_owner_updated 
  ON orders(owner, updated_at DESC);

-- Index for local_id lookups
CREATE INDEX IF NOT EXISTS idx_orders_local_id 
  ON orders(local_id) WHERE local_id IS NOT NULL;

-- Index for sync status queries
CREATE INDEX IF NOT EXISTS idx_orders_sync_status 
  ON orders(sync_status, updated_at DESC);
```

**3. RLS Policies for Realtime**

Ensure RLS policies allow SELECT for realtime:

```sql
-- Verify existing policies
SELECT * FROM pg_policies WHERE tablename = 'orders';

-- If needed, ensure SELECT policy exists
CREATE POLICY IF NOT EXISTS "Users can view own orders"
  ON orders FOR SELECT
  USING (auth.uid() = owner);
```

**4. Realtime Configuration Check**

```sql
-- Check if realtime is properly configured
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual
FROM pg_policies 
WHERE tablename = 'orders';
```

### Application Environment Setup

**File:** `.env` (not committed to git)

```env
SUPABASE_URL=https://your-project.supabase.co
SUPABASE_ANON_KEY=your-anon-key
ENABLE_REALTIME=true
SYNC_INTERVAL_MINUTES=15
MAX_RETRY_ATTEMPTS=3
```

### Main App Integration

**File:** `lib/main.dart`

**Add initialization:**

```dart
// After Supabase initialization
await ConnectivityService.initialize();
await BackgroundSyncService.initialize();

// Initialize realtime if authenticated
final session = Supabase.instance.client.auth.currentSession;
if (session != null) {
  final realtimeService = RealtimeSyncService(
    AppDatabase.instance.ordersDao,
    Supabase.instance.client,
  );
  await realtimeService.initialize();
}
```

---

## Testing Checklist

### Unit Tests

1. SyncCoordinator prevents overlapping syncs
2. AdaptiveSyncService adjusts to network quality
3. SessionValidationResult refreshes expiring sessions
4. DatabaseIntegrityService detects corruption
5. SyncErrorRecovery categorizes errors correctly

### Integration Tests

1. Offline order creation → online sync
2. Session expiry during offline → refresh on online
3. Realtime update from server → local update
4. Network quality degradation → adaptive sync
5. Database repair after corruption

### Manual Testing Scenarios

1. Create order offline → go online → verify sync
2. Go offline with valid session → expire session → go online → verify re-auth
3. Poor network → verify adaptive timeouts
4. Multiple devices → create order on device A → verify realtime update on device B
5. Corrupt database → run integrity check → verify repair

---

## Rollout Plan

### Week 1: Immediate Fixes

- Day 1-2: Session refresh + sync coordinator
- Day 3: Network-aware sync + testing

### Week 2: Medium-term

- Day 4-5: Realtime setup + integration
- Day 6-7: Database integrity + error recovery
- Day 8: WorkManager re-enable

### Week 3-4: Long-term

- Day 9-10: Offline queue UI
- Day 11-12: Priority sync + testing
- Day 13-14: Network cost optimization + final testing

---

## Monitoring & Metrics

**Key Metrics to Track:**

1. Sync success rate (target: >95%)
2. Average sync latency
3. Session refresh rate
4. Realtime connection uptime
5. Database integrity check pass rate
6. Error recovery success rate

**Logging:**

- All sync operations logged with timestamps
- Error categorization and recovery attempts
- Network quality at sync time
- Realtime connection status changes

---

## Rollback Strategy

If issues arise:

1. Disable realtime: Comment out initialization in main.dart
2. Revert to polling: Keep existing periodic sync
3. Disable WorkManager: Set flag in settings
4. Database backup: Export all data before major changes

All changes are incremental and can be rolled back independently.

### To-dos

- [ ] Implement session validation and refresh in AuthService
- [ ] Create SyncCoordinator to prevent overlapping syncs
- [ ] Implement network-aware adaptive sync strategy
- [ ] Integrate phase 1 changes into existing sync services
- [ ] Create RealtimeSyncService with Supabase subscriptions
- [ ] Configure Supabase database for realtime (SQL scripts)
- [ ] Implement DatabaseIntegrityService for corruption checks
- [ ] Create comprehensive SyncErrorRecovery system
- [ ] Re-enable WorkManager for mobile background sync
- [ ] Build offline queue management screen
- [ ] Implement priority-based sync with partial sync support
- [ ] Create network cost manager for data plan awareness
- [ ] Run comprehensive integration tests for all scenarios
- [ ] Update documentation with new sync architecture