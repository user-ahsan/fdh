import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/models/garment_type.dart';
import '../../../../../shared/services/validation/validation_service.dart';
import '../../../data/db/app_database.dart';
import '../garments/garment_form_widget.dart';
import '../../../../../shared/widgets/image_attachment_widget.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/core/error_handling_service.dart';

class CreateOrderScreen extends HookConsumerWidget {
  final String? orderId; // If provided, this is an edit operation

  const CreateOrderScreen({Key? key, this.orderId}) : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final customerNameController = useTextEditingController();
    final phoneController = useTextEditingController();
    final notesController = useTextEditingController();
    final totalController = useTextEditingController();
    final paidController = useTextEditingController();
    final remainingAmount = useState<double>(0.0);
    final deliveryDate = useState<DateTime>(
      DateTime.now().add(const Duration(days: 7)),
    );
    final garments = useState<List<models.Garment>>([]);
    // For create flow: keep built garments without triggering rebuilds
    final builtGarmentsRef = useRef<List<models.Garment>>(<models.Garment>[]);
    final attachments = useState<List<Attachment>>([]);
    final isLoading = useState(false);

    // Load existing order data if editing
    useEffect(() {
      if (orderId != null) {
        _loadOrderData(
          context,
          ref,
          orderId!,
          customerNameController,
          phoneController,
          // address removed,
          notesController,
          totalController,
          paidController,
          deliveryDate,
          garments,
          attachments,
        );
      }
      return null;
    }, [orderId]);

