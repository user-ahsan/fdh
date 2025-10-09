import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../shared/models/order_detail.dart';

/// State for editable print preview data
class PrintDataState {
  final List<EditableGarmentItem> garments;
  final double advanced;
  final bool isLoading;
  final String? error;

  const PrintDataState({
    required this.garments,
    this.advanced = 0.0,
    this.isLoading = false,
    this.error,
  });

  PrintDataState copyWith({
    List<EditableGarmentItem>? garments,
    double? advanced,
    bool? isLoading,
    String? error,
  }) {
    return PrintDataState(
      garments: garments ?? this.garments,
      advanced: advanced ?? this.advanced,
      isLoading: isLoading ?? this.isLoading,
      error: error ?? this.error,
    );
  }

  /// Calculate total amount from all garments
  double get total {
    return garments.fold(0.0, (sum, garment) => sum + garment.subTotal);
  }

  /// Calculate balance (total - advanced)
  double get balance {
    return total - advanced;
  }
}

/// Editable garment item for the print preview
class EditableGarmentItem {
  final String id;
  final String type;
  final String displayName;
  int quantity;
  double rate;
  final String? notes;

  EditableGarmentItem({
    required this.id,
    required this.type,
    required this.displayName,
    required this.quantity,
    this.rate = 0.0,
    this.notes,
  });

  /// Calculate subtotal (quantity × rate)
  double get subTotal => quantity * rate;

  EditableGarmentItem copyWith({
    String? id,
    String? type,
    String? displayName,
    int? quantity,
    double? rate,
    String? notes,
  }) {
    return EditableGarmentItem(
      id: id ?? this.id,
      type: type ?? this.type,
      displayName: displayName ?? this.displayName,
      quantity: quantity ?? this.quantity,
      rate: rate ?? this.rate,
      notes: notes ?? this.notes,
    );
  }
}

/// Provider for print data state
final printDataProvider =
    StateNotifierProvider<PrintDataNotifier, PrintDataState>((ref) {
      return PrintDataNotifier();
    });

/// Notifier for managing print data state
class PrintDataNotifier extends StateNotifier<PrintDataState> {
  PrintDataNotifier() : super(const PrintDataState(garments: []));

  /// Initialize with order data
  void initializeWithOrder(OrderDetail order) {
    final garments = order.garments
        .map(
          (garment) => EditableGarmentItem(
            id: garment.id,
            type: garment.type,
            displayName: garment.displayName,
            quantity: garment.quantity,
            rate: garment.rate,
            notes: garment.notes,
          ),
        )
        .toList();

    state = state.copyWith(
      garments: garments,
      advanced: order.paid, // Initialize from order.paid
      isLoading: false,
      error: null,
    );
  }

  /// Update garment rate
  void updateGarmentRate(String garmentId, double rate) {
    final updatedGarments = state.garments.map((garment) {
      if (garment.id == garmentId) {
        return garment.copyWith(rate: rate);
      }
      return garment;
    }).toList();

    state = state.copyWith(garments: updatedGarments);
  }

  /// Update garment quantity
  void updateGarmentQuantity(String garmentId, int quantity) {
    final updatedGarments = state.garments.map((garment) {
      if (garment.id == garmentId) {
        return garment.copyWith(quantity: quantity);
      }
      return garment;
    }).toList();

    state = state.copyWith(garments: updatedGarments);
  }

  /// Update advanced amount
  void updateAdvanced(double advanced) {
    state = state.copyWith(advanced: advanced);
  }

  /// Set loading state
  void setLoading(bool isLoading) {
    state = state.copyWith(isLoading: isLoading);
  }

  /// Set error state
  void setError(String? error) {
    state = state.copyWith(error: error, isLoading: false);
  }

  /// Clear error
  void clearError() {
    state = state.copyWith(error: null);
  }

  /// Validate all inputs
  bool validateInputs() {
    // Check if all quantities are valid (> 0)
    for (final garment in state.garments) {
      if (garment.quantity <= 0) {
        setError('Quantity must be greater than 0');
        return false;
      }
    }

    // Check if all rates are valid (>= 0)
    for (final garment in state.garments) {
      if (garment.rate < 0) {
        setError('Rate cannot be negative');
        return false;
      }
    }

    // Check if advanced is valid (>= 0 and <= total)
    if (state.advanced < 0) {
      setError('Advanced amount cannot be negative');
      return false;
    }

    if (state.advanced > state.total) {
      setError('Advanced amount cannot exceed total');
      return false;
    }

    return true;
  }
}
