# 🔧 API Reference

## Overview

This comprehensive API reference documents all public interfaces, services, and utilities available in the DulhaHouse Order Management System (FDH).

## 📋 Table of Contents

- [Core Services](#core-services)
- [Data Access Objects](#data-access-objects)
- [State Management](#state-management)
- [Utility Classes](#utility-classes)
- [Error Types](#error-types)
- [Constants](#constants)

## 🔧 Core Services

### **OrderService**

Primary service for order management operations.

```dart
class OrderService {
  // Create a new order
  Future<Order> createOrder(OrderData orderData);

  // Retrieve orders with filtering
  Future<List<Order>> getOrders({
    OrderStatus? status,
    DateTime? startDate,
    DateTime? endDate,
    String? customerName,
    int? limit,
    int? offset,
  });

  // Update existing order
  Future<Order> updateOrder(String id, OrderData updates);

  // Delete order
  Future<void> deleteOrder(String id);

  // Real-time order stream
  Stream<Order> watchOrder(String id);

  // Bulk operations
  Future<void> bulkUpdateOrders(List<String> ids, OrderData updates);
}
```

**Usage Example:**
```dart
final orderService = ref.read(orderServiceProvider);

// Create order
final orderData = OrderData(
  customerName: 'John Doe',
  items: [OrderItem(name: 'Product A', quantity: 2, price: 25.0)],
  total: 50.0,
);

final order = await orderService.createOrder(orderData);

// Watch for updates
final orderStream = orderService.watchOrder(order.id);
orderStream.listen((updatedOrder) {
  print('Order updated: ${updatedOrder.status}');
});
```

### **SyncCoordinator**

Coordinates synchronization across multiple services.

```dart
class SyncCoordinator {
  // Initialize sync coordinator
  Future<void> initialize();

  // Perform immediate sync
  Future<SyncResult> syncNow();

  // Schedule periodic sync
  Future<void> schedulePeriodicSync(Duration interval);

  // Cancel all sync operations
  Future<void> cancelAllSyncs();

  // Get sync status
  Stream<SyncStatus> get syncStatus;

  // Force sync specific service
  Future<void> syncService(String serviceName);
}
```

### **RealtimeSyncService**

Manages real-time synchronization with Supabase.

```dart
class RealtimeSyncService {
  // Initialize real-time connection
  Future<void> initialize();

  // Subscribe to table changes
  Future<void> subscribeToTable(String tableName);

  // Unsubscribe from table changes
  Future<void> unsubscribeFromTable(String tableName);

  // Check connection status
  bool get isConnected;

  // Connection status stream
  Stream<ConnectionStatus> get connectionStatus;

  // Dispose of resources
  Future<void> dispose();
}
```

## 🗄️ Data Access Objects

### **OrdersDao**

Drift-based DAO for order persistence.

```dart
class OrdersDao {
  // Query operations
  Future<List<Order>> getAllOrders();
  Future<Order?> getOrderById(String id);
  Future<List<Order>> getOrdersByStatus(OrderStatus status);
  Future<List<Order>> getOrdersByDateRange(DateTime start, DateTime end);

  // Mutation operations
  Future<void> insertOrder(Order order);
  Future<void> updateOrder(Order order);
  Future<void> deleteOrder(String id);

  // Bulk operations
  Future<void> insertOrders(List<Order> orders);
  Future<void> deleteOrdersByStatus(OrderStatus status);

  // Watch operations (real-time)
  Stream<List<Order>> watchAllOrders();
  Stream<Order?> watchOrder(String id);
}
```

### **CustomersDao**

Customer data access object.

```dart
class CustomersDao {
  Future<List<Customer>> getAllCustomers();
  Future<Customer?> getCustomerById(String id);
  Future<List<Customer>> searchCustomers(String query);

  Future<void> insertCustomer(Customer customer);
  Future<void> updateCustomer(Customer customer);
  Future<void> deleteCustomer(String id);
}
```

## 🏪 State Management

### **Providers**

#### **Order Providers**

```dart
// Order service provider
final orderServiceProvider = Provider<OrderService>((ref) {
  return OrderServiceImpl(ref.read(orderRepositoryProvider));
});

// Orders state provider
final ordersProvider = StateNotifierProvider<OrdersNotifier, AsyncValue<List<Order>>>((ref) {
  return OrdersNotifier(ref.read(orderServiceProvider));
});

// Filtered orders provider
final filteredOrdersProvider = Provider<List<Order>>((ref) {
  final orders = ref.watch(ordersProvider).value ?? [];
  final filter = ref.watch(orderFilterProvider);

  return orders.where((order) => filter.matches(order)).toList();
});
```

#### **Sync Providers**

```dart
// Sync coordinator provider
final syncCoordinatorProvider = Provider<SyncCoordinator>((ref) {
  return SyncCoordinatorImpl(
    ref.read(realtimeSyncServiceProvider),
    ref.read(backgroundSyncServiceProvider),
  );
});

// Sync status provider
final syncStatusProvider = StreamProvider<SyncStatus>((ref) {
  return ref.read(syncCoordinatorProvider).syncStatus;
});
```

## 🔧 Utility Classes

### **ErrorHandlingService**

Centralized error handling and logging.

```dart
class ErrorHandlingService {
  // Handle and log errors
  static void handleError(
    String message, {
    Object? exception,
    ErrorType type = ErrorType.general,
    String? context,
    Map<String, dynamic>? metadata,
  });

  // Check if error should be reported
  static bool shouldReportError(ErrorType type);

  // Get error display message for users
  static String getUserFriendlyMessage(ErrorType type);
}
```

### **PerformanceLogger**

Performance monitoring and metrics collection.

```dart
class PerformanceLogger {
  // Start timing operation
  static void startTiming(String operation);

  // End timing and log duration
  static void endTiming(String operation, {String? context});

  // Log memory usage
  static void logMemoryUsage({String? context});

  // Log custom metrics
  static void logMetric(String name, dynamic value, {String? context});
}
```

### **NetworkService**

Network connectivity and cost management.

```dart
class NetworkService {
  // Check internet connectivity
  static Future<bool> get isConnected;

  // Get current connection type
  static Future<ConnectionType> get connectionType;

  // Monitor connectivity changes
  static Stream<ConnectionType> get onConnectivityChanged;

  // Check if sync should proceed
  static Future<bool> shouldSyncNow();
}
```

## 🚨 Error Types

### **ErrorType Enum**

```dart
enum ErrorType {
  // Network errors
  network,
  timeout,
  connection,

  // Database errors
  database,
  migration,
  integrity,

  // Authentication errors
  authentication,
  authorization,
  session,

  // Business logic errors
  validation,
  businessRule,
  constraint,

  // System errors
  platform,
  configuration,
  dependency,

  // Generic
  general,
  unknown,
}
```

### **Custom Exceptions**

```dart
// Network exception
class NetworkException implements Exception {
  final String message;
  final int? statusCode;
  final String? url;

  const NetworkException(this.message, {this.statusCode, this.url});
}

// Validation exception
class ValidationException implements Exception {
  final String message;
  final Map<String, String> fieldErrors;

  const ValidationException(this.message, {this.fieldErrors = const {}});
}

// Sync exception
class SyncException implements Exception {
  final String message;
  final SyncErrorType type;
  final String? orderId;

  const SyncException(this.message, this.type, {this.orderId});
}
```

## 📊 Constants

### **App Constants**

```dart
class AppConstants {
  // Timing
  static const Duration defaultTimeout = Duration(seconds: 30);
  static const Duration syncInterval = Duration(minutes: 15);
  static const Duration debounceDelay = Duration(milliseconds: 300);

  // Limits
  static const int maxOrdersPerSync = 100;
  static const int maxRetryAttempts = 3;
  static const int maxConcurrentSyncs = 5;

  // UI
  static const double defaultPadding = 16.0;
  static const double defaultBorderRadius = 8.0;
  static const int maxLinesForText = 3;
}
```

### **API Endpoints**

```dart
class ApiEndpoints {
  // Supabase
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  // Tables
  static const String ordersTable = 'orders';
  static const String customersTable = 'customers';
  static const String orderItemsTable = 'order_items';

  // Storage buckets
  static const String orderImagesBucket = 'order-images';
  static const String receiptsBucket = 'receipts';
}
```

### **Sync Priorities**

```dart
enum SyncPriority {
  critical(1),    // Today's urgent orders
  high(2),        // Today's orders
  medium(3),      // Recent orders
  low(4),         // Older orders
}

class SyncPriorityHelper {
  static SyncPriority getPriorityForOrder(Order order) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    if (order.deliveryDate?.isBefore(today.add(const Duration(days: 1))) == true) {
      return SyncPriority.critical;
    }

    if (order.createdAt.isAfter(today.subtract(const Duration(days: 1)))) {
      return SyncPriority.high;
    }

    return SyncPriority.medium;
  }
}
```

## 🔄 Service Interactions

### **Service Dependencies**

```mermaid
graph TD
    A[OrderService] --> B[OrdersDao]
    A --> C[SyncCoordinator]
    C --> D[RealtimeSyncService]
    C --> E[BackgroundSyncService]
    B --> F[AppDatabase]
    D --> G[SupabaseClient]
    E --> H[WorkManager]
```

### **Data Flow**

```mermaid
sequenceDiagram
    participant U as User
    participant UI as UI Layer
    participant S as OrderService
    participant D as OrdersDao
    participant DB as Database
    participant Sync as SyncCoordinator

    U->>UI: Create Order
    UI->>S: createOrder(data)
    S->>D: insertOrder(order)
    D->>DB: INSERT order
    S->>Sync: triggerSync()
    Sync->>S: syncCompleted()
    UI->>U: Order Created
```

## 📝 Usage Examples

### **Complete Order Management Flow**

```dart
class OrderManagementExample {
  Future<void> completeOrderWorkflow(WidgetRef ref) async {
    final orderService = ref.read(orderServiceProvider);
    final syncCoordinator = ref.read(syncCoordinatorProvider);

    try {
      // 1. Create order
      final orderData = OrderData(
        customerName: 'John Doe',
        items: [OrderItem(name: 'Product A', quantity: 2, price: 25.0)],
      );

      final order = await orderService.createOrder(orderData);
      print('Order created: ${order.id}');

      // 2. Monitor real-time updates
      final orderStream = orderService.watchOrder(order.id);
      final subscription = orderStream.listen((updatedOrder) {
        print('Order status: ${updatedOrder.status}');
      });

      // 3. Trigger immediate sync
      await syncCoordinator.syncNow();

      // 4. Cleanup
      subscription.cancel();

    } catch (e) {
      ErrorHandlingService.handleError(
        'Order workflow failed',
        exception: e,
        type: ErrorType.general,
        context: 'OrderManagementExample.completeOrderWorkflow',
      );
    }
  }
}
```

### **Error Handling Pattern**

```dart
class ErrorHandlingExample {
  Future<void> safeApiCall(Future<void> Function() apiCall) async {
    try {
      await apiCall();
    } on NetworkException catch (e) {
      // Handle network issues
      if (e.statusCode == 401) {
        // Token expired, refresh session
        await AuthService().refreshSession();
        await apiCall(); // Retry
      } else {
        rethrow;
      }
    } on ValidationException catch (e) {
      // Show validation errors to user
      _showValidationErrors(e.fieldErrors);
    } catch (e) {
      // Log and show generic error
      ErrorHandlingService.handleError(
        'API call failed',
        exception: e,
        type: ErrorType.general,
      );
    }
  }
}
```

---

**This API reference provides complete documentation for integrating with and extending the DulhaHouse Order Management System.**
