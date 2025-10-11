# 👥 Development Guide

## Overview

This guide provides comprehensive instructions for developers who want to contribute to the DulhaHouse Order Management System (FDH). It covers coding standards, development workflow, testing practices, and contribution guidelines.

## 🎯 Contributing Philosophy

### **Core Principles**
- **Quality First**: Every contribution must improve code quality
- **User-Centric**: Features should solve real user problems
- **Maintainable**: Code should be easy to understand and modify
- **Reliable**: Changes must not break existing functionality

### **Development Mindset**
- **Think Long-Term**: Consider future maintenance and extensibility
- **Collaborate**: Work with other developers and stakeholders
- **Learn Continuously**: Stay updated with Flutter and Dart best practices
- **Test Thoroughly**: Ensure reliability through comprehensive testing

## 🛠️ Development Environment

### **Required Tools**

#### **Flutter Development**
```bash
# Install Flutter SDK (latest stable)
git clone https://github.com/flutter/flutter.git -b stable
export PATH="$PATH:`pwd`/flutter/bin"

# Verify installation
flutter doctor
flutter --version
```

#### **Development Tools**
- **Android Studio**: Latest stable version for Android development
- **Visual Studio Code**: With Flutter and Dart extensions
- **Xcode**: 14.0+ (macOS only for iOS development)
- **Git**: Version control system

#### **Recommended Extensions**
```json
// VS Code extensions.json
{
  "recommendations": [
    "Dart-Code.dart-code",
    "Dart-Code.flutter",
    "ms-vscode.vscode-json",
    "esbenp.prettier-vscode",
    "ms-vscode.vscode-eslint"
  ]
}
```

### **Project Setup**

```bash
# Clone repository
git clone https://github.com/your-org/fdh.git
cd fdh

# Install dependencies
flutter pub get

# Run initial setup
flutter doctor

# Verify project structure
flutter analyze

# Run tests
flutter test
```

## 📝 Coding Standards

### **Dart Language Guidelines**

