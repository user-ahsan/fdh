# 🔌 API Integration Guide

## Overview

This guide covers the integration patterns and APIs used by the DulhaHouse Order Management System (FDH) to communicate with backend services, external APIs, and third-party integrations.

## 🏗️ Integration Architecture

### **Layered Integration Approach**

```
┌─────────────────────────────────────────────────┐
│                External APIs                    │
├─────────────────────────────────────────────────┤
│  Supabase | Payment APIs | SMS APIs | Print APIs │
├─────────────────────────────────────────────────┤
│              Integration Layer                  │
├─────────────────────────────────────────────────┤
│  Repository Pattern | Service Adapters | DTOs   │
├─────────────────────────────────────────────────┤
│              Business Logic                     │
├─────────────────────────────────────────────────┤
│  Use Cases | Domain Models | Validation Logic   │
└─────────────────────────────────────────────────┘
```

## 🔐 Authentication Integration

### **Supabase Authentication**

FDH uses Supabase for user authentication with automatic session management:

```dart
// Authentication service integration
class AuthService {
  // Initialize Supabase Auth
  static Future<void> initialize() async {
    await Supabase.initialize(
      url: 'YOUR_SUPABASE_URL',
      anonKey: 'YOUR_SUPABASE_ANON_KEY',
    );
  }

  // Get current session
  Future<Session?> getCurrentSession() async {
    return Supabase.instance.client.auth.currentSession;
  }

  // Sign in with email/password
  Future<AuthResponse> signInWithPassword({
    required String email,
    required String password,
  }) async {
    return await Supabase.instance.client.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  // Refresh session automatically
  Future<Session?> refreshSession() async {
    return await Supabase.instance.client.auth.refreshSession();
  }
}
```

### **Session Management**

```dart
// Automatic session refresh integration
class SessionManager {
  Timer? _refreshTimer;

  void startSessionMonitoring() {
    // Check session every 50 minutes (before 1-hour expiry)
    _refreshTimer = Timer.periodic(
      const Duration(minutes: 50),
      (_) => _refreshSessionIfNeeded(),
    );
  }

  Future<void> _refreshSessionIfNeeded() async {
    final session = await AuthService().getCurrentSession();
    if (session != null && _isSessionExpiringSoon(session)) {
      await AuthService().refreshSession();
    }
  }
}
```

## 🗄️ Database Integration

### **Supabase Database**

FDH integrates with Supabase PostgreSQL using both REST and real-time APIs:

```dart
// Database service integration
class DatabaseService {
  final SupabaseClient _client;

  DatabaseService(this._client);

  // Fetch orders with real-time updates
  Stream<List<Order>> watchOrders() {
    return _client
        .from('orders')
        .stream(primaryKey: ['id'])
        .map((data) => data.map(Order.fromJson).toList());
  }

  // Insert new order
  Future<Order> insertOrder(Order order) async {
    final response = await _client
        .from('orders')
        .insert(order.toJson())
        .select()
        .single();

    return Order.fromJson(response);
  }

  // Update order with optimistic locking
  Future<Order> updateOrder(String id, Map<String, dynamic> updates) async {
    final response = await _client
        .from('orders')
        .update(updates)
        .eq('id', id)
        .select()
        .single();

    return Order.fromJson(response);
  }
}
```

### **Local Database (Drift)**

Offline-first architecture with SQLite integration:

```dart
// Local database integration
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());

  // Order DAO for local persistence
  Future<List<Order>> getAllOrders() => select(ordersDao).get();
  Future<void> insertOrder(OrdersCompanion order) => into(ordersDao).insert(order);
  Future<void> updateOrder(Order order) => update(ordersDao).replace(order);
  Future<void> deleteOrder(String id) => (delete(ordersDao)..where((o) => o.id.equals(id))).go();
}

// Database connection setup
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(path.join(dbFolder.path, 'fdh.sqlite'));
    return NativeDatabase(file);
  });
}
```

## 🔄 Real-Time Integration

### **Supabase Realtime**

Real-time synchronization across devices:

```dart
// Real-time service integration
class RealtimeSyncService {
  final SupabaseClient _client;
  final OrdersDao _ordersDao;
  RealtimeChannel? _ordersChannel;

  RealtimeSyncService(this._client, this._ordersDao);

  Future<void> initialize() async {
    // Subscribe to orders table changes
    _ordersChannel = _client
        .channel('orders_changes')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'orders',
          callback: _handleRealtimeUpdate,
        );

    await _ordersChannel!.subscribe();
  }

  void _handleRealtimeUpdate(PostgresChangePayload payload) {
    switch (payload.eventType) {
      case PostgresChangeEvent.insert:
        _handleOrderInserted(payload.new);
        break;
      case PostgresChangeEvent.update:
        _handleOrderUpdated(payload.new);
        break;
      case PostgresChangeEvent.delete:
        _handleOrderDeleted(payload.old);
        break;
    }
  }
}
```