    // Stable temporary order id for the lifetime of this screen
    final tempOrderId = useMemoized(
      () => orderId ?? 'temp_${DateTime.now().millisecondsSinceEpoch}',
      [orderId],
    );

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
      body: Form(
        key: formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Customer Information Section
              _buildSectionHeader('Customer Information'),
              const SizedBox(height: 16),

              ValidatedTextFormField(
                fieldType: FieldType.customerName,
                controller: customerNameController,
              ),
              const SizedBox(height: 16),

              ValidatedTextFormField(
                fieldType: FieldType.phoneNumber,
                controller: phoneController,
                // No country-specific auto-format or truncation; keep required via validation
              ),
              const SizedBox(height: 16),

              // Address removed as requested
              const SizedBox(height: 24),

              // Delivery Date Section
              _buildSectionHeader('Delivery Date'),
              const SizedBox(height: 16),

              InkWell(
                onTap: () => _selectDeliveryDate(context, deliveryDate),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.calendar_today),
                      const SizedBox(width: 12),
                      Text(
                        'Delivery Date: ${_formatDate(deliveryDate.value)}',
                        style: const TextStyle(fontSize: 16),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Garments Section
              _buildSectionHeader('Garments'),
              const SizedBox(height: 16),

              // New garment selection flow for create only; keep existing UI for edit
              if (orderId == null) ...[
                // Active garment types and selection state
                _CreateGarmentsSection(
                  key: const ValueKey('create-garments-section'),
                  onBuildGarments: (built) {
                    // Store without scheduling rebuilds; used at save time
                    builtGarmentsRef.value = built;
                  },
                ),
              ] else ...[
                if (garments.value.isEmpty)
                  const Text(
                    'No garments added yet. Tap the + button to add garments.',
                  )
                else
                  ..._buildGarmentOrGroupCards(context, garments),

                const SizedBox(height: 16),

                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () => _addGarment(context, garments),
                        icon: const Icon(Icons.add),
                        label: const Text('Add Garment'),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 24),

              // Notes Section
              _buildSectionHeader('Additional Notes'),
              const SizedBox(height: 16),

              ValidatedTextFormField(
                fieldType: FieldType.notes,
                controller: notesController,
                isRequired: false,
                maxLines: 3,
              ),
              const SizedBox(height: 32),

              // Attachments Section
              _buildSectionHeader('Attachments'),
              const SizedBox(height: 16),
              ImageAttachmentWidget(
                orderId: tempOrderId,
                attachments: attachments.value,
                isTemporary: orderId == null,
                onAttachmentsChanged: () async {
                  ErrorHandlingService.logUserAction(
                    'AttachmentsChanged',
                    context: 'CreateOrder',
                    metadata: {'orderId': orderId ?? tempOrderId},
                  );
                  if (orderId != null) {
                    final orderAttachments = await ref
                        .read(ordersDaoProvider)
                        .getAttachmentsForOrder(orderId!);
                    attachments.value = orderAttachments;
                  } else {
                    // For new orders, refresh from the service
                    final tempAttachments = await ref
                        .read(imageAttachmentServiceProvider)
                        .getTemporaryAttachments(tempOrderId);
                    attachments.value = tempAttachments;
                  }
                },
              ),
              const SizedBox(height: 8),
              // Show subtle loader text while attachments are processing/uploading
              Builder(
                builder: (context) {
                  final hasProcessing = attachments.value.any(
                    (a) => a.syncStatus != 'synced' && a.syncStatus != 'local',
                  );
                  if (!hasProcessing) return const SizedBox.shrink();
                  return Row(
                    children: const [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Processing attachments...'),
                    ],
                  );
                },
              ),
              const SizedBox(height: 32),

              // Payment Information Section
              _buildSectionHeader('Payment Information'),
              const SizedBox(height: 16),

              LayoutBuilder(
                builder: (context, constraints) {
                  final bool narrow = constraints.maxWidth < 480;
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        TextFormField(
                          controller: totalController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Total Amount',
                            prefixText: '${SettingsService.currency} ',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Total amount is required';
                            }
                            final amount = double.tryParse(value);
                            if (amount == null || amount < 0) {
                              return 'Please enter a valid amount';
                            }
                            return null;
                          },
                          onChanged: (value) {
                            _updateRemainingAmount(
                              totalController.text,
                              paidController.text,
                              remainingAmount,
                            );
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: paidController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Paid Amount',
                            prefixText: '${SettingsService.currency} ',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Paid amount is required';
                            }
                            final amount = double.tryParse(value);
                            if (amount == null || amount < 0) {
                              return 'Please enter a valid amount';
                            }
                            return null;
                          },
                          onChanged: (value) {
                            _updateRemainingAmount(
                              totalController.text,
                              paidController.text,
                              remainingAmount,
                            );
                          },
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: totalController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Total Amount',
                            prefixText: '${SettingsService.currency} ',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Total amount is required';
                            }
                            final amount = double.tryParse(value);
                            if (amount == null || amount < 0) {
                              return 'Please enter a valid amount';
                            }
                            return null;
                          },
                          onChanged: (value) {
                            _updateRemainingAmount(
                              totalController.text,
                              paidController.text,
                              remainingAmount,
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          controller: paidController,
                          keyboardType: TextInputType.number,
                          decoration: InputDecoration(
                            labelText: 'Paid Amount',
                            prefixText: '${SettingsService.currency} ',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return 'Paid amount is required';
                            }
                            final amount = double.tryParse(value);
                            if (amount == null || amount < 0) {
                              return 'Please enter a valid amount';
                            }
                            return null;
                          },
                          onChanged: (value) {
                            _updateRemainingAmount(
                              totalController.text,
                              paidController.text,
                              remainingAmount,
                            );
                          },
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),

