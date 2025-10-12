import 'package:uuid/uuid.dart';
import 'base_use_case.dart';
import '../repositories/order_repository.dart';
import '../../features/orders/data/db/app_database.dart';
import '../../features/sync/data/sync_service.dart';
import '../services/orders/order_numbering_service.dart';

/// Input data for creating an order
class CreateOrderInput {
  final String customerName;
  final String phone;
  final String? address;
  final DateTime deliveryDate;
  final String? notes;
  final double total;
  final double paid;
  final int garmentCount;
  final Map<String, String> measurements;

  CreateOrderInput({
    required this.customerName,
    required this.phone,
    this.address,
    required this.deliveryDate,
    this.notes,
    this.total = 0.0,
    this.paid = 0.0,
    this.garmentCount = 0,
    this.measurements = const {},
  });

  /// Validate the input data
  List<String> validate() {
    final errors = <String>[];

    if (customerName.trim().isEmpty) {
      errors.add('Customer name is required');
    }

    if (phone.trim().isEmpty) {
      errors.add('Phone number is required');
    } else if (phone.length < 10) {
      errors.add('Phone number must be at least 10 digits');
    }

    if (deliveryDate.isBefore(DateTime.now())) {
      errors.add('Delivery date cannot be in the past');
    }

    if (total < 0) {
      errors.add('Total amount cannot be negative');
    }

    if (paid < 0) {
      errors.add('Paid amount cannot be negative');
    }

    if (paid > total) {
      errors.add('Paid amount cannot exceed total amount');
    }

    return errors;
  }

  bool get isValid => validate().isEmpty;
}

/// Use case for creating a new order
///
/// This encapsulates the complete business logic for order creation:
/// 1. Validates input data
/// 2. Generates order number
/// 3. Creates order entity
/// 4. Saves to repository
/// 5. Triggers background sync
class CreateOrderUseCase implements BaseUseCase<CreateOrderInput, Order> {
  final OrderRepository _repository;
  final SyncService _syncService;
  final OrderNumberingService _numberingService;

  CreateOrderUseCase(
    this._repository,
    this._syncService,
    this._numberingService,
  );

  @override
  Future<Order> execute(CreateOrderInput input) async {
    // Step 1: Validate input
    final validationErrors = input.validate();
    if (validationErrors.isNotEmpty) {
      throw OrderValidationException(
        'Order validation failed',
        errors: validationErrors,
      );
    }

    // Step 2: Generate order number
    final orderNumber = await _numberingService.generateOrderNumber();

    // Step 3: Create order entity
    final now = DateTime.now().toUtc();
    final orderId = const Uuid().v4();

    final order = Order(
      id: orderId,
      orderNumber: orderNumber,
      customerName: input.customerName.trim(),
      phone: input.phone.trim(),
      address: input.address?.trim() ?? '',
      deliveryDate: input.deliveryDate.toUtc(),
      notes: input.notes?.trim() ?? '',
      total: input.total,
      paid: input.paid,
      remaining: input.total - input.paid,
      status: 'pending',
      syncStatus: 'pending',
      orderReceivedAt: now,
      createdAt: now,
      updatedAt: now,
      deleted: false,
      reminderEnabled: false,
      reminderDaysBeforeDelivery: 1,
      reminderTime: '09:00',
    );

    // Step 4: Save to repository
    final createdOrder = await _repository.create(order);

    // Step 5: Trigger background sync (fire-and-forget)
    // Don't block order creation on sync
    _syncService
        .syncPendingOrdersWithResult()
        .timeout(const Duration(seconds: 5))
        .catchError((e) {
          print('[CreateOrderUseCase] Background sync failed: $e');
          // Don't throw - sync failures shouldn't block order creation
          return false;
        });

    // Step 6: Clear order number cache
    _numberingService.clearCache();

    return createdOrder;
  }
}

/// Exception thrown when order validation fails
class OrderValidationException implements Exception {
  final String message;
  final List<String> errors;

  OrderValidationException(this.message, {required this.errors});

  @override
  String toString() {
    return '$message: ${errors.join(", ")}';
  }
}