## 📡 Network Integration

### **Connectivity Management**

Network-aware operations with adaptive behavior:

```dart
// Connectivity service integration
class ConnectivityService {
  static Future<void> initialize() async {
    // Monitor network changes
    Connectivity().onConnectivityChanged.listen(_handleConnectivityChange);
  }

  static bool get isConnected => _currentConnectivity != ConnectivityResult.none;

  static ConnectivityResult get currentConnectivity => _currentConnectivity;

  void _handleConnectivityChange(ConnectivityResult result) {
    _currentConnectivity = result;

    if (result != ConnectivityResult.none) {
      // Trigger sync when connectivity returns
      _triggerBackgroundSync();
    }
  }
}
```

### **Network Cost Management**

Data usage optimization for mobile networks:

```dart
// Network cost management integration
class NetworkCostManager {
  Future<void> setDataPlanMode(DataPlanMode mode) async {
    await _preferences.setString('dataPlanMode', mode.name);

    // Adjust sync frequency based on data plan
    switch (mode) {
      case DataPlanMode.wifiOnly:
        _syncInterval = const Duration(hours: 1);
        break;
      case DataPlanMode.lowData:
        _syncInterval = const Duration(minutes: 30);
        break;
      case DataPlanMode.unlimited:
        _syncInterval = const Duration(minutes: 15);
        break;
    }
  }
}
```

## 📊 Analytics Integration

### **Performance Monitoring**

Built-in performance tracking and analytics:

```dart
// Performance logger integration
class PerformanceLogger {
  static void startTiming(String operation) {
    _operationTimers[operation] = Stopwatch()..start();
  }

  static void endTiming(String operation, {String? context}) {
    final stopwatch = _operationTimers.remove(operation);
    if (stopwatch != null) {
      final duration = stopwatch.elapsed;

      // Log performance metrics
      _logPerformanceMetric(operation, duration, context);
    }
  }

  static void logMemoryUsage({String? context}) {
    final memoryInfo = ProcessInfo.currentRss;
    _logPerformanceMetric('memory_usage', memoryInfo, context);
  }
}
```

### **User Action Logging**

Comprehensive user interaction tracking:

```dart
// User action logger integration
class UserActionLogger {
  static void logAction(String action, {
    Map<String, dynamic>? metadata,
    String? userId,
    String? sessionId,
  }) {
    final logEntry = {
      'timestamp': DateTime.now().toIso8601String(),
      'action': action,
      'userId': userId,
      'sessionId': sessionId,
      'metadata': metadata,
    };

    // Store locally and sync when online
    _localLogs.add(logEntry);
    _syncLogsIfOnline();
  }
}
```

## 🖨️ Hardware Integration

### **Printer Integration**

Support for thermal printers and standard printers:

```dart
// Printing service integration
class PrintingService {
  Future<bool> printOrder(Order order) async {
    try {
      // Generate PDF receipt
      final pdfData = await _generateOrderPDF(order);

      // Print using platform-specific API
      if (Platform.isAndroid || Platform.isIOS) {
        await Printing.layoutPdf(
          onLayout: (_) => pdfData,
        );
      } else {
        // Desktop printing
        await Printing.pickPrinter();
        await Printing.directPrintPdf(
          data: pdfData,
        );
      }

      return true;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to print order: $e',
        exception: e,
        type: ErrorType.printing,
      );
      return false;
    }
  }
}
```

## 📱 Push Notifications

### **Local Notifications**

In-app notifications and reminders:

```dart
// Notification service integration
class NotificationService {
  Future<void> scheduleOrderReminder(Order order) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'order_reminders',
      'Order Reminders',
      channelDescription: 'Notifications for order updates',
      importance: Importance.max,
      priority: Priority.high,
    );

    const NotificationDetails platformDetails = NotificationDetails(
      android: androidDetails,
      iOS: DarwinNotificationDetails(),
    );

    await flutterLocalNotificationsPlugin.schedule(
      order.id.hashCode,
      'Order Update',
      'Order #${order.id} has been updated',
      order.reminderTime ?? DateTime.now().add(const Duration(hours: 1)),
      platformDetails,
      payload: order.id,
    );
  }
}
```

## 📁 File Management

### **Image and Document Handling**

File upload, storage, and retrieval:

```dart
// File service integration
class FileService {
  Future<String?> uploadImage(File imageFile, String orderId) async {
    try {
      // Upload to Supabase Storage
      final fileName = 'order_$orderId}_${DateTime.now().millisecondsSinceEpoch}.jpg';

      await _client.storage
          .from('order-images')
          .upload(fileName, imageFile);

      // Get public URL
      final publicUrl = _client.storage
          .from('order-images')
          .getPublicUrl(fileName);

      return publicUrl;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to upload image: $e',
        exception: e,
        type: ErrorType.file,
      );
      return null;
    }
  }
}
```