              // Remaining amount display
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceVariant,
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outline,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Remaining Amount:',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Builder(
                      builder: (context) {
                        final isPositive = remainingAmount.value > 0;
                        final color = isPositive
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurface;
                        return Text(
                          '${SettingsService.currency} ${remainingAmount.value.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: color,
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // Action Buttons
              LayoutBuilder(
                builder: (context, constraints) {
                  final bool narrow = constraints.maxWidth < 480;
                  if (narrow) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: isLoading.value
                              ? null
                              : () => _saveOrder(
                                    context,
                                    ref,
                                    formKey,
                                    orderId,
                                    customerNameController,
                                    phoneController,
                                    // address removed
                                    notesController,
                                    totalController,
                                    paidController,
                                    deliveryDate.value,
                                    orderId == null
                                        ? builtGarmentsRef.value
                                        : garments.value,
                                    isLoading,
                                    tempOrderId,
                                  ),
                          child: isLoading.value
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  orderId != null
                                      ? 'Update Order'
                                      : 'Create Order',
                                ),
                        ),
                      ],
                    );
                  }

                  return Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: isLoading.value
                              ? null
                              : () => _saveOrder(
                                    context,
                                    ref,
                                    formKey,
                                    orderId,
                                    customerNameController,
                                    phoneController,
                                    // address removed
                                    notesController,
                                    totalController,
                                    paidController,
                                    deliveryDate.value,
                                    orderId == null
                                        ? builtGarmentsRef.value
                                        : garments.value,
                                    isLoading,
                                    tempOrderId,
                                  ),
                          child: isLoading.value
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : Text(
                                  orderId != null
                                      ? 'Update Order'
                                      : 'Create Order',
                                ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 18,
        fontWeight: FontWeight.bold,
        color: Colors.blue,
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.day}/${date.month}/${date.year}';
  }

  void _updateRemainingAmount(
    String totalText,
    String paidText,
    ValueNotifier<double> remainingAmount,
  ) {
    final total = double.tryParse(totalText) ?? 0.0;
    final paid = double.tryParse(paidText) ?? 0.0;
    final remaining = total - paid;
    remainingAmount.value = remaining;
  }

  Future<void> _selectDeliveryDate(
    BuildContext context,
    ValueNotifier<DateTime> deliveryDate,
  ) async {
    final selectedDate = await showDatePicker(
      context: context,
      initialEntryMode: DatePickerEntryMode.input,
      initialDate: deliveryDate.value,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );

    if (selectedDate != null) {
      deliveryDate.value = selectedDate;
    }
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
    ValueNotifier<List<models.Garment>> garments,
    ValueNotifier<List<Attachment>> attachments,
  ) async {
    try {
      final order = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (order != null) {
        customerNameController.text = order.customerName;
        phoneController.text = order.phone;
        // address removed
        notesController.text = order.notes ?? '';
        totalController.text = order.total.toString();
        paidController.text = order.paid.toString();
        deliveryDate.value = order.deliveryDate;

        // Load garments
        final orderGarments = await ref
            .read(ordersDaoProvider)
            .getGarmentsForOrder(orderId);
        garments.value = orderGarments
            .map(
              (g) => models.Garment(
                id: g.id,
                orderId: g.orderId,
                type: GarmentType.fromString(g.type),
                quantity: g.quantity,
                measurements: g.measurements != null
                    ? Map<String, String>.from(jsonDecode(g.measurements!))
                    : <String, String>{},
                notes: g.notes,
              ),
            )
            .toList();

        // Load attachments
        final orderAttachments = await ref
            .read(ordersDaoProvider)
            .getAttachmentsForOrder(orderId);
        attachments.value = orderAttachments;
      }
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error loading order: $e')));
    }
  }

  Future<void> _addGarment(
    BuildContext context,
    ValueNotifier<List<models.Garment>> garments,
  ) async {
    final result = await Navigator.of(context).push<models.Garment>(
      MaterialPageRoute(builder: (context) => GarmentFormWidget()),
    );

    if (result != null) {
      garments.value = [...garments.value, result];
    }
  }

  // Composite add flow removed

  Future<void> _editGarment(
    BuildContext context,
    models.Garment garment,
    int index,
    ValueNotifier<List<models.Garment>> garments,
  ) async {
    final result = await Navigator.of(context).push<models.Garment>(
      MaterialPageRoute(
        builder: (context) => GarmentFormWidget(garment: garment),
      ),
    );

    if (result != null) {
      final updatedGarments = List<models.Garment>.from(garments.value);
      updatedGarments[index] = result;
      garments.value = updatedGarments;
    }
  }

  void _removeGarment(ValueNotifier<List<models.Garment>> garments, int index) {
    final updatedGarments = List<models.Garment>.from(garments.value);
    updatedGarments.removeAt(index);
    garments.value = updatedGarments;
  }

  List<Widget> _buildGarmentOrGroupCards(
    BuildContext context,
    ValueNotifier<List<models.Garment>> garments,
  ) {
    final items = garments.value;
    final List<Widget> widgets = [];

    for (int index = 0; index < items.length; index++) {
      final garment = items[index];
      widgets.add(
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            title: Text(
              '${garment.type.displayName} (Qty: ${garment.quantity})',
            ),
            subtitle: Text(garment.notes ?? 'No notes'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.edit),
                  onPressed: () =>
                      _editGarment(context, garment, index, garments),
                ),
                IconButton(
                  icon: const Icon(Icons.delete),
                  onPressed: () => _removeGarment(garments, index),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return widgets;
  }

  // Composite measurements preview removed

  // Composite edit/remove removed

  Future<void> _saveOrder(
    BuildContext context,
    WidgetRef ref,
    GlobalKey<FormState> formKey,
    String? orderId,
    TextEditingController customerNameController,
    TextEditingController phoneController,
    TextEditingController notesController,
    TextEditingController totalController,
    TextEditingController paidController,
    DateTime deliveryDate,
    List<models.Garment> garments,
    ValueNotifier<bool> isLoading,
    String tempOrderId,
  ) async {
    if (!formKey.currentState!.validate()) {
      return;
    }

    if (garments.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add at least one garment')),
      );
      return;
    }

    // Validate payment amounts
    final total = double.tryParse(totalController.text);
    final paid = double.tryParse(paidController.text);

    if (total == null || total <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid total amount')),
      );
      return;
    }

    if (paid == null || paid < 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid paid amount')),
      );
      return;
    }

    if (paid > total) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paid amount cannot be greater than total amount'),
        ),
      );
      return;
    }

    isLoading.value = true;

    try {
      ErrorHandlingService.logUserAction(
        'CreateOrUpdateOrder_Start',
        context: 'CreateOrder',
        metadata: {
          'isUpdate': (orderId != null).toString(),
          'garments': garments.length.toString(),
        },
      );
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
            );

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
            );

        // Persist any temporary attachments captured before order creation
        try {
          final imgSvc = ref.read(imageAttachmentServiceProvider);
          await imgSvc.saveTemporaryAttachments(tempOrderId, created.id);

          // Log successful attachment save
          ErrorHandlingService.logUserAction(
            'AttachmentsSaved',
            context: 'CreateOrder',
            metadata: {'orderId': created.id, 'tempOrderId': tempOrderId},
          );
        } catch (e) {
          // Log attachment save error but don't fail the order creation
          ErrorHandlingService.handleError(
            'Failed to save temporary attachments',
            exception: e,
            type: ErrorType.application,
            context: 'CreateOrder.saveTemporaryAttachments',
            metadata: {'orderId': created.id, 'tempOrderId': tempOrderId},
          );
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order created successfully')),
        );
      }

      ErrorHandlingService.logUserAction(
        'CreateOrUpdateOrder_Success',
        context: 'CreateOrder',
        metadata: {'orderId': orderId ?? 'new'},
      );
      Navigator.of(context).pop();
    } catch (e) {
      ErrorHandlingService.handleError(
        'CreateOrUpdateOrder_Failed',
        exception: e,
        context: 'CreateOrder',
      );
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
}

