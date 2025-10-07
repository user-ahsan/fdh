import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/models/garment_type.dart';
import '../../../data/db/app_database.dart';
import '../../../../../shared/widgets/image_attachment_widget.dart';
import '../../../../../shared/services/core/detailed_logger.dart';
import '../../../../../shared/services/core/performance_logger.dart';
import '../../../../../shared/services/notifications/timezone_helper.dart';

// Import all the new widgets
import '../../../../../shared/widgets/delivery_date_selector.dart';
import '../../../../../shared/widgets/order_measurements_editor.dart';
import '../../../../../shared/widgets/order_reminder_widget.dart';
import '../../widgets/custom_order_number_field.dart';
import '../../widgets/customer_info_section.dart';
import '../../widgets/payment_info_section.dart';
import '../../widgets/order_notes_field.dart';
import '../../widgets/garment_selection_section.dart';

class CreateOrderScreen extends HookConsumerWidget {
  final String? orderId; // If provided, this is an edit operation

  const CreateOrderScreen({Key? key, this.orderId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    DetailedLogger.ui(
      'CreateOrderScreen built',
      metadata: {'isEditMode': orderId != null, 'orderId': orderId},
    );

    final formKey = useMemoized(() => GlobalKey<FormState>());

    // Controllers
    final customOrderNumberController = useTextEditingController();
    final customerNameController = useTextEditingController();
    final phoneController = useTextEditingController();
    final notesController = useTextEditingController();
    final totalController = useTextEditingController();
    final paidController = useTextEditingController();

    // Focus nodes for sequential focus management
    final customOrderNumberFocusNode = useFocusNode();
    final customerNameFocusNode = useFocusNode();
    final phoneFocusNode = useFocusNode();
    final notesFocusNode = useFocusNode();

    // State
    final deliveryDate = useState<DateTime>(
      DateTime.now().add(const Duration(days: 7)),
    );
    final selectedGarmentIds = useState<Set<String>>({});
    final garmentQuantities = useState<Map<String, int>>({});
    final measurements = useState<Map<String, String>>({});
    final remainingAmount = useState<double>(0.0);
    final attachments = useState<List<Attachment>>([]);
    final isLoading = useState(false);
    final reminderEnabled = useState(false);

    // Load existing order data if editing
    useEffect(() {
      if (orderId != null) {
        _loadOrderData(
          context,
          ref,
          orderId!,
          customerNameController,
          phoneController,
          notesController,
          totalController,
          paidController,
          deliveryDate,
          selectedGarmentIds,
          garmentQuantities,
          measurements,
          attachments,
          reminderEnabled,
        );
      }
      return null;
    }, [orderId]);

    // Stable temporary order id for the lifetime of this screen
    final tempOrderId = useMemoized(
      () => orderId ?? 'temp_${DateTime.now().millisecondsSinceEpoch}',
      [orderId],
    );

    // Focus management callbacks
    void moveToCustomerName() {
      DetailedLogger.ui('Focus moved to customer name');
      customerNameFocusNode.requestFocus();
    }

    void moveToPhone() {
      DetailedLogger.ui('Focus moved to phone');
      phoneFocusNode.requestFocus();
    }

    void dismissKeyboardAndShowDeliveryDate() {
      DetailedLogger.ui('Keyboard dismissed, showing delivery date pills');
      phoneFocusNode.unfocus();
      // Focus will move to measurements when user taps them
    }

    // Update balance amount when payment fields change
    void updateRemainingAmount() {
      final total = double.tryParse(totalController.text) ?? 0.0;
      final paid = double.tryParse(paidController.text) ?? 0.0;
      final remaining = total - paid;
      remainingAmount.value = remaining;

      DetailedLogger.businessLogic(
        'Balance amount updated',
        data: {'total': total, 'paid': paid, 'remaining': remaining},
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(orderId != null ? 'Edit Order' : 'Create Order'),
        actions: [
          if (orderId != null)
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: () => _showDeleteDialog(context, ref, orderId!),
            ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Theme.of(context).colorScheme.surface,
              Theme.of(context).colorScheme.surfaceVariant.withOpacity(0.15),
            ],
          ),
        ),
        child: Form(
          key: formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CustomOrderNumberField(
                  controller: customOrderNumberController,
                  focusNode: customOrderNumberFocusNode,
                  onFieldSubmitted: moveToCustomerName,
                ),
                const SizedBox(height: 20),

                CustomerInfoSection(
                  nameController: customerNameController,
                  phoneController: phoneController,
                  nameFocusNode: customerNameFocusNode,
                  phoneFocusNode: phoneFocusNode,
                  onNameSubmitted: moveToPhone,
                  onPhoneSubmitted: dismissKeyboardAndShowDeliveryDate,
                ),
                const SizedBox(height: 20),

                DeliveryDateSelector(
                  selectedDate: deliveryDate.value,
                  onDateChanged: (date) {
                    DetailedLogger.ui(
                      'Delivery date changed',
                      metadata: {'newDate': date.toIso8601String()},
                    );
                    deliveryDate.value = date;
                  },
                ),
                const SizedBox(height: 20),

                OrderReminderWidget(
                  reminderEnabled: reminderEnabled.value,
                  onReminderEnabledChanged: (enabled) {
                    DetailedLogger.ui(
                      'Reminder enabled changed',
                      metadata: {'enabled': enabled},
                    );
                    reminderEnabled.value = enabled;
                  },
                ),
                const SizedBox(height: 20),

                GarmentSelectionSection(
                  selectedGarmentIds: selectedGarmentIds.value,
                  onChanged: (ids) {
                    DetailedLogger.ui(
                      'Garment selection changed',
                      metadata: {'selectedIds': ids.toList()},
                    );
                    selectedGarmentIds.value = ids;
                  },
                  quantities: garmentQuantities.value,
                  onQuantitiesChanged: (quantities) {
                    DetailedLogger.ui(
                      'Garment quantities changed',
                      metadata: {'quantities': quantities},
                    );
                    garmentQuantities.value = quantities;
                  },
                ),
                const SizedBox(height: 20),

                OrderMeasurementsEditor(
                  initialMeasurements: measurements.value,
                  onChanged: (newMeasurements) {
                    DetailedLogger.ui(
                      'Measurements changed',
                      metadata: {
                        'measurementsCount': newMeasurements.length,
                        'fields': newMeasurements.keys.toList(),
                      },
                    );
                    measurements.value = newMeasurements;
                  },
                ),
                const SizedBox(height: 20),

                OrderNotesField(
                  controller: notesController,
                  focusNode: notesFocusNode,
                ),
                const SizedBox(height: 20),

                _buildAttachmentsSection(
                  context,
                  ref,
                  tempOrderId,
                  attachments,
                ),
                const SizedBox(height: 20),

                PaymentInfoSection(
                  totalController: totalController,
                  paidController: paidController,
                  remainingAmount: remainingAmount.value,
                  onChanged: (_) => updateRemainingAmount(),
                ),
                const SizedBox(height: 24),

                _buildActionButtons(
                  context,
                  ref,
                  formKey,
                  orderId,
                  customOrderNumberController,
                  customerNameController,
                  phoneController,
                  notesController,
                  totalController,
                  paidController,
                  deliveryDate.value,
                  selectedGarmentIds.value,
                  garmentQuantities.value,
                  measurements.value,
                  isLoading,
                  tempOrderId,
                  reminderEnabled.value,
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAttachmentsSection(
    BuildContext context,
    WidgetRef ref,
    String tempOrderId,
    ValueNotifier<List<Attachment>> attachments,
  ) {
    return Card(
      elevation: 1.0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12.0)),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8.0),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8.0),
                  ),
                  child: Icon(
                    Icons.attach_file,
                    size: 20.0,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(width: 12.0),
                Text(
                  'Attachments',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18.0,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const Spacer(),
                if (attachments.value.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12.0,
                      vertical: 4.0,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(9999.0),
                    ),
                    child: Text(
                      '${attachments.value.length}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16.0),
            ImageAttachmentWidget(
              orderId: tempOrderId,
              attachments: attachments.value,
              isTemporary: orderId == null,
              onAttachmentsChanged: () async {
                DetailedLogger.ui('Attachments changed');
                if (orderId != null) {
                  final orderAttachments = await ref
                      .read(ordersDaoProvider)
                      .getAttachmentsForOrder(orderId!);
                  attachments.value = orderAttachments;
                } else {
                  final tempAttachments = await ref
                      .read(imageAttachmentServiceProvider)
                      .getTemporaryAttachments(tempOrderId);
                  attachments.value = tempAttachments;
                }
              },
            ),
            // Show subtle loader text while attachments are processing/uploading
            Builder(
              builder: (context) {
                final hasProcessing = attachments.value.any(
                  (a) => a.syncStatus != 'synced' && a.syncStatus != 'local',
                );
                if (!hasProcessing) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8.0),
                  child: Row(
                    children: const [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Processing attachments...'),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    WidgetRef ref,
    GlobalKey<FormState> formKey,
    String? orderId,
    TextEditingController customOrderNumberController,
    TextEditingController customerNameController,
    TextEditingController phoneController,
    TextEditingController notesController,
    TextEditingController totalController,
    TextEditingController paidController,
    DateTime deliveryDate,
    Set<String> selectedGarmentIds,
    Map<String, int> garmentQuantities,
    Map<String, String> measurements,
    ValueNotifier<bool> isLoading,
    String tempOrderId,
    bool reminderEnabled,
  ) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final bool narrow = constraints.maxWidth < 480;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 20.0),
                label: const Text('Cancel'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: isLoading.value
                    ? null
                    : () => _saveOrder(
                        context,
                        ref,
                        formKey,
                        orderId,
                        customOrderNumberController,
                        customerNameController,
                        phoneController,
                        notesController,
                        totalController,
                        paidController,
                        deliveryDate,
                        selectedGarmentIds,
                        garmentQuantities,
                        measurements,
                        isLoading,
                        tempOrderId,
                        reminderEnabled,
                      ),
                icon: isLoading.value
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        orderId != null ? Icons.update : Icons.check_circle,
                        size: 20.0,
                      ),
                label: Text(orderId != null ? 'Update Order' : 'Create Order'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ],
          );
        }

        return Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 20.0),
                label: const Text('Cancel'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: isLoading.value
                    ? null
                    : () => _saveOrder(
                        context,
                        ref,
                        formKey,
                        orderId,
                        customOrderNumberController,
                        customerNameController,
                        phoneController,
                        notesController,
                        totalController,
                        paidController,
                        deliveryDate,
                        selectedGarmentIds,
                        garmentQuantities,
                        measurements,
                        isLoading,
                        tempOrderId,
                        reminderEnabled,
                      ),
                icon: isLoading.value
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        orderId != null ? Icons.update : Icons.check_circle,
                        size: 20.0,
                      ),
                label: Text(orderId != null ? 'Update Order' : 'Create Order'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12.0),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _loadOrderData(
    BuildContext context,
    WidgetRef ref,
    String orderId,
    TextEditingController customerNameController,
    TextEditingController phoneController,
    TextEditingController notesController,
    TextEditingController totalController,
    TextEditingController paidController,
    ValueNotifier<DateTime> deliveryDate,
    ValueNotifier<Set<String>> selectedGarmentIds,
    ValueNotifier<Map<String, int>> garmentQuantities,
    ValueNotifier<Map<String, String>> measurements,
    ValueNotifier<List<Attachment>> attachments,
    ValueNotifier<bool> reminderEnabled,
  ) async {
    try {
      DetailedLogger.db(
        'Loading order data for edit',
        metadata: {'orderId': orderId},
      );

      final order = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (order != null) {
        customerNameController.text = order.customerName;
        phoneController.text = order.phone;
        notesController.text = order.notes ?? '';
        totalController.text = order.total.toString();
        paidController.text = order.paid.toString();
        deliveryDate.value = order.deliveryDate;

        // Load measurements
        final orderMeasurements = ref
            .read(ordersDaoProvider)
            .decodeOrderMeasurements(order);
        measurements.value = orderMeasurements;

        // Load garments
        final orderGarments = await ref
            .read(ordersDaoProvider)
            .getGarmentsForOrder(orderId);

        final garmentIds = <String>{};
        final quantities = <String, int>{};

        for (final garment in orderGarments) {
          garmentIds.add(garment.type);
          quantities[garment.type] = garment.quantity;
        }

        selectedGarmentIds.value = garmentIds;
        garmentQuantities.value = quantities;

        // Load attachments
        final orderAttachments = await ref
            .read(ordersDaoProvider)
            .getAttachmentsForOrder(orderId);
        attachments.value = orderAttachments;

        // Load reminder settings
        reminderEnabled.value = order.reminderEnabled;

        DetailedLogger.success(
          'Order data loaded successfully',
          metadata: {
            'garmentsCount': orderGarments.length,
            'measurementsCount': orderMeasurements.length,
            'attachmentsCount': orderAttachments.length,
            'reminderEnabled': order.reminderEnabled,
          },
        );
      }
    } catch (e) {
      DetailedLogger.error('Failed to load order data', exception: e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error loading order: $e')));
    }
  }

  Future<void> _saveOrder(
    BuildContext context,
    WidgetRef ref,
    GlobalKey<FormState> formKey,
    String? orderId,
    TextEditingController customOrderNumberController,
    TextEditingController customerNameController,
    TextEditingController phoneController,
    TextEditingController notesController,
    TextEditingController totalController,
    TextEditingController paidController,
    DateTime deliveryDate,
    Set<String> selectedGarmentIds,
    Map<String, int> garmentQuantities,
    Map<String, String> measurements,
    ValueNotifier<bool> isLoading,
    String tempOrderId,
    bool reminderEnabled,
  ) async {
    if (!formKey.currentState!.validate()) {
      DetailedLogger.ui('Form validation failed');
      return;
    }

    if (selectedGarmentIds.isEmpty) {
      DetailedLogger.ui('No garments selected');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select at least one garment')),
      );
      return;
    }

    // Validate payment amounts
    final total = double.tryParse(totalController.text);
    final paid = double.tryParse(paidController.text);

    if (total == null || total <= 0) {
      DetailedLogger.ui(
        'Invalid total amount',
        metadata: {'total': totalController.text},
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid total amount')),
      );
      return;
    }

    if (paid == null || paid < 0) {
      DetailedLogger.ui(
        'Invalid advance amount',
        metadata: {'paid': paidController.text},
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid advance amount')),
      );
      return;
    }

    if (paid > total) {
      DetailedLogger.ui(
        'Advance amount exceeds total',
        metadata: {'paid': paid, 'total': total},
      );
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Advance amount cannot be greater than total amount'),
        ),
      );
      return;
    }

    isLoading.value = true;

    try {
      PerformanceLogger.startTiming('saveOrder');

      DetailedLogger.businessLogic(
        'Saving order',
        data: {
          'isUpdate': orderId != null,
          'garmentsCount': selectedGarmentIds.length,
          'measurementsCount': measurements.length,
          'total': total,
          'paid': paid,
        },
      );

      // Handle custom order number
      if (customOrderNumberController.text.trim().isNotEmpty) {
        final customNumber = int.tryParse(
          customOrderNumberController.text.trim(),
        );
        if (customNumber != null) {
          DetailedLogger.businessLogic(
            'Setting custom order number',
            data: {'customNumber': customNumber},
          );
          await ref
              .read(orderNumberingServiceProvider)
              .setCustomStartingNumber(customNumber);
        }
      }

      // Build garments from selection
      final garments = <models.Garment>[];
      for (final garmentId in selectedGarmentIds) {
        final type = GarmentType.fromString(garmentId);
        final quantity = garmentQuantities[garmentId] ?? 1;

        garments.add(
          models.Garment(
            id: 'temp_${DateTime.now().microsecondsSinceEpoch}_$garmentId',
            orderId: '',
            type: type,
            quantity: quantity,
            measurements:
                const <String, String>{}, // No garment-level measurements
            notes: null,
          ),
        );
      }

      if (orderId != null) {
        // Update existing order
        await ref
            .read(orderServiceProvider)
            .updateOrder(
              orderId: orderId,
              customerName: customerNameController.text.trim(),
              phone: phoneController.text.trim(),
              address: null,
              deliveryDate: deliveryDate,
              notes: notesController.text.trim().isEmpty
                  ? null
                  : notesController.text.trim(),
              total: total,
              paid: paid,
              garments: garments,
              measurements: measurements,
            );

        // Update reminder settings
        final updatedOrder = await ref
            .read(ordersDaoProvider)
            .getOrderById(orderId);
        if (updatedOrder != null) {
          await _updateOrderReminder(ref, updatedOrder, reminderEnabled);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order updated successfully')),
        );
      } else {
        // Create new order
        final created = await ref
            .read(orderServiceProvider)
            .createOrder(
              customerName: customerNameController.text.trim(),
              phone: phoneController.text.trim(),
              address: null,
              deliveryDate: deliveryDate,
              notes: notesController.text.trim().isEmpty
                  ? null
                  : notesController.text.trim(),
              total: total,
              paid: paid,
              garments: garments,
              measurements: measurements,
            );

        // Persist any temporary attachments captured before order creation
        try {
          final imgSvc = ref.read(imageAttachmentServiceProvider);
          await imgSvc.saveTemporaryAttachments(tempOrderId, created.id);

          DetailedLogger.success(
            'Attachments saved',
            metadata: {'orderId': created.id, 'tempOrderId': tempOrderId},
          );
        } catch (e) {
          DetailedLogger.error(
            'Failed to save temporary attachments',
            exception: e,
          );
        }

        // Set reminder settings for new order
        final createdOrder = await ref
            .read(ordersDaoProvider)
            .getOrderById(created.id);
        if (createdOrder != null) {
          await _updateOrderReminder(ref, createdOrder, reminderEnabled);
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order created successfully')),
        );
      }

      PerformanceLogger.endTiming('saveOrder');
      DetailedLogger.success('Order saved successfully');
      Navigator.of(context).pop();
    } catch (e) {
      PerformanceLogger.endTiming('saveOrder');
      DetailedLogger.error('Failed to save order', exception: e);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error saving order: $e')));
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _showDeleteDialog(
    BuildContext context,
    WidgetRef ref,
    String orderId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Order'),
        content: const Text(
          'Are you sure you want to delete this order? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await ref.read(orderServiceProvider).deleteOrder(orderId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order deleted successfully')),
        );
        Navigator.of(context).pop();
      } catch (e) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error deleting order: $e')));
      }
    }
  }

  Future<void> _updateOrderReminder(
    WidgetRef ref,
    Order order,
    bool reminderEnabled,
  ) async {
    try {
      final notificationService = ref.read(reminderNotificationServiceProvider);

      int? notificationId = order.notificationId;

      if (reminderEnabled) {
        final updatedOrder = order.copyWith(
          reminderEnabled: reminderEnabled,
          reminderDaysBeforeDelivery: TimezoneHelper.getDaysBeforeDelivery(),
          reminderTime: TimezoneHelper.getTimeString(),
        );

        notificationId = await notificationService.scheduleOrderReminder(
          models.Order(
            id: updatedOrder.id,
            orderNumber: updatedOrder.orderNumber,
            customerName: updatedOrder.customerName,
            phone: updatedOrder.phone,
            address: updatedOrder.address,
            orderReceivedAt: updatedOrder.orderReceivedAt,
            deliveryDate: updatedOrder.deliveryDate,
            status: updatedOrder.status,
            notes: updatedOrder.notes,
            measurements: updatedOrder.measurements,
            total: updatedOrder.total,
            paid: updatedOrder.paid,
            remaining: updatedOrder.remaining,
            garments: const [],
            attachments: const [],
            createdAt: updatedOrder.createdAt,
            updatedAt: updatedOrder.updatedAt,
            syncStatus: updatedOrder.syncStatus,
            remoteId: updatedOrder.remoteId,
            deleted: updatedOrder.deleted,
            reminderEnabled: reminderEnabled,
            reminderDaysBeforeDelivery: TimezoneHelper.getDaysBeforeDelivery(),
            reminderTime: TimezoneHelper.getTimeString(),
            notificationId: notificationId,
          ),
        );

        DetailedLogger.success(
          'Reminder scheduled',
          metadata: {'orderId': order.id, 'notificationId': notificationId},
        );
      } else {
        await notificationService.cancelOrderReminder(order.id, notificationId);
        notificationId = null;
        DetailedLogger.info(
          'Reminder cancelled',
          metadata: {'orderId': order.id},
        );
      }

      await ref
          .read(ordersDaoProvider)
          .updateOrder(
            OrdersCompanion(
              id: drift.Value(order.id),
              reminderEnabled: drift.Value(reminderEnabled),
              reminderDaysBeforeDelivery: drift.Value(
                TimezoneHelper.getDaysBeforeDelivery(),
              ),
              reminderTime: drift.Value(TimezoneHelper.getTimeString()),
              notificationId: drift.Value(notificationId),
              updatedAt: drift.Value(DateTime.now()),
            ),
          );
    } catch (e) {
      DetailedLogger.error(
        'Failed to update reminder',
        exception: e,
        metadata: {'orderId': order.id},
      );
    }
  }
}