## 🔧 Error Handling Integration

### **Comprehensive Error Management**

Centralized error handling across all integrations:

```dart
// Error handling service integration
class ErrorHandlingService {
  static void handleError(
    String message, {
    Object? exception,
    ErrorType type = ErrorType.general,
    String? context,
    Map<String, dynamic>? metadata,
  }) {
    // Log error with context
    _logError(message, exception, type, context, metadata);

    // Show user-friendly message
    _showUserNotification(message, type);

    // Trigger error recovery if applicable
    _attemptErrorRecovery(type, context);
  }

  static void _logError(String message, Object? exception, ErrorType type,
      String? context, Map<String, dynamic>? metadata) {
    final errorData = {
      'timestamp': DateTime.now().toIso8601String(),
      'message': message,
      'type': type.name,
      'context': context,
      'metadata': metadata,
      'stackTrace': exception?.toString(),
    };

    // Store in local database for sync
    _errorLogsDao.insertErrorLog(errorData);
  }
}
```

## 🔄 Background Sync Integration

### **WorkManager Integration (Mobile)**

Background task execution for offline sync:

```dart
// Background sync service integration
class BackgroundSyncService {
  static Future<void> initialize() async {
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: kDebugMode,
    );

    // Register periodic sync task
    await Workmanager().registerPeriodicTask(
      'sync-orders',
      'periodicSync',
      frequency: const Duration(minutes: 15),
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
    );
  }

  @pragma('vm:entry-point')
  static void callbackDispatcher() {
    Workmanager().executeTask((task, inputData) async {
      switch (task) {
        case 'periodicSync':
          await _performBackgroundSync();
          break;
      }
      return true;
    });
  }
}
```

## 🧪 Testing Integration

### **Mock Services for Testing**

Comprehensive mocking for unit and integration tests:

```dart
// Mock service integration for testing
class MockSupabaseClient extends Mock implements SupabaseClient {}

class MockAuthService extends Mock implements AuthService {
  @override
  Future<Session?> getCurrentSession() async {
    return mockSession; // Return controlled test data
  }
}

void main() {
  group('Order Service Integration', () {
    late MockSupabaseClient mockClient;
    late OrderService orderService;

    setUp(() {
      mockClient = MockSupabaseClient();
      orderService = OrderService(mockClient);
    });

    test('should sync orders when online', () async {
      // Arrange
      when(() => mockClient.from('orders').select())
          .thenAnswer((_) async => mockOrderData);

      // Act
      final orders = await orderService.getOrders();

      // Assert
      expect(orders, hasLength(2));
      verify(() => mockClient.from('orders').select()).called(1);
    });
  });
}
```

## 📈 Monitoring and Observability

### **Integration Health Monitoring**

Service health checks and monitoring:

```dart
// Health monitoring integration
class IntegrationHealthMonitor {
  Future<HealthCheckResult> checkAllIntegrations() async {
    final results = await Future.wait([
      _checkSupabaseConnection(),
      _checkDatabaseIntegrity(),
      _checkNetworkConnectivity(),
      _checkBackgroundSyncStatus(),
    ]);

    return HealthCheckResult.combine(results);
  }

  Future<HealthStatus> _checkSupabaseConnection() async {
    try {
      await _client.from('health_check').select().single();
      return HealthStatus.healthy;
    } catch (e) {
      return HealthStatus.unhealthy;
    }
  }
}
```

## 🔒 Security Integration

### **Secure Data Handling**

Security best practices across all integrations:

```dart
// Secure data handling integration
class SecurityService {
  // Encrypt sensitive data before storage
  Future<String> encryptData(String data) async {
    final key = await _getEncryptionKey();
    return _encryptWithKey(data, key);
  }

  // Decrypt data when needed
  Future<String> decryptData(String encryptedData) async {
    final key = await _getEncryptionKey();
    return _decryptWithKey(encryptedData, key);
  }

  // Validate API keys and tokens
  bool isValidApiKey(String key) {
    // Implement key validation logic
    return key.isNotEmpty && key.length > 32;
  }
}
```

## 🚀 Deployment Integration

### **Environment Configuration**

Environment-specific configuration management:

```dart
// Environment configuration integration
class EnvironmentConfig {
  static const String _envFile = '.env';

  static Future<void> load() async {
    // Load environment variables
    await dotenv.load(fileName: _envFile);

    // Validate required configurations
    _validateConfiguration();
  }

  static String get supabaseUrl => dotenv.env['SUPABASE_URL']!;
  static String get supabaseAnonKey => dotenv.env['SUPABASE_ANON_KEY']!;
  static String get apiBaseUrl => dotenv.env['API_BASE_URL']!;
}
```

---

**This comprehensive integration layer ensures FDH can reliably communicate with all external services while maintaining security, performance, and error resilience.**