class _CreateGarmentsSection extends HookConsumerWidget {
  final ValueChanged<List<models.Garment>> onBuildGarments;

  const _CreateGarmentsSection({Key? key, required this.onBuildGarments})
    : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allTypes = useMemoized(
      () => SettingsService.getActiveGarmentTypes(),
      const [],
    );

    // Selection state
    final selectedTypeIds = useState<Set<String>>({});
    final quantitiesByTypeId = useState<Map<String, int>>({});
    // Measurements removed
    final compositeEnabled = useState<bool>(false);
    final sherwaniAccessories = useState<Set<String>>(<String>{});
    final compositeGarments = useState<List<models.Garment>>(
      <models.Garment>[],
    );

    // Controllers per type for quantity
    final quantityControllers = useMemoized(
      () => <String, TextEditingController>{},
      const [],
    );
    // Controllers per type per measurement field
    // Measurement controllers removed

    // Fixed measurements (decoupled from garment types)
    final fixedMeasurements = useState<Map<String, String>>({});
    final fixedControllers = useMemoized(
      () => <String, TextEditingController>{},
      const [],
    );

    // (removed merged union logic)

    void _reconcileMeasurementControllersForSelection() {}

    // Keep controllers in sync with current selection
    useEffect(() {
      _reconcileMeasurementControllersForSelection();
      return null;
    }, [selectedTypeIds.value]);

