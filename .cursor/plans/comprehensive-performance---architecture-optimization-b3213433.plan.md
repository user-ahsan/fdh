<!-- b3213433-8556-43a0-b692-3e98d31496c4 da31d5c4-53ab-4fab-9bf8-bd247f4fb9c7 -->
# Comprehensive Performance & Architecture Optimization

## Overview

Complete transformation from performance bottlenecks to production-ready architecture with enhanced Riverpod state management, memory optimization, and scalable patterns.

**Current Issues:**

- Startup: 1681ms (target: <800ms)
- Frame drops: 191 frames skipped
- Connectivity: 898ms blocking sync
- Memory leaks from providers
- Inefficient state management

---

## Phase 1: Critical Performance Fixes (Week 1-2)

### 1.1 Optimize Connectivity Service

**File:** `lib/shared/services/core/connectivity_service.dart`

**Changes:**

- Line 292: Increase cache from 10s → 30s
- Line 304: Reduce timeout from 500ms → 300ms  
- Line 354: Reduce fallback from 1s → 500ms
```dart
// Line 292: Increase cache duration
if (_cachedReachability != null &&
    _lastReachabilityCheck != null &&
    now.difference(_lastReachabilityCheck!) <
        const Duration(seconds: 30)) {  // Changed from 10
  return _cachedReachability!;
}

// Line 304: Faster timeout
.timeout(const Duration(milliseconds: 300))

// Line 354: Faster fallback
const Duration(milliseconds: 500)
```


### 1.2 Defer Background Sync

**File:** `lib/main.dart`

**Changes:**

- Lines 324-329: Delay initialization to after UI stabilizes
- Line 188: Increase splash from 300ms → 500ms
```dart
// Defer background services until UI is stable
Future.delayed(const Duration(seconds: 5), () {
  if (mounted) {
    _initializeBackgroundServices();
  }
});

// Line 188: Smoother first render
Future.delayed(const Duration(milliseconds: 500), () {
```


### 1.3 Optimize Background Sync

**File:** `lib/features/sync/data/background_sync_service.dart`

**Changes:**

- Line 32: Increase init cache from 5 → 10 minutes
- Line 81: Increase WorkManager delay from 2 → 5 minutes
- Add startup phase guard (lines 282+)
```dart
// Line 32: Longer initialization cache
if (elapsed.inMinutes < 10) {  // Changed from 5

// Line 81: Later initial sync
initialDelay: const Duration(minutes: 5),  // Changed from 2

// Add after line 282: Startup guard
if (_isStartupPhase) {
  print('[BackgroundSyncService] Startup phase, skipping sync');
  return;
}

// Add method to mark startup complete
static void markStartupComplete() {
  _isStartupPhase = false;
  print('[BackgroundSyncService] Startup phase complete, syncs enabled');
}
```


### 1.4 Optimize Sync Operations

**File:** `lib/shared/services/orders/order_service.dart`

**Changes:**

- Line 164: Reduce timeout from 10s → 5s
- Make sync fully fire-and-forget
```dart
// Line 164: Faster failure detection
Future.microtask(
  () => _syncService.syncPendingOrdersWithResult(),
).timeout(const Duration(seconds: 5)).catchError((e) {
  // Log but don't block
});
```


**Expected Results:**

- Startup: 1681ms → ~800ms
- Frame drops: Reduced by 90%
- Connectivity: 898ms → 50-200ms (cached)

---

## Phase 2: Memory Management & Provider Optimization (Week 3-4)

### 2.1 Add Auto-Dispose to Providers

**File:** `lib/shared/providers/providers.dart`

**Create new optimized providers file:**

