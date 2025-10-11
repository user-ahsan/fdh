# 🧪 Testing Guide

## Overview

This comprehensive testing guide covers all aspects of testing the DulhaHouse Order Management System (FDH), from unit tests to integration tests and manual testing procedures.

## 📋 Testing Strategy

### **Testing Pyramid**

```
┌─────────────────────────────────────────────────┐
│              Manual Testing                      │
│              (Exploratory)                      │
├─────────────────────────────────────────────────┤
│              Integration Tests                  │
│              (Full User Flows)                   │
├─────────────────────────────────────────────────┤
│              Component Tests                    │
│              (Widget Tests)                     │
├─────────────────────────────────────────────────┤
│              Unit Tests                         │
│              (Pure Functions)                    │
└─────────────────────────────────────────────────┘
```

### **Test Categories**

| Category | Description | Tools | Coverage Target |
|----------|-------------|-------|-----------------|
| **Unit Tests** | Test individual functions and classes | `test` package | >90% |
| **Widget Tests** | Test UI components in isolation | `flutter_test` | >80% |
| **Integration Tests** | Test complete user workflows | `integration_test` | >70% |
| **Manual Tests** | Exploratory and usability testing | Manual | 100% |

## 🧪 Unit Testing

### **Service Testing**

```dart
// Example: OrderService unit tests
class OrderServiceTest {
  group('OrderService', () {
    late OrderService orderService;
    late MockOrderRepository mockRepository;
    late MockSyncCoordinator mockSyncCoordinator;

    setUp(() {
      mockRepository = MockOrderRepository();
      mockSyncCoordinator = MockSyncCoordinator();
      orderService = OrderService(mockRepository, mockSyncCoordinator);
    });

    test('should create order successfully', () async {
      // Arrange
      final orderData = OrderData(
        customerName: 'John Doe',
        items: [OrderItem(name: 'Test Item', quantity: 1, price: 10.0)],
      );

      final expectedOrder = Order(
        id: 'test-id',
        customerName: 'John Doe',
        status: OrderStatus.pending,
        items: orderData.items,
        total: 10.0,
      );

      when(() => mockRepository.createOrder(any()))
          .thenAnswer((_) async => expectedOrder);

      // Act
      final result = await orderService.createOrder(orderData);

      // Assert
      expect(result.id, equals('test-id'));
      expect(result.customerName, equals('John Doe'));
      verify(() => mockRepository.createOrder(any())).called(1);
      verify(() => mockSyncCoordinator.triggerSync()).called(1);
    });

    test('should handle validation errors', () async {
      // Arrange
      final invalidOrderData = OrderData(
        customerName: '', // Invalid: empty name
        items: [],
      );

      // Act & Assert
      expect(
        () => orderService.createOrder(invalidOrderData),
        throwsA(isA<ValidationException>()),
      );

      verifyNever(() => mockRepository.createOrder(any()));
      verifyNever(() => mockSyncCoordinator.triggerSync());
    });
  });
}
```

### **Utility Function Testing**

```dart
// Example: Date utility testing
class DateUtilsTest {
  group('DateUtils', () {
    test('should format date correctly', () {
      final date = DateTime(2024, 1, 15, 14, 30);
      final formatted = DateUtils.formatOrderDate(date);
      expect(formatted, equals('Jan 15, 2024 at 2:30 PM'));
    });

    test('should parse date from string', () {
      const dateString = '2024-01-15T14:30:00Z';
      final parsed = DateUtils.parseFromString(dateString);
      expect(parsed.year, equals(2024));
      expect(parsed.month, equals(1));
      expect(parsed.day, equals(15));
    });
  });
}
```

## 🎨 Widget Testing

### **Component Testing**

```dart
// Example: OrderCard widget test
class OrderCardTest {
  testWidgets('should display order information correctly', (tester) async {
    // Arrange
    final order = Order(
      id: 'order-123',
      customerName: 'John Doe',
      status: OrderStatus.confirmed,
      total: 150.50,
      createdAt: DateTime.now(),
    );

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderCard(order: order),
        ),
      ),
    );

    // Assert
    expect(find.text('John Doe'), findsOneWidget);
    expect(find.text('\$150.50'), findsOneWidget);
    expect(find.text('Confirmed'), findsOneWidget);
    expect(find.byType(Card), findsOneWidget);
  });

  testWidgets('should handle tap gestures', (tester) async {
    // Arrange
    var tapped = false;
    final order = Order(id: 'order-123', customerName: 'John Doe');

    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderCard(
            order: order,
            onTap: () => tapped = true,
          ),
        ),
      ),
    );

    await tester.tap(find.byType(Card));
    await tester.pump();

    // Assert
    expect(tapped, isTrue);
  });
}
```

