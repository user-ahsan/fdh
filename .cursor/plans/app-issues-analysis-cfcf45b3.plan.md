<!-- cfcf45b3-a8e1-4dd2-a96e-b528d9f197f8 6c5013a2-aede-442f-8594-65d12029ea0d -->
# Comprehensive App Issues & Potential Errors Analysis

## Overview

This analysis identifies issues across the app based on code examination of database operations, sync services, providers, UI widgets, and error handling patterns.

---

## CRITICAL ISSUES

### 1. Database Integrity Check Queries Non-Existent Table

**Location**: `lib/shared/services/database/database_integrity_service.dart` (lines 20-28, 71-75)

**Problem**: The integrity check queries a `garments` table that no longer exists. The app migrated from a separate garments table to storing garments as JSON in the orders table.

**Impact**: Database integrity checks fail on every run, preventing proper database health monitoring.

**Risk Level**: HIGH - Affects database maintenance and corruption detection

**Existing Plan**: `.cursor/plans/fix-database-integrity-checks-6b164a0d.plan.md` addresses this

---

### 2. Self-Heal Migrations Reference Deleted Table

**Location**: `lib/features/orders/data/db/app_database.dart` (lines 273-416, specifically line 275)

**Problem**: The `_performSelfHealMigrations` method includes `'garments'` in the tables array and tries to check/add columns to a non-existent table.

**Impact**: Self-heal migrations fail, potentially blocking app startup or causing repeated errors.

**Risk Level**: HIGH - Can prevent app initialization

**Code Reference**:

```dart
final tables = ['garments', 'orders', 'attachments'];  // Line 275
// Should be: final tables = ['orders', 'attachments'];
```

---

### 3. Potential Null Safety Issue in Garment Deserialization

**Location**: `lib/shared/models/order.dart` (lines 297-330)

**Problem**: While the code has fallback handling, there's extensive try-catch nesting that could mask errors. The default fallback to `GarmentType.other.id` is good, but errors during deserialization are silently swallowed.

**Impact**: Corrupted garment data might not be properly logged or recovered.

**Risk Level**: MEDIUM - Data integrity concern

---

### 4. Missing Error Parameter in ErrorHandlingService.handleError

**Location**: `lib/shared/services/core/error_handling_service.dart` (line 62-69)

**Problem**: The `handleError` method signature is incomplete - first parameter appears to be missing based on the usage pattern in the codebase.

**Code Reference**:

```62:69:lib/shared/services/core/error_handling_service.dart
static void handleError(
  
  Object? exception,
  StackTrace? stackTrace,
  ErrorType type = ErrorType.application,
  String? context,
  Map<String, dynamic>? metadata,
) {
```

**Impact**: Compilation error or missing message parameter

**Risk Level**: CRITICAL if causes compilation failure

---

## MEMORY MANAGEMENT ISSUES

### 5. Stream Controllers Not Always Disposed

**Location**: `lib/shared/services/core/connectivity_service.dart` (lines 32-40)

**Problem**: Multiple broadcast `StreamController` instances are created but disposal is not shown in the visible code sections.

**Affected Controllers**:

- `_connectionController` (line 32-33)
- `_errorController` (line 39-40)  
- `_networkTypeChangeController` (line 44-46)

**Impact**: Memory leaks if service lives for app lifetime but controllers accumulate listeners

**Risk Level**: MEDIUM - Memory leak over time

---

### 6. Timer Leaks in Connectivity Service

**Location**: `lib/shared/services/core/connectivity_service.dart` (lines 21-22)

**Problem**: Static timers `_syncTimer` and `_pollTimer` might not be cancelled properly in all teardown scenarios.

**Impact**: Background timers continue running, consuming CPU and battery

**Risk Level**: MEDIUM - Resource leak

---

## ASYNC/MOUNTED CHECK ISSUES

### 7. setState in async callback without mounted check

**Location**: `lib/main.dart` (lines 604-616)

**Problem**: In the `authState.whenData` callback, `setState` is called within an async callback without checking if the widget is still mounted first.

**Code Reference**:

```604:616:lib/main.dart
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
```