```dart
// Add auto-dispose to prevent memory leaks
final orderByIdProvider = FutureProvider.autoDispose.family<Order?, String>((ref, orderId) async {
  ref.onDispose(() {
    print('[Provider] Disposing order: $orderId');
  });
  
  final ordersDao = ref.read(ordersDaoProvider);
  return await ordersDao.getOrderById(orderId);
});

// Optimized attachments with auto-dispose
final attachmentsPreviewProvider = FutureProvider.autoDispose.family<List<Attachment>, String>((
  ref,
  orderId,
) async {
  final ordersDao = ref.read(ordersDaoProvider);
  final all = await ordersDao.getAttachmentsForOrder(orderId);
  if (all.isEmpty) return const <Attachment>[];
  final limit = all.length < 3 ? all.length : 3;
  return all.sublist(0, limit);
});

// Garment count with auto-dispose
final garmentCountProvider = FutureProvider.autoDispose.family<int, String>((
  ref,
  orderId,
) async {
  final ordersDao = ref.read(ordersDaoProvider);
  final garments = await ordersDao.getGarmentsForOrder(orderId);
  return garments.length;
});
```

### 2.2 Implement Smart Caching

**New File:** `lib/shared/providers/cached_providers.dart`

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';

// Cache manager for providers
class ProviderCache<T> {
  T? _data;
  DateTime? _cacheTime;
  final Duration _ttl;
  
  ProviderCache(this._ttl);
  
  bool get isValid {
    if (_data == null || _cacheTime == null) return false;
    return DateTime.now().difference(_cacheTime!) < _ttl;
  }
  
  T? get data => isValid ? _data : null;
  
  void update(T value) {
    _data = value;
    _cacheTime = DateTime.now();
  }
  
  void clear() {
    _data = null;
    _cacheTime = null;
  }
}

// Cached orders provider with 5-minute TTL
final orderCacheProvider = StateProvider<ProviderCache<List<Order>>>((ref) {
  return ProviderCache(const Duration(minutes: 5));
});

