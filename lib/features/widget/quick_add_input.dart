/// Input model and validation for the Quick Add flow.
///
/// This file is pure Dart with no Flutter dependency so the rules can be
/// unit tested without a widget binding. Saving itself goes through the
/// existing `OrderService.createOrder`, which writes to the local offline
/// database with sync status pending and only triggers sync as a
/// fire-and-forget step, so a Quick Add save never needs the network.
library;

import '../../shared/constants/measurement_fields.dart';

/// Measurements that take a number, not free text.
///
/// Mirrors the rule in `OrderMeasurementsEditor`: every field is numeric
/// except Shoulder and Turban, which accept alphanumeric values.
const Set<String> _alphanumericMeasurementFields = {'Shoulder', 'Turban'};

/// The data a Quick Add save carries. Amounts default to zero because a
/// quick measurement entry is completed later in the full order screen.
class QuickAddInput {
  const QuickAddInput({
    required this.customerName,
    required this.phone,
    required this.deliveryDate,
    required this.measurements,
    this.total = 0.0,
    this.paid = 0.0,
    this.notes,
  });

  /// Customer name, trimmed, never empty after validation.
  final String customerName;

  /// Phone number, trimmed, may be empty.
  final String phone;

  /// Delivery date, defaults to seven days from now.
  final DateTime deliveryDate;

  /// Measurements with empty values removed and keys and values trimmed.
  final Map<String, String> measurements;

  /// Order total, zero for a quick entry.
  final double total;

  /// Amount already paid, zero for a quick entry.
  final double paid;

  /// Optional free text note, null when blank.
  final String? notes;
}

/// Default delivery date for a Quick Add order, matching the create order
/// screen, which defaults to seven days from now.
DateTime defaultQuickAddDeliveryDate([DateTime? now]) =>
    (now ?? DateTime.now()).add(const Duration(days: 7));

/// Removes empty measurements and trims keys and values.
///
/// Unknown keys are kept as entered, so a future measurement field still
/// round trips instead of being silently dropped.
Map<String, String> cleanMeasurements(Map<String, String> raw) {
  final cleaned = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key.trim();
    final value = entry.value.trim();
    if (key.isEmpty || value.isEmpty) continue;
    cleaned[key] = value;
  }
  return cleaned;
}

/// Validates a Quick Add form and returns every problem found.
///
/// Returns an empty list when the input is valid. Validation problems are
/// shown on the Quick Add screen, never swallowed, and the save does not
/// run until the list is empty.
List<String> validateQuickAddInput({
  required String customerName,
  required String phone,
  required Map<String, String> measurements,
}) {
  final errors = <String>[];

  if (customerName.trim().isEmpty) {
    errors.add('Customer name is required.');
  }

  final trimmedPhone = phone.trim();
  if (trimmedPhone.isNotEmpty) {
    final digits = trimmedPhone.replaceAll(RegExp('[^0-9]'), '');
    if (digits.length < 7) {
      errors.add('Phone number looks too short, check it and try again.');
    }
  }

  final cleaned = cleanMeasurements(measurements);
  if (cleaned.isEmpty) {
    errors.add('Add at least one measurement.');
  }

  for (final entry in cleaned.entries) {
    if (_alphanumericMeasurementFields.contains(entry.key)) continue;
    if (allMeasurementFields.contains(entry.key) &&
        double.tryParse(entry.value) == null) {
      errors.add('"${entry.key}" must be a number.');
    }
  }

  return errors;
}

/// Builds a validated [QuickAddInput] or returns null when invalid.
///
/// The [errors] list is filled with the validation problems, in the same
/// order [validateQuickAddInput] reports them.
QuickAddInput? buildQuickAddInput({
  required String customerName,
  required String phone,
  required DateTime deliveryDate,
  required Map<String, String> measurements,
  double total = 0.0,
  double paid = 0.0,
  String? notes,
  List<String>? errors,
}) {
  final found = validateQuickAddInput(
    customerName: customerName,
    phone: phone,
    measurements: measurements,
  );
  errors?.addAll(found);
  if (found.isNotEmpty) return null;

  final trimmedNotes = notes?.trim();
  return QuickAddInput(
    customerName: customerName.trim(),
    phone: phone.trim(),
    deliveryDate: deliveryDate,
    measurements: cleanMeasurements(measurements),
    total: total,
    paid: paid,
    notes: trimmedNotes == null || trimmedNotes.isEmpty ? null : trimmedNotes,
  );
}