    // Initialize fixed measurement controllers (always-visible measurement grid)
    useEffect(() {
      const shirtFields = [
        'Shirwani Length',
        'Coat Length',
        'Waiscoat Length',
        'Kurta Length',
        'Shoulder',
        'Arm',
        'Chest',
        'UnderChest',
        'Belly',
        'Hip',
        'Crossback',
        'Neck',
      ];
      const pantFields = [
        'Length',
        'Waist',
        'Thigh',
        'Knee',
        'Lower leg',
        'Bottom',
        'Turbin',
        'Shoe',
      ];

      final all = <String>[...shirtFields, ...pantFields];
      for (final field in all) {
        if (!fixedControllers.containsKey(field)) {
          final controller = TextEditingController(
            text: fixedMeasurements.value[field] ?? '',
          );
          controller.addListener(() {
            final next = Map<String, String>.from(fixedMeasurements.value);
            final v = controller.text.trim();
            if (v.isEmpty) {
              next.remove(field);
            } else {
              next[field] = v;
            }
            fixedMeasurements.value = next;
          });
          fixedControllers[field] = controller;
        }
      }
      return () {
        for (final c in fixedControllers.values) {
          c.dispose();
        }
        fixedControllers.clear();
      };
    }, const []);

    // Build garments based on current selection/state
    List<models.Garment> _buildGarments() {
      final List<models.Garment> results = [];
      for (final type in allTypes) {
        if (!selectedTypeIds.value.contains(type.id)) continue;
        final qty = quantitiesByTypeId.value[type.id] ?? 1;
        results.add(
          models.Garment(
            id: 'temp_${DateTime.now().microsecondsSinceEpoch}_${type.id}',
            orderId: '',
            type: type,
            quantity: qty,
            measurements: const <String, String>{},
            notes: null,
          ),
        );
      }
      if (compositeEnabled.value && compositeGarments.value.isNotEmpty) {
        results.addAll(compositeGarments.value);
      }
      return results;
    }

    // Call parent with built garments whenever state changes
    useEffect(
      () {
        onBuildGarments(_buildGarments());
        return null;
      },
      [
        selectedTypeIds.value,
        quantitiesByTypeId.value,
        // measurements removed
        compositeEnabled.value,
        compositeGarments.value,
      ],
    );

    // Dispose controllers on unmount
    useEffect(() {
      return () {
        for (final c in quantityControllers.values) {
          c.dispose();
        }
        quantityControllers.clear();
      };
    }, const []);