// Smart cached orders provider
final cachedOrdersProvider = FutureProvider.autoDispose<List<Order>>((ref) async {
  final cache = ref.watch(orderCacheProvider);
  
  // Return cached data if valid
  if (cache.data != null) {
    return cache.data!;
  }
  
  // Fetch fresh data
  final ordersDao = ref.read(ordersDaoProvider);
  final freshData = await ordersDao.getAllOrders();
  
  // Update cache
  ref.read(orderCacheProvider.notifier).update((state) {
    state.update(freshData);
    return state;
  });
  
  return freshData;
});
```

### 2.3 Optimize Stream Providers

**File:** `lib/shared/providers/providers.dart`

**Update existing stream providers:**

```dart
// Optimize active orders stream with throttling
final activeOrdersStreamProvider = StreamProvider.autoDispose<List<Order>>((ref) async* {
  final dbInitialized = await ref.watch(databaseInitializedProvider.future);
  if (!dbInitialized) {
    yield <Order>[];
    return;
  }

  final ordersDao = ref.read(ordersDaoProvider);
  List<Order>? previousOrders;
  DateTime? lastEmit;

  await for (final orders in ordersDao.watchActiveOrders()) {
    // Throttle emissions to 500ms
    final now = DateTime.now();
    if (lastEmit != null && now.difference(lastEmit) < const Duration(milliseconds: 500)) {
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
});
```

### 2.4 Add Memory Monitoring

**New File:** `lib/shared/services/core/memory_manager.dart`

```dart
import 'dart:io';
import 'package:flutter/foundation.dart';

class MemoryManager {
  static int get currentMemoryUsage {
    if (kIsWeb) return 0;
    return ProcessInfo.currentRss ~/ 1024; // KB
  }
  
  static void logMemoryUsage(String context) {
    final usage = currentMemoryUsage;
    print('[Memory] $context: ${usage}KB');
    
    if (usage > 500000) { // 500MB
      print('[Memory] WARNING: High memory usage detected!');
    }
  }
  
  static Future<void> performGarbageCollection() async {
    // Trigger GC by creating temporary objects
    List.generate(1000, (i) => i);
    await Future.delayed(const Duration(milliseconds: 100));
  }
}
```

**Expected Results:**

- Memory leaks eliminated
- Provider cleanup automatic
- Reduced memory footprint by 30-40%

---

## Phase 3: Architecture Enhancement (Week 5-8)

### 3.1 Implement Repository Pattern

**New File:** `lib/shared/repositories/base_repository.dart`

```dart
abstract class BaseRepository<T, ID> {
  Future<T?> getById(ID id);
  Future<List<T>> getAll({Map<String, dynamic>? filters});
  Future<T> create(T entity);
  Future<T> update(ID id, T entity);
  Future<void> delete(ID id);
  Stream<List<T>> watch({Map<String, dynamic>? filters});
}
```

**New File:** `lib/shared/repositories/order_repository.dart`

```dart
import 'base_repository.dart';
import '../models/order.dart';
import '../../features/orders/data/db/app_database.dart';
import '../../features/orders/data/db/orders_dao.dart';

class OrderRepository implements BaseRepository<Order, String> {
  final OrdersDao _dao;
  
  OrderRepository(this._dao);
  
  @override
  Future<Order?> getById(String id) async {
    return await _dao.getOrderById(id);
  }
  
  @override
  Future<List<Order>> getAll({Map<String, dynamic>? filters}) async {
    if (filters?.containsKey('status') ?? false) {
      return await _dao.getOrdersByStatus(filters!['status']);
    }
    return await _dao.getAllOrders();
  }
  
  @override
  Future<Order> create(Order entity) async {
    return await _dao.insertOrder(entity);
  }
  
  @override
  Future<Order> update(String id, Order entity) async {
    await _dao.updateOrder(entity);
    return entity;
  }
  
  @override
  Future<void> delete(String id) async {
    await _dao.deleteOrder(id);
  }
  
  @override
  Stream<List<Order>> watch({Map<String, dynamic>? filters}) {
    if (filters?.containsKey('status')) {
      final status = filters!['status'];
      if (status == 'active') return _dao.watchActiveOrders();
      if (status == 'completed') return _dao.watchCompletedOrders();
    }
    return _dao.watchAllOrders();
  }
}
```

**Update providers:**

```dart
// lib/shared/providers/providers.dart
final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  final ordersDao = ref.read(ordersDaoProvider);
  return OrderRepository(ordersDao);
});
```

### 3.2 Add Use Cases Layer

**New File:** `lib/shared/use_cases/base_use_case.dart`

```dart
abstract class BaseUseCase<TInput, TOutput> {
  Future<TOutput> execute(TInput input);
}
```

**New File:** `lib/shared/use_cases/create_order_use_case.dart`

```dart
import 'base_use_case.dart';
import '../repositories/order_repository.dart';
import '../models/order.dart';
import '../../features/sync/data/sync_service.dart';

class CreateOrderInput {
  final String customerName;
  final String phone;
  final DateTime deliveryDate;
  final double total;
  final double paid;
  final List<Garment> garments;
  
  CreateOrderInput({
    required this.customerName,
    required this.phone,
    required this.deliveryDate,
    required this.total,
    required this.paid,
    this.garments = const [],
  });
}

class CreateOrderUseCase implements BaseUseCase<CreateOrderInput, Order> {
  final OrderRepository _repository;
  final SyncService _syncService;
  
  CreateOrderUseCase(this._repository, this._syncService);
  
  @override
  Future<Order> execute(CreateOrderInput input) async {
    // Validate
    if (input.customerName.isEmpty) {
      throw Exception('Customer name is required');
    }
    
    // Create order
    final order = Order(
      customerName: input.customerName,
      phone: input.phone,
      deliveryDate: input.deliveryDate,
      total: input.total,
      paid: input.paid,
    );
    
    final created = await _repository.create(order);
    
    // Trigger sync in background
    _syncService.syncOrder(created.id).catchError((e) {
      print('[CreateOrderUseCase] Sync failed: $e');
    });
    
    return created;
  }
}
```

### 3.3 Enhanced Error Handling

**New File:** `lib/shared/models/app_error.dart`

```dart
import 'package:flutter/foundation.dart';