#### **Effective Dart Compliance**
FDH follows the [Effective Dart](https://dart.dev/guides/language/effective-dart) guidelines:

```dart
// ✅ Good: Use final where possible
final String userName;

// ✅ Good: Use const constructors
const Text('Hello World');

// ✅ Good: Prefer expression bodies for simple functions
String get displayName => '$firstName $lastName';

// ✅ Good: Use cascades for fluent APIs
final order = Order()
  ..id = 'order_123'
  ..customerName = 'John Doe'
  ..status = OrderStatus.pending;
```

#### **Naming Conventions**
```dart
// Classes and enums: PascalCase
class OrderService {}
enum OrderStatus {}

// Methods and functions: camelCase
Future<Order> getOrderById(String id) async {}

// Constants: camelCase with k prefix
const kDefaultTimeout = Duration(seconds: 30);

// Private members: _camelCase
class _OrderRepository {
  final String _baseUrl;
}
```

### **Code Style Guidelines**

#### **Import Organization**
```dart
// 1. Dart imports
import 'dart:async';
import 'dart:convert';

// 2. Flutter imports
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// 3. Third-party packages (alphabetical)
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

// 4. Project imports (relative paths)
import '../models/order.dart';
import '../services/order_service.dart';
```

#### **Code Formatting**
```dart
// Use flutter format for consistent formatting
flutter format lib/

// Configure in analysis_options.yaml
include: package:flutter_lints/flutter.yaml

linter:
  rules:
    - avoid_print
    - prefer_const_constructors
    - prefer_final_fields
    - use_key_in_widget_constructors
```

### **Architecture Patterns**

#### **Clean Architecture Implementation**
```
┌─────────────────────────────────────────────────┐
│                UI Layer                         │
├─────────────────────────────────────────────────┤
│  • Widgets (Stateless/Stateful)                 │
│  • Screens and Navigation                       │
│  • Theme and Styling                            │
├─────────────────────────────────────────────────┤
│              State Layer                        │
├─────────────────────────────────────────────────┤
│  • Riverpod Providers                           │
│  • State Notifiers                              │
│  • Change Notifiers                             │
├─────────────────────────────────────────────────┤
│              Domain Layer                       │
├─────────────────────────────────────────────────┤
│  • Use Cases                                    │
│  • Business Logic                               │
│  • Domain Models                                │
├─────────────────────────────────────────────────┤
│              Data Layer                         │
├─────────────────────────────────────────────────┤
│  • Repositories                                 │
│  • Data Sources (API, Local DB)                 │
│  • DTOs and Mappers                             │
└─────────────────────────────────────────────────┘
```

#### **Service Layer Pattern**
```dart
// Abstract service interface
abstract class OrderService {
  Future<List<Order>> getOrders();
  Future<Order> createOrder(OrderData data);
  Future<void> updateOrder(String id, OrderData data);
}

// Implementation
class OrderServiceImpl implements OrderService {
  final OrderRepository _repository;
  final NetworkService _networkService;

  @override
  Future<List<Order>> getOrders() async {
    try {
      // Try network first
      final orders = await _repository.getOrdersFromApi();
      // Cache locally
      await _repository.cacheOrders(orders);
      return orders;
    } catch (e) {
      // Fallback to local cache
      return _repository.getCachedOrders();
    }
  }
}
```

## 🧪 Testing Standards

### **Testing Pyramid**

```
┌─────────────────────────────────────────────────┐
│              Integration Tests                  │
│              (Flutter Widget Tests)             │
├─────────────────────────────────────────────────┤
│              Service Tests                      │
│              (Business Logic)                    │
├─────────────────────────────────────────────────┤
│              Unit Tests                         │
│              (Pure Functions)                    │
└─────────────────────────────────────────────────┘
```

### **Unit Testing**

```dart
// Example unit test
void main() {
  group('OrderService', () {
    late OrderService orderService;
    late MockOrderRepository mockRepository;

    setUp(() {
      mockRepository = MockOrderRepository();
      orderService = OrderService(mockRepository);
    });

    test('should return orders from repository', () async {
      // Arrange
      final mockOrders = [Order(id: '1', name: 'Test Order')];
      when(() => mockRepository.getOrders())
          .thenAnswer((_) async => mockOrders);

      // Act
      final result = await orderService.getOrders();

      // Assert
      expect(result, equals(mockOrders));
      verify(() => mockRepository.getOrders()).called(1);
    });
  });
}
```

### **Widget Testing**

```dart
// Example widget test
void main() {
  group('OrderListWidget', () {
    testWidgets('should display orders when loaded', (tester) async {
      // Arrange
      final orders = [Order(id: '1', name: 'Test Order')];

      // Act
      await tester.pumpWidget(
        MaterialApp(
          home: OrderListWidget(orders: orders),
        ),
      );

      // Assert
      expect(find.text('Test Order'), findsOneWidget);
      expect(find.byType(ListTile), findsOneWidget);
    });
  });
}
```

### **Integration Testing**

```dart
// Example integration test
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Order Management Flow', () {
    testWidgets('should complete full order lifecycle', (tester) async {
      // Test complete user journey
      // 1. Navigate to orders screen
      // 2. Create new order
      // 3. Verify real-time sync
      // 4. Check offline functionality
    });
  });
}
```

## 🔄 Development Workflow

### **Git Workflow**

#### **Branch Strategy**
```bash
# Feature development
git checkout -b feature/new-order-screen

# Bug fixes
git checkout -b fix/order-sync-issue

# Hotfixes
git checkout -b hotfix/critical-bug

# Releases
git checkout -b release/v1.2.0
```

#### **Commit Conventions**
```bash
# Format: type(scope): description

# Types: feat, fix, docs, style, refactor, test, chore
git commit -m "feat(orders): add order creation screen"
git commit -m "fix(sync): resolve real-time sync timing issue"
git commit -m "docs: update API integration guide"
git commit -m "test: add order service unit tests"
```

#### **Pull Request Process**
1. **Create Feature Branch** from `develop`
2. **Implement Changes** with tests
3. **Update Documentation** if needed
4. **Create Pull Request** with description
5. **Code Review** by at least one maintainer
6. **Merge** after approval and tests pass

### **Code Review Guidelines**

#### **What to Review**
- **Functionality**: Does it work as intended?
- **Code Quality**: Follows standards and best practices?
- **Tests**: Adequate test coverage?
- **Documentation**: Updated if needed?
- **Performance**: No performance regressions?

#### **Review Checklist**
```markdown
- [ ] Code follows project style guidelines
- [ ] Tests are included and passing
- [ ] Documentation is updated
- [ ] No linting errors
- [ ] Performance impact considered
- [ ] Security implications reviewed
- [ ] Backward compatibility maintained
```

## 🚀 Feature Development Process

### **1. Planning Phase**

#### **Feature Requirements**
```markdown
# Feature: Order Search and Filtering

## Requirements
- [ ] Search orders by customer name
- [ ] Filter by order status
- [ ] Filter by date range
- [ ] Real-time search updates
- [ ] Keyboard shortcuts support

## Technical Considerations
- Debounced search input
- Indexed database queries
- Real-time sync integration
- Mobile-responsive design
```

#### **Technical Design**
```dart
// High-level design decisions
class SearchFeature {
  // Architecture approach
  // State management strategy
  // Data flow diagram
  // Integration points
}
```

### **2. Implementation Phase**

#### **Step-by-Step Development**
```bash
# 1. Create feature branch
git checkout -b feature/order-search

# 2. Implement core functionality
# Start with domain models and business logic

# 3. Add UI components
# Build responsive, accessible interface

# 4. Integrate with existing services
# Connect to sync, database, and real-time services

# 5. Add comprehensive tests
# Unit tests, widget tests, integration tests

# 6. Update documentation
# API docs, user guides, technical documentation
```

### **3. Testing Phase**

#### **Testing Strategy**
```dart
// Multi-layered testing approach
class FeatureTesting {
  void runCompleteTestSuite() {
    // 1. Unit tests - Pure functions and logic
    _runUnitTests();

    // 2. Widget tests - UI components
    _runWidgetTests();

    // 3. Integration tests - Full user flows
    _runIntegrationTests();

    // 4. Manual testing - Real device validation
    _runManualTests();
  }
}
```

### **4. Review and Deployment**

#### **Quality Assurance**
```markdown
## QA Checklist

### Code Quality
- [ ] Static analysis passes (0 errors)
- [ ] Code coverage > 80%
- [ ] No performance regressions
- [ ] Security review completed

### Functionality
- [ ] All requirements implemented
- [ ] Edge cases handled
- [ ] Error scenarios covered
- [ ] Cross-platform compatibility

### User Experience
- [ ] Intuitive interface
- [ ] Responsive design
- [ ] Accessibility compliance
- [ ] Performance meets targets
```

## 📚 Documentation Standards

### **Code Documentation**

#### **Class Documentation**
```dart
/// Service responsible for managing order synchronization
/// across local and remote data sources.
///
/// This service handles:
/// - Real-time order updates via Supabase
/// - Background synchronization scheduling
/// - Conflict resolution between local and remote data
/// - Network-aware sync strategies
///
/// Example usage:
/// ```dart
/// final syncService = OrderSyncService(database, supabaseClient);
/// await syncService.initialize();
/// ```
class OrderSyncService {
  // Implementation
}
```

#### **Method Documentation**
```dart
/// Creates a new order with validation and synchronization.
///
/// Throws [OrderValidationException] if order data is invalid.
/// Throws [NetworkException] if sync fails.
///
/// Returns the created order with generated ID.
///
/// Example:
/// ```dart
/// final order = await orderService.createOrder(orderData);
/// print('Created order: ${order.id}');
/// ```
Future<Order> createOrder(OrderData orderData) async {
  // Implementation
}
```

### **README and Guides**

#### **Structure Guidelines**
```markdown
# Section Title

## Subsection

### Detailed Information

- Bullet points for key information
- Code examples in fenced blocks
- Links to related documentation
- Screenshots where helpful

## Code Examples

```dart
// Clear, concise code examples
// With explanatory comments
class Example {
  void method() {
    // Implementation
  }
}
```

## Troubleshooting

### Common Issues

**Issue Title**
- Problem description
- Root cause explanation
- Step-by-step solution
- Prevention tips
```

## 🔧 Tool Configuration

### **Analysis Options**

```yaml
# analysis_options.yaml
include: package:flutter_lints/flutter.yaml

analyzer:
  exclude:
    - lib/**/*.g.dart
    - lib/**/*.freezed.dart

linter:
  rules:
    # Essential rules
    - avoid_print
    - prefer_const_constructors
    - prefer_final_fields

    # Code quality
    - avoid_types_as_parameter_names
    - use_key_in_widget_constructors
    - prefer_single_quotes

    # Performance
    - avoid_slow_async_io
    - prefer_void_callback
```

### **Pre-commit Hooks**

```bash
# Install pre-commit hooks
pre-commit install

# .pre-commit-config.yaml
repos:
  - repo: https://github.com/pre-commit/pre-commit-hooks
    rev: v4.4.0
    hooks:
      - id: trailing-whitespace
      - id: end-of-file-fixer
      - id: check-yaml
      - id: check-added-large-files

  - repo: https://github.com/dart-lang/dart-format
    rev: main
    hooks:
      - id: dart-format
```

## 🚨 Common Pitfalls

### **Performance Issues**
```dart
// ❌ Bad: Heavy computation in build method
@override
Widget build(BuildContext context) {
  final expensiveData = _calculateExpensiveData(); // Don't do this!
  return ListView.builder(
    itemCount: expensiveData.length,
    itemBuilder: (context, index) => Text(expensiveData[index]),
  );
}

// ✅ Good: Use provider or memoization
@override
Widget build(BuildContext context) {
  final data = ref.watch(expensiveDataProvider);
  return ListView.builder(
    itemCount: data.length,
    itemBuilder: (context, index) => Text(data[index]),
  );
}
```

### **Memory Leaks**
```dart
// ❌ Bad: Not disposing of controllers
class MyWidget extends StatefulWidget {
  @override
  _MyWidgetState createState() => _MyWidgetState();
}

class _MyWidgetState extends State<MyWidget> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose(); // ✅ Good: Always dispose
    super.dispose();
  }
}
```

### **State Management Issues**
```dart
// ❌ Bad: Direct service calls in widgets
class OrderScreen extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final orders = OrderService().getOrders(); // Don't do this!
    return ListView.builder(...);
  }
}