**Risk Level**: LOW - Has mounted checks but the async keyword is suspicious

---

### 8. Delayed Callbacks Without Mounted Checks

**Location**: `lib/main.dart` (lines 328-334, 337-383)

**Problem**: `Future.delayed` callbacks check `mounted` before executing, but the pattern could be improved with cancellable timers.

**Impact**: Minor - operations execute when widget might be disposed

**Risk Level**: LOW - Already has mounted checks

---

## PROVIDER & STATE MANAGEMENT ISSUES

### 9. Auto-Dispose Providers May Cause Unnecessary Rebuilds

**Location**: `lib/shared/providers/providers.dart` (lines 398-406)

**Problem**: `orderByIdProvider` uses `autoDispose`, which means it gets disposed when not watched, then re-fetches data when watched again.

**Code Reference**:

```398:406:lib/shared/providers/providers.dart
final orderByIdProvider = FutureProvider.autoDispose
    .family<models.Order?, String>((ref, orderId) async {
      ref.onDispose(() {
        print('[Provider] Disposing orderByIdProvider for: $orderId');
      });

      final ordersDao = ref.read(ordersDaoProvider);
      return await ordersDao.getOrderByIdWithGarments(orderId);
    });
```

**Impact**: Repeated database queries when navigating back and forth

**Risk Level**: LOW - Performance optimization opportunity

---

### 10. Stream Provider Throttling Might Drop Important Updates

**Location**: `lib/shared/providers/providers.dart` (lines 286-321)

**Problem**: Stream providers throttle emissions to 500ms. If multiple important changes happen within 500ms, some are skipped.

**Impact**: UI might not reflect the latest data immediately

**Risk Level**: LOW - Trade-off for performance

---

## SYNC & DATA CONSISTENCY ISSUES

### 11. JSON Double-Encoding Risk

**Location**: Multiple locations in sync services

**Problem**: Measurements and garments can be double-JSON-encoded when syncing, as noted in the existing plan.

**Locations**:

- `lib/shared/services/realtime/realtime_sync_service.dart` (lines 466-475)
- Sync operations throughout the codebase

**Impact**: Corrupted data that can't be decoded

**Risk Level**: MEDIUM - Data corruption

---

### 12. Retry Logic Might Fail-Fast Too Aggressively

**Location**: `lib/features/sync/data/sync_service.dart` (lines 670-712)

**Problem**: RLS policy violations (PGRST301) fail immediately without retry, but temporary RLS issues might resolve on retry.

**Code Reference**:

```686:709:lib/features/sync/data/sync_service.dart
if (e is PostgrestException) {
  final code = e.code;
  // 42804 = type mismatch, 42P01 = table doesn't exist, 42703 = column doesn't exist
  // 42P07 = duplicate key, PGRST301 = RLS policy violation
  // These are schema/permission errors that won't be fixed by retrying
  if (code == '42804' ||
      code == '42P01' ||
      code == '42703' ||
      code == '42P07' ||
      code == 'PGRST301') {
    ErrorHandlingService.handleError(
      'Schema/permission error detected (code $code), failing immediately without retry: ${e.message}',
      exception: e,
      type: ErrorType.sync,
      context: context ?? 'SyncService._retryWithBackoff',
      metadata: {
        'errorCode': code,
        'message': e.message,
        'isRLSError': code == 'PGRST301',
      },
    );
    rethrow;
  }
}
```

**Impact**: Transient RLS errors might not recover

**Risk Level**: LOW - Policy violations are usually permanent

---

## UI/UX ISSUES

### 13. Order Detail Screen Has Known Garments Display Bug

**Location**: `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`

**Status**: Fix already planned in `.cursor/plans/fix-order-garments-display-bug-c780a137.plan.md`

**Problem**: Garments don't display immediately due to type mismatch between provider and UI expectations.

**Risk Level**: HIGH - User-visible bug

---

### 14. Missing Context.mounted Checks in Async Operations

**Location**: Throughout UI code, especially in `order_detail_screen.dart`

**Problem**: Some async operations show SnackBars without checking `context.mounted`.

**Impact**: Potential crashes when showing UI elements after navigation