@immutable
class AppError {
  final String message;
  final String code;
  final ErrorSeverity severity;
  final Map<String, dynamic>? metadata;
  final DateTime timestamp;
  final StackTrace? stackTrace;
  
  const AppError({
    required this.message,
    required this.code,
    this.severity = ErrorSeverity.error,
    this.metadata,
    StackTrace? stackTrace,
  }) : timestamp = null,
       stackTrace = stackTrace;
  
  factory AppError.fromException(dynamic e, {StackTrace? stackTrace}) {
    return AppError(
      message: e.toString(),
      code: 'UNKNOWN_ERROR',
      severity: ErrorSeverity.error,
      stackTrace: stackTrace,
    );
  }
  
  bool get isRecoverable => severity != ErrorSeverity.critical;
}

enum ErrorSeverity {
  info,
  warning,
  error,
  critical,
}
```

**New File:** `lib/shared/providers/error_state_provider.dart`

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/app_error.dart';

class ErrorState {
  final AppError? error;
  final bool isRetrying;
  final int retryCount;
  final DateTime? lastRetryAt;
  
  const ErrorState({
    this.error,
    this.isRetrying = false,
    this.retryCount = 0,
    this.lastRetryAt,
  });
  
  ErrorState copyWith({
    AppError? error,
    bool? isRetrying,
    int? retryCount,
    DateTime? lastRetryAt,
  }) {
    return ErrorState(
      error: error ?? this.error,
      isRetrying: isRetrying ?? this.isRetrying,
      retryCount: retryCount ?? this.retryCount,
      lastRetryAt: lastRetryAt ?? this.lastRetryAt,
    );
  }
}

class ErrorNotifier extends StateNotifier<ErrorState> {
  ErrorNotifier(this._ref) : super(const ErrorState());
  
  final Ref _ref;
  
  void setError(AppError error) {
    state = ErrorState(error: error);
  }
  
  void clearError() {
    state = const ErrorState();
  }
  
  Future<void> retry() async {
    if (state.error == null || state.isRetrying) return;
    
    state = state.copyWith(
      isRetrying: true,
      retryCount: state.retryCount + 1,
      lastRetryAt: DateTime.now(),
    );
    
    try {
      // Retry logic here
      await Future.delayed(const Duration(seconds: 1));
      state = const ErrorState();
    } catch (e) {
      state = state.copyWith(isRetrying: false);
    }
  }
}

final errorStateProvider = StateNotifierProvider<ErrorNotifier, ErrorState>((ref) {
  return ErrorNotifier(ref);
});
```

### 3.4 Refactor Order Service

**File:** `lib/shared/services/orders/order_service.dart`

**Simplify to use repository pattern:**

```dart
class OrderService {
  final OrderRepository _repository;
  final SyncService _syncService;
  final OrderNumberingService _numberingService;
  
  OrderService(this._repository, this._syncService, this._numberingService);
  
  Future<Order> createOrder({
    required String customerName,
    required String phone,
    required DateTime deliveryDate,
    String? notes,
    double total = 0.0,
    double paid = 0.0,
    List<Garment> garments = const [],
  }) async {
    // Generate order number
    final orderNumber = await _numberingService.generateOrderNumber();
    
    // Create order entity
    final order = Order(
      id: Uuid().v4(),
      orderNumber: orderNumber,
      customerName: customerName,
      phone: phone,
      deliveryDate: deliveryDate,
      notes: notes,
      total: total,
      paid: paid,
      status: 'pending',
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
    );
    
    // Save to repository
    final created = await _repository.create(order);
    
    // Trigger background sync (fire-and-forget)
    _syncService.syncOrder(created.id).timeout(
      const Duration(seconds: 5),
    ).catchError((e) {
      print('[OrderService] Sync error: $e');
    });
    
    return created;
  }
}
```