// ✅ Good: Use providers
class OrderScreen extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(orderServiceProvider);
    return orders.when(...);
  }
}
```

## 🎓 Learning Resources

### **Essential Reading**
- **[Effective Dart](https://dart.dev/guides/language/effective-dart)** - Language best practices
- **[Flutter Documentation](https://docs.flutter.dev/)** - Official guides and API reference
- **[Riverpod Documentation](https://riverpod.dev/)** - State management patterns
- **[Clean Architecture](https://blog.cleancoder.com/uncle-bob/2012/08/13/the-clean-architecture.html)** - Architecture principles

### **Recommended Books**
- **"Clean Code" by Robert C. Martin** - Code quality principles
- **"Refactoring" by Martin Fowler** - Refactoring techniques
- **"Domain-Driven Design" by Eric Evans** - Domain modeling

### **Online Communities**
- **[Flutter Community](https://flutter.dev/community)** - Official community resources
- **[Stack Overflow](https://stackoverflow.com/questions/tagged/flutter)** - Q&A platform
- **[Reddit r/FlutterDev](https://reddit.com/r/FlutterDev)** - Community discussions

## 📞 Getting Help

### **Support Channels**
1. **Documentation**: Check this guide and project docs first
2. **Issues**: Create GitHub issue for bugs and feature requests
3. **Discussions**: Use GitHub discussions for questions and ideas
4. **Team Chat**: Internal communication for urgent issues

### **When to Ask for Help**
- **Stuck on Architecture**: Design decisions and patterns
- **Performance Issues**: Optimization and profiling questions
- **Platform-Specific Problems**: iOS/Android/Web specific issues
- **Integration Challenges**: External service integration problems

---

**This development guide ensures consistent, high-quality contributions that maintain FDH's standards of excellence while fostering a collaborative development environment.**