### **Form Testing**

```dart
// Example: OrderForm widget test
class OrderFormTest {
  testWidgets('should validate required fields', (tester) async {
    // Act
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OrderForm(),
        ),
      ),
    );

    // Try to submit without filling required fields
    await tester.tap(find.text('Create Order'));
    await tester.pump();

    // Assert
    expect(find.text('Customer name is required'), findsOneWidget);
    expect(find.text('At least one item is required'), findsOneWidget);
  });
}
```

## 🔄 Integration Testing

### **Complete User Flows**

```dart
// Example: Complete order creation flow
class OrderCreationFlowTest {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('should complete full order lifecycle', (tester) async {
    // Arrange
    await tester.pumpWidget(const FDHApp());

    // 1. Navigate to orders screen
    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();

    // 2. Create new order
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();

    // 3. Fill order form
    await tester.enterText(
      find.byType(TextFormField).first,
      'John Doe',
    );
    await tester.tap(find.text('Add Item'));
    await tester.pumpAndSettle();

    // 4. Submit order
    await tester.tap(find.text('Create Order'));
    await tester.pumpAndSettle();

    // 5. Verify order appears in list
    expect(find.text('John Doe'), findsOneWidget);
    expect(find.text('Order created successfully'), findsOneWidget);
  });
}
```

### **Offline/Online Sync Testing**

```dart
// Example: Sync behavior testing
class SyncIntegrationTest {
  testWidgets('should sync orders when connectivity returns', (tester) async {
    // Arrange: Start offline
    await ConnectivityService.setMockConnectivity(ConnectivityResult.none);

    await tester.pumpWidget(const FDHApp());

    // 1. Create order while offline
    await _createTestOrder(tester);
    expect(find.text('Order saved locally'), findsOneWidget);

    // 2. Restore connectivity
    await ConnectivityService.setMockConnectivity(ConnectivityResult.wifi);

    // 3. Wait for sync
    await tester.pumpAndSettle(const Duration(seconds: 5));

    // 4. Verify sync completed
    expect(find.text('Order synced successfully'), findsOneWidget);
  });
}
```

## 🏃‍♂️ Test Scenarios

### **1. Basic Order Management**

#### **Scenario 1.1: Create Order**
```markdown
**Preconditions:**
- User is authenticated
- App has internet connectivity
- Database is accessible

**Steps:**
1. Navigate to Orders screen
2. Tap "Create Order" button
3. Fill in customer information
4. Add order items with quantities and prices
5. Set delivery date and time
6. Add notes if necessary
7. Tap "Create Order"

**Expected Results:**
- Order is created successfully
- Order appears in orders list
- Real-time sync triggers
- Order is saved to local database
- Success message displayed
```

#### **Scenario 1.2: Edit Order**
```markdown
**Preconditions:**
- Existing order in database
- User has edit permissions

**Steps:**
1. Navigate to Orders screen
2. Find and tap on existing order
3. Tap "Edit" button
4. Modify order details
5. Tap "Save Changes"

**Expected Results:**
- Order is updated successfully
- Changes appear in real-time
- Local and remote databases updated
- Audit trail maintained
```

### **2. Offline Functionality**

#### **Scenario 2.1: Offline Order Creation**
```markdown
**Preconditions:**
- Internet connectivity disabled
- User is authenticated

**Steps:**
1. Disable internet connection
2. Navigate to Orders screen
3. Create new order
4. Fill all required fields
5. Submit order

**Expected Results:**
- Order saved locally
- Visual indicator shows offline status
- No sync error messages
- Order queued for sync
- User can continue using app normally
```

#### **Scenario 2.2: Sync When Online**
```markdown
**Preconditions:**
- Orders created while offline
- Internet connectivity restored

**Steps:**
1. Create orders while offline
2. Restore internet connection
3. Wait for automatic sync

**Expected Results:**
- Offline orders sync automatically
- Sync progress indicator visible
- Real-time updates received
- No data loss or conflicts
```

### **3. Real-Time Synchronization**