**Expected Results:**

- Clean separation of concerns
- Testable business logic
- Improved maintainability

---

## Phase 4: Advanced Features & Monitoring (Week 9+)

### 4.1 Performance Monitoring

**New File:** `lib/shared/services/core/performance_monitor.dart`

```dart
class PerformanceMetric {
  final String name;
  final Duration duration;
  final DateTime timestamp;
  final Map<String, dynamic>? metadata;
  
  PerformanceMetric({
    required this.name,
    required this.duration,
    required this.timestamp,
    this.metadata,
  });
}

class PerformanceMonitor {
  static final Map<String, PerformanceMetric> _metrics = {};
  static final Map<String, DateTime> _startTimes = {};
  
  static void startTiming(String name) {
    _startTimes[name] = DateTime.now();
  }
  
  static void endTiming(String name, {Map<String, dynamic>? metadata}) {
    final startTime = _startTimes[name];
    if (startTime == null) return;
    
    final duration = DateTime.now().difference(startTime);
    _metrics[name] = PerformanceMetric(
      name: name,
      duration: duration,
      timestamp: DateTime.now(),
      metadata: metadata,
    );
    
    _startTimes.remove(name);
    
    // Warn on slow operations
    if (duration > const Duration(milliseconds: 100)) {
      print('[Performance] SLOW: $name took ${duration.inMilliseconds}ms');
    }
  }
  
  static List<PerformanceMetric> getSlowOperations() {
    return _metrics.values
        .where((m) => m.duration > const Duration(milliseconds: 100))
        .toList()
      ..sort((a, b) => b.duration.compareTo(a.duration));
  }
  
  static void logMemoryUsage(String context) {
    if (kIsWeb) return;
    final usage = ProcessInfo.currentRss ~/ (1024 * 1024); // MB
    print('[Memory] $context: ${usage}MB');
  }
}
```

### 4.2 Add Analytics Provider

**New File:** `lib/shared/providers/analytics_provider.dart`

```dart
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/core/performance_monitor.dart';

final performanceMetricsProvider = Provider<List<PerformanceMetric>>((ref) {
  return PerformanceMonitor.getSlowOperations();
});

final memoryUsageProvider = StreamProvider<int>((ref) async* {
  while (true) {
    await Future.delayed(const Duration(seconds: 30));
    if (!kIsWeb) {
      yield ProcessInfo.currentRss ~/ (1024 * 1024); // MB
    } else {
      yield 0;
    }
  }
});
```

### 4.3 Implement Pagination

**New File:** `lib/shared/providers/paginated_providers.dart`

```dart
class PaginatedOrdersState {
  final List<Order> orders;
  final int page;
  final bool hasMore;
  final bool isLoading;
  
  PaginatedOrdersState({
    this.orders = const [],
    this.page = 1,
    this.hasMore = true,
    this.isLoading = false,
  });
  
  PaginatedOrdersState copyWith({
    List<Order>? orders,
    int? page,
    bool? hasMore,
    bool? isLoading,
  }) {
    return PaginatedOrdersState(
      orders: orders ?? this.orders,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}

class PaginatedOrdersNotifier extends StateNotifier<PaginatedOrdersState> {
  PaginatedOrdersNotifier(this._repository) : super(PaginatedOrdersState()) {
    loadMore();
  }
  
  final OrderRepository _repository;
  static const int _pageSize = 20;
  
  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;
    
    state = state.copyWith(isLoading: true);
    
    try {
      final newOrders = await _repository.getAll(
        filters: {
          'limit': _pageSize,
          'offset': (state.page - 1) * _pageSize,
        },
      );
      
      state = state.copyWith(
        orders: [...state.orders, ...newOrders],
        page: state.page + 1,
        hasMore: newOrders.length == _pageSize,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false);
    }
  }
  
  void refresh() {
    state = PaginatedOrdersState();
    loadMore();
  }
}

final paginatedOrdersProvider = StateNotifierProvider.autoDispose<
    PaginatedOrdersNotifier, PaginatedOrdersState>((ref) {
  final repository = ref.watch(orderRepositoryProvider);
  return PaginatedOrdersNotifier(repository);
});
```