**Risk Level**: MEDIUM - User experience

---

## PERFORMANCE ISSUES

### 15. Slow Database Queries Not Optimized

**Location**: `lib/features/orders/data/db/orders_dao.dart` (lines 1202-1213)

**Problem**: Query performance warnings logged but no automatic optimization or indexing applied.

**Code Reference**:

```1202:1213:lib/features/orders/data/db/orders_dao.dart
// Log warning for slow queries
if (duration.inMilliseconds > 100) {
  DetailedLogger.warning(
    'Slow getAllOrders query detected',
    metadata: {
      'duration_ms': duration.inMilliseconds,
      'result_count': result.length,
      'limit': limit,
      'offset': offset,
    },
  );
}
```

**Impact**: Sluggish UI when loading order lists

**Risk Level**: LOW - Mostly monitored, not fixed

---

### 16. Multiple Service Initializations on Every App Start

**Location**: `lib/main.dart` (lines 248-386)

**Problem**: Services are re-initialized even if already initialized, no persistent initialization state.

**Impact**: Slow app startup (5+ seconds of deferred initialization)

**Risk Level**: MEDIUM - User experience

---

## ERROR HANDLING GAPS

### 17. Silent Corruption in Garment Decoding

**Location**: `lib/features/orders/data/db/orders_dao.dart` (lines 598-616)

**Problem**: Failed garment parsing logs warning but continues, potentially showing incomplete garment lists to user.

**Code Reference**:

```604:614:lib/features/orders/data/db/orders_dao.dart
} catch (e) {
  corruptedGarments.add(i);
  DetailedLogger.warning(
    'Failed to decode garment at index $i',
    metadata: {
      'index': i,
      'garmentData': decoded[i].toString(),
      'error': e.toString(),
    },
  );
}
```

**Impact**: User sees fewer garments than expected with no warning

**Risk Level**: MEDIUM - Silent data loss

---

### 18. Database Error Re-throwing Without User Notification

**Location**: `lib/features/orders/data/db/app_database.dart` (lines 182-192)

**Problem**: `safeExecute` logs errors but rethrows them, potentially crashing the calling code without user-friendly messaging.

**Code Reference**:

```182:192:lib/features/orders/data/db/app_database.dart
Future<T> safeExecute<T>(Future<T> Function() operation) async {
  try {
    return await operation();
  } catch (e) {
    // Log error but don't crash the app
    if (kDebugMode) {
      print('Database error: $e');
    }
    rethrow;
  }
}
```

**Impact**: Poor error UX

**Risk Level**: LOW - Comment is misleading

---

## RECOMMENDATIONS SUMMARY

**Immediate Action Required**:

1. Fix database integrity service to remove garments table references
2. Fix self-heal migrations table list
3. Fix ErrorHandlingService.handleError signature
4. Implement existing plan for order garments display bug

**Should Fix Soon**:

5. Add disposal for stream controllers in ConnectivityService
6. Cancel timers properly in service teardowns
7. Improve user feedback for silent garment corruption
8. Add context.mounted checks before all async UI operations

**Performance Optimizations**:

9. Consider database indexing for slow queries
10. Cache provider data more aggressively
11. Reduce service initialization overhead

**Nice to Have**:

12. Improve error messaging in database operations
13. Add telemetry for tracking which errors occur most often
14. Implement graceful degradation for partial data corruption

---

## Notes

- Many issues have comprehensive error handling already in place
- The codebase has good defensive programming patterns
- Most critical issues are in database schema migration logic
- Existing plans address some of the identified issues

### To-dos

- [ ] Remove garments table references from database integrity service (lines 20-28, 71-75)
- [ ] Update _performSelfHealMigrations to exclude garments table from tables array
- [ ] Add missing message parameter to ErrorHandlingService.handleError method signature
- [ ] Execute existing plan for order garments display bug
- [ ] Add proper disposal for ConnectivityService stream controllers
- [ ] Ensure all timers in ConnectivityService are cancelled on disposal
- [ ] Show user notification when garments fail to decode instead of silent skip
- [ ] Add context.mounted checks before all async SnackBar displays in UI code