#### **Scenario 3.1: Multi-Device Sync**
```markdown
**Preconditions:**
- Two devices with same user account
- Both devices online
- Real-time sync enabled

**Steps:**
1. Create order on Device A
2. Monitor Device B for updates
3. Edit order on Device A
4. Verify changes appear on Device B

**Expected Results:**
- Order appears on Device B < 2 seconds
- All changes synchronized instantly
- No manual refresh required
- Real-time indicators show sync status
```

#### **Scenario 3.2: Conflict Resolution**
```markdown
**Preconditions:**
- Same order edited on two devices simultaneously
- Both devices online

**Steps:**
1. Edit same field on both devices
2. Save changes on both devices
3. Monitor conflict resolution

**Expected Results:**
- Conflict detected automatically
- User prompted to resolve conflict
- Latest change wins or merge strategy applied
- Data integrity maintained
```

### **4. Background Sync**

#### **Scenario 4.1: Periodic Sync**
```markdown
**Preconditions:**
- Background sync enabled
- Orders pending sync
- App in background

**Steps:**
1. Create orders requiring sync
2. Put app in background
3. Wait for sync interval (15 minutes)
4. Bring app to foreground

**Expected Results:**
- Sync occurs automatically in background
- No user intervention required
- Sync status visible in UI
- Battery usage minimal
```

### **5. Error Handling**

#### **Scenario 5.1: Network Errors**
```markdown
**Preconditions:**
- Network connectivity issues
- Orders pending sync

**Steps:**
1. Interrupt network connection
2. Attempt to sync orders
3. Monitor error handling

**Expected Results:**
- Graceful error handling
- Retry mechanism activated
- User-friendly error messages
- Sync queue preserved
- Automatic retry when connectivity restored
```

#### **Scenario 5.2: Database Errors**
```markdown
**Preconditions:**
- Database corruption or access issues

**Steps:**
1. Simulate database error condition
2. Attempt database operations
3. Monitor error recovery

**Expected Results:**
- Database integrity check triggered
- Automatic repair attempted
- User notified of issues
- Data recovery options provided
- App remains functional
```

## 🛠️ Test Environment Setup

### **Mock Services**

```dart
// Setup mock services for testing
class TestEnvironment {
  static Future<void> setup() async {
    // Mock Supabase client
    final mockSupabase = MockSupabaseClient();
    when(() => mockSupabase.from(any())).thenReturn(MockSupabaseQueryBuilder());

    // Mock connectivity
    await ConnectivityService.setMockConnectivity(ConnectivityResult.wifi);

    // Mock local database
    await AppDatabase.setMockDatabase(MockAppDatabase());
  }
}
```

### **Test Data Factory**

```dart
// Generate test data
class TestDataFactory {
  static Order createTestOrder({
    String? id,
    String? customerName,
    OrderStatus? status,
  }) {
    return Order(
      id: id ?? 'order-${DateTime.now().millisecondsSinceEpoch}',
      customerName: customerName ?? 'Test Customer',
      status: status ?? OrderStatus.pending,
      total: 100.0,
      createdAt: DateTime.now(),
    );
  }

  static List<Order> createTestOrders(int count) {
    return List.generate(count, (index) =>
      createTestOrder(
        id: 'order-$index',
        customerName: 'Customer $index',
        status: OrderStatus.values[index % OrderStatus.values.length],
      ),
    );
  }
}
```

## 📊 Test Coverage Goals

### **Code Coverage Targets**

| Component | Target Coverage | Current Coverage |
|-----------|----------------|------------------|
| **Core Services** | >95% | 92% |
| **Data Layer** | >90% | 88% |
| **UI Components** | >80% | 75% |
| **Utilities** | >85% | 82% |
| **Overall** | >85% | 81% |

### **Test Execution**

```bash
# Run all tests
flutter test

# Run specific test file
flutter test test/services/order_service_test.dart

# Run integration tests
flutter test integration_test/

# Generate coverage report
flutter test --coverage

# Run tests with specific configuration
flutter test --dart-define=TEST_ENV=integration
```

## 🚨 Manual Testing Checklist

### **Cross-Platform Testing**

#### **Mobile Testing (Android/iOS)**
- [ ] App launches without errors
- [ ] Orders screen displays correctly
- [ ] Create order flow works end-to-end
- [ ] Offline mode functions properly
- [ ] Real-time sync works across devices
- [ ] Background sync operates correctly
- [ ] Notifications appear and function
- [ ] Camera/scanner integration works
- [ ] Printer integration functions