### 4.4 Testing Infrastructure

**New File:** `test/shared/providers/order_repository_test.dart`

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:mockito/mockito.dart';

void main() {
  group('OrderRepository', () {
    late OrderRepository repository;
    late MockOrdersDao mockDao;
    
    setUp(() {
      mockDao = MockOrdersDao();
      repository = OrderRepository(mockDao);
    });
    
    test('should get order by id', () async {
      final testOrder = Order(id: 'test-id', customerName: 'Test');
      when(mockDao.getOrderById('test-id'))
          .thenAnswer((_) async => testOrder);
      
      final result = await repository.getById('test-id');
      
      expect(result, equals(testOrder));
      verify(mockDao.getOrderById('test-id')).called(1);
    });
  });
}
```

**Expected Results:**

- Real-time performance insights
- Memory leak detection
- Efficient pagination for large datasets
- Comprehensive test coverage

---

## Testing Strategy

### Performance Testing

- [ ] Measure startup time with profiler
- [ ] Monitor frame drops during operations
- [ ] Track memory usage over time
- [ ] Verify cache hit rates

### Integration Testing

- [ ] Test order creation flow
- [ ] Test sync operations
- [ ] Test offline mode
- [ ] Test provider disposal

### Load Testing

- [ ] Test with 1000+ orders
- [ ] Test pagination performance
- [ ] Test concurrent sync operations
- [ ] Test memory under load

---

## Success Metrics

### Phase 1 (Immediate)

- ✅ Startup time < 800ms
- ✅ Frame drops < 10 frames
- ✅ Connectivity checks < 200ms

### Phase 2 (Short-term)

- ✅ No memory leaks detected
- ✅ Provider disposal working
- ✅ Memory footprint reduced 30%

### Phase 3 (Medium-term)

- ✅ Repository pattern implemented
- ✅ Use cases layer added
- ✅ Error handling comprehensive

### Phase 4 (Long-term)

- ✅ Performance monitoring active
- ✅ Pagination implemented
- ✅ Test coverage > 80%

---

## Rollback Plan

If issues arise:

1. Revert to git tag `pre-optimization`
2. Apply only Phase 1 critical fixes
3. Test thoroughly before proceeding
4. Monitor logs for regressions

## Dependencies

No new dependencies required. All optimizations use existing packages:

- `hooks_riverpod` (already installed)
- `flutter_test` (already installed)
- `mockito` (add for testing)

### To-dos

- [ ] Optimize connectivity service: increase cache to 30s, reduce timeouts
- [ ] Defer background sync initialization and add startup phase guard
- [ ] Optimize main.dart initialization sequence and splash timing
- [ ] Optimize order service sync operations with shorter timeouts
- [ ] Test Phase 1: Verify startup < 800ms, frame drops < 10
- [ ] Add auto-dispose to all family providers to prevent memory leaks
- [ ] Implement smart caching layer with TTL for expensive operations
- [ ] Optimize stream providers with throttling and deduplication
- [ ] Add memory monitoring service and integrate with providers
- [ ] Test Phase 2: Verify no memory leaks, 30% memory reduction
- [ ] Implement repository pattern for data access layer
- [ ] Add use cases layer for business logic separation
- [ ] Enhance error handling with AppError model and retry logic
- [ ] Refactor OrderService to use repository pattern
- [ ] Test Phase 3: Integration tests for new architecture
- [ ] Implement comprehensive performance monitoring system
- [ ] Add analytics providers for performance metrics and memory
- [ ] Implement pagination for large order lists
- [ ] Create testing infrastructure with mocks and integration tests
- [ ] Complete end-to-end testing and performance validation