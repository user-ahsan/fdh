/// Quick Add screen, opened from the Android home widget.
///
/// This is a new screen, so it is built cleanly on the app theme and the
/// existing building blocks: OrderMeasurementsEditor for the measurements
/// and DeliveryDateSelector for the delivery date. It reuses the existing
/// create order flow, OrderService.createOrder, and does not rewrite it.
///
/// The save is offline first. `OrderService.createOrder` writes the order
/// to the local database with sync status pending and only triggers sync
/// as a fire-and-forget step, so tapping Save works with no network and
/// the order syncs later when the connection returns.
///
/// The screen never fails silently: validation problems are listed on the
/// screen, and a save failure shows an error message and keeps the entered
/// data so nothing is lost.
library;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../shared/providers/providers.dart';
import '../../../../shared/widgets/delivery_date_selector.dart';
import '../../../../shared/widgets/order_measurements_editor.dart';
import '../../quick_add_input.dart';
import '../../quick_add_widget_service.dart';

/// Saves a Quick Add order and returns the created order number.
/// Defaults to the real offline order flow.
typedef QuickAddSaveOrder =
    Future<String> Function(QuickAddInput input);

/// Quick Add: customer, phone, delivery date and measurements, then save.
///
/// [onSave] is injectable so widget tests can prove the offline save path
/// is called with the cleaned input without touching the real database.
class QuickAddScreen extends HookConsumerWidget {
  const QuickAddScreen({super.key, this.onSave, this.prefilledCustomerName});

  /// Override for the save step, used by tests. When null, the screen uses
  /// `OrderService.createOrder` through `orderServiceProvider`.
  final QuickAddSaveOrder? onSave;

  /// Optional customer name carried on the deep link.
  final String? prefilledCustomerName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nameController = useTextEditingController(
      text: prefilledCustomerName ?? '',
    );
    final phoneController = useTextEditingController();
    final notesController = useTextEditingController();
    final deliveryDate = useState<DateTime>(defaultQuickAddDeliveryDate());
    final measurements = useState<Map<String, String>>({});
    final errors = useState<List<String>>([]);
    final isSaving = useState<bool>(false);

    Future<void> saveOrder() async {
      if (isSaving.value) return;
      final foundErrors = <String>[];
      final input = buildQuickAddInput(
        customerName: nameController.text,
        phone: phoneController.text,
        deliveryDate: deliveryDate.value,
        measurements: measurements.value,
        notes: notesController.text,
        errors: foundErrors,
      );
      if (input == null) {
        errors.value = foundErrors;
        return;
      }
      errors.value = const [];
      isSaving.value = true;
      try {
        final save = onSave ??
            (QuickAddInput value) async {
              final created =
                  await ref.read(orderServiceProvider).createOrder(
                        customerName: value.customerName,
                        phone: value.phone,
                        deliveryDate: value.deliveryDate,
                        notes: value.notes,
                        measurements: value.measurements,
                      );
              return created.orderNumber;
            };
        final createdOrderNumber = await save(input);
        if (onSave == null) {
          // Real save path only: refresh the home widget label with the
          // new pending count. Best effort, a widget failure must never
          // undo a saved order.
          try {
            final pending =
                await ref.read(orderServiceProvider).getPendingSyncCount();
            await const QuickAddWidgetService()
                .refreshWidget(pendingOrders: pending);
          } catch (_) {
            // Widget refresh is best effort, the order is already saved.
          }
        }
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Order $createdOrderNumber saved offline, it will sync when you are back online.',
            ),
          ),
        );
        Navigator.of(context).pop(createdOrderNumber);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not save the order: $e. Nothing was lost, try again.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      } finally {
        isSaving.value = false;
      }
    }

    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Quick Add'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'New order, saved offline',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Add a customer and a measurement. The order is stored on this device and syncs when you are back online.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            if (errors.value.isNotEmpty)
              Card(
                color: colorScheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Please fix the following:',
                        style: TextStyle(
                          color: colorScheme.onErrorContainer,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final error in errors.value)
                        Text(
                          '• $error',
                          style: TextStyle(color: colorScheme.onErrorContainer),
                        ),
                    ],
                  ),
                ),
              ),
            if (errors.value.isNotEmpty) const SizedBox(height: 16),
            TextField(
              key: const Key('quick_add_customer_name'),
              controller: nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Customer name',
                hintText: 'Enter customer name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('quick_add_phone'),
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone (optional)',
                hintText: 'Enter phone number',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            DeliveryDateSelector(
              selectedDate: deliveryDate.value,
              onDateChanged: (date) => deliveryDate.value = date,
            ),
            const SizedBox(height: 16),
            OrderMeasurementsEditor(
              initialMeasurements: measurements.value,
              onChanged: (updated) => measurements.value = updated,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('quick_add_notes'),
              controller: notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Enter any additional notes or instructions...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('quick_add_save'),
                onPressed: isSaving.value ? null : saveOrder,
                icon: isSaving.value
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.check),
                label: Text(isSaving.value ? 'Saving...' : 'Save order'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed:
                    isSaving.value ? null : () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