    Widget _chips() {
      final List<Widget> chips = [];
      for (final type in allTypes) {
        final selected = selectedTypeIds.value.contains(type.id);
        chips.add(
          FilterChip(
            selected: selected,
            label: Text(type.displayName),
            onSelected: (value) {
              final next = Set<String>.from(selectedTypeIds.value);
              if (value) {
                next.add(type.id);
                if (!quantitiesByTypeId.value.containsKey(type.id)) {
                  final nextQty = Map<String, int>.from(
                    quantitiesByTypeId.value,
                  );
                  nextQty[type.id] = 1;
                  quantitiesByTypeId.value = nextQty;
                }
              } else {
                next.remove(type.id);
                final nextQty = Map<String, int>.from(quantitiesByTypeId.value);
                nextQty.remove(type.id);
                quantitiesByTypeId.value = nextQty;
                if (type.name == 'sherwani') {
                  sherwaniAccessories.value = <String>{};
                }
              }
              selectedTypeIds.value = next;
            },
            shape: StadiumBorder(
              side: BorderSide(color: Theme.of(context).colorScheme.outline),
            ),
          ),
        );

        if (type.name == 'sherwani' && selected) {
          final acc = ['Turban', 'Inner Suit', 'Shawl', 'Shoes', 'Khussa'];
          chips.add(
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: acc.map((label) {
                final picked = sherwaniAccessories.value.contains(label);
                return FilterChip(
                  label: Text(label),
                  selected: picked,
                  onSelected: (v) {
                    final next = Set<String>.from(sherwaniAccessories.value);
                    if (v) {
                      next.add(label);
                    } else {
                      next.remove(label);
                    }
                    sherwaniAccessories.value = next;
                  },
                );
              }).toList(),
            ),
          );
        }
      }
      return Wrap(spacing: 8, runSpacing: 8, children: chips);
    }

    // Quantities removed for now per request

    Widget _fixedMeasurementsPicture() {
      const shirtFields = [
        'Shiarwani Length',
        'Coat Length',
        'Waiscoat Length',
        'kurta Length',
        'Shoulder',
        'Arm',
        'Chest',
        'UnderChest',
        'Belly',
        'Hip',
        'Crossback',
        'Neck',
      ];
      const pantFields = [
        'Length',
        'Waist',
        'Thigh',
        'Knee',
        'Lower leg',
        'bottom',
        'Turbin',
        'Shoe',
      ];

      Widget buildColumn(
        List<String> fields, {
        required bool rightSide,
        required double labelWidth,
        required double inputWidthFactor,
      }) {
        return Column(
          crossAxisAlignment: rightSide
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.start,
          children: fields.map((label) {
            final controller =
                fixedControllers[label] ??
                TextEditingController(
                  text: fixedMeasurements.value[label] ?? '',
                );
            fixedControllers[label] = controller;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8.0),
              child: Row(
                children: [
                  SizedBox(
                    width: labelWidth,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2.0),
                  Expanded(
                    flex: 1,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: inputWidthFactor,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minWidth: 80),
                          child: TextFormField(
                            controller: controller,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                              signed: false,
                            ),
                            decoration: const InputDecoration(
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              final next = Map<String, String>.from(
                                fixedMeasurements.value,
                              );
                              final v = value.trim();
                              if (v.isEmpty) {
                                next.remove(label);
                              } else {
                                next[label] = v;
                              }
                              fixedMeasurements.value = next;
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        );
      }

      return LayoutBuilder(
        builder: (context, constraints) {
          final bool narrow = constraints.maxWidth < 700;
          final double labelWidth = narrow ? 120 : 140;
          final double inputWidthFactor = narrow ? 0.2 : 0.3;

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 12),
                const Text(
                  'Shirt',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                buildColumn(
                  shirtFields,
                  rightSide: false,
                  labelWidth: labelWidth,
                  inputWidthFactor: inputWidthFactor,
                ),
                const SizedBox(height: 16),
                Divider(
                  color: Theme.of(context).dividerColor,
                  thickness: 1,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Pant/Trouser',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                buildColumn(
                  pantFields,
                  rightSide: true,
                  labelWidth: labelWidth,
                  inputWidthFactor: inputWidthFactor,
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Shirt',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: buildColumn(
                              shirtFields,
                              rightSide: false,
                              labelWidth: labelWidth,
                              inputWidthFactor: inputWidthFactor,
                            ),
                          ),
                        ],
                      ),
                    ),
                    VerticalDivider(
                      color: Theme.of(context).dividerColor,
                      thickness: 1,
                      width: 24,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const Text(
                            'Pant/Trouser',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: buildColumn(
                              pantFields,
                              rightSide: true,
                              labelWidth: labelWidth,
                              inputWidthFactor: inputWidthFactor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    }

    // Composite controls removed

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Select Garments',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        _chips(),
        _fixedMeasurementsPicture(),
      ],
    );
  }
}