#### **Desktop Testing (Windows/macOS/Linux)**
- [ ] App launches and displays correctly
- [ ] Window resizing works properly
- [ ] Keyboard shortcuts function
- [ ] Drag and drop operations work
- [ ] Print functionality operates
- [ ] File import/export works

#### **Web Testing**
- [ ] App loads in supported browsers
- [ ] Responsive design works on mobile
- [ ] Real-time sync functions
- [ ] Offline detection works
- [ ] Service worker caches properly

### **Performance Testing**

#### **Load Testing**
- [ ] App handles 100+ orders smoothly
- [ ] Sync operations complete within 5 seconds
- [ ] UI remains responsive during sync
- [ ] Memory usage stays under 150MB

#### **Stress Testing**
- [ ] App survives rapid order creation
- [ ] Network interruptions handled gracefully
- [ ] Low battery scenarios managed properly
- [ ] Storage limitations handled correctly

### **Usability Testing**

#### **User Experience**
- [ ] Onboarding flow is intuitive
- [ ] Order creation is straightforward
- [ ] Search and filtering work as expected
- [ ] Offline indicators are clear
- [ ] Error messages are helpful
- [ ] Loading states are appropriate

#### **Accessibility Testing**
- [ ] Screen reader compatibility
- [ ] Keyboard navigation works
- [ ] High contrast mode support
- [ ] Touch target sizes appropriate
- [ ] Color contrast meets WCAG standards

## 🐛 Bug Reporting

### **Bug Report Template**

```markdown
## Bug Description
[Clear description of the issue]

## Steps to Reproduce
1. Step one
2. Step two
3. Step three

## Expected Behavior
[What should happen]

## Actual Behavior
[What actually happens]

## Environment
- **Platform**: [iOS/Android/Web/Desktop]
- **OS Version**: [Version]
- **App Version**: [Version]
- **Flutter Version**: [Version]

## Additional Information
- Screenshots (if applicable)
- Error logs (if available)
- Network conditions
- Device specifications
```

### **Testing Tools**

#### **Debugging Tools**
- **Flutter Inspector** - Widget tree inspection
- **Dart Observatory** - Performance profiling
- **Network Profiler** - API call monitoring
- **Memory Profiler** - Memory usage analysis

#### **Monitoring Tools**
- **Firebase Crashlytics** - Crash reporting
- **Firebase Performance** - Performance monitoring
- **Sentry** - Error tracking
- **Mixpanel** - User analytics

## 🎯 Testing Best Practices

### **Test Organization**

```dart
// Group related tests
group('OrderService - Creation', () {
  // Test order creation scenarios
});

group('OrderService - Validation', () {
  // Test validation logic
});

group('OrderService - Sync', () {
  // Test synchronization behavior
});
```

### **Test Data Management**

```dart
// Use builders for complex test data
class OrderTestBuilder {
  String? _id;
  String? _customerName;
  OrderStatus? _status;

  OrderTestBuilder id(String id) {
    _id = id;
    return this;
  }

  OrderTestBuilder customerName(String name) {
    _customerName = name;
    return this;
  }

  Order build() {
    return Order(
      id: _id ?? 'default-id',
      customerName: _customerName ?? 'Default Customer',
      status: _status ?? OrderStatus.pending,
    );
  }
}
```

### **Async Testing**

```dart
// Properly handle async operations
test('should handle async operations correctly', () async {
  // Arrange
  final completer = Completer<Order>();

  // Act
  orderService.createOrder(orderData).then(completer.complete);

  // Assert
  final order = await completer.future;
  expect(order.id, isNotEmpty);
});
```

## 📈 Continuous Testing

### **CI/CD Integration**

```yaml
# GitHub Actions workflow
name: Tests

on: [push, pull_request]

jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v2
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.8.1'

      - name: Install dependencies
        run: flutter pub get

      - name: Run tests
        run: flutter test --coverage

      - name: Upload coverage
        uses: codecov/codecov-action@v3
```

### **Automated Testing**

```dart
// Automated regression tests
class RegressionTestSuite {
  static Future<void> runAllRegressionTests() async {
    await _testCriticalUserFlows();
    await _testPerformanceBenchmarks();
    await _testSecurityScenarios();
    await _testCompatibilityMatrix();
  }
}
```

---

**This comprehensive testing guide ensures the DulhaHouse Order Management System maintains high quality and reliability across all platforms and usage scenarios.**
