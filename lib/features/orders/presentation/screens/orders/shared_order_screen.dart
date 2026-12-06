// Shared order screen. Create, Update, and View all render from this
// one file, so the three can never drift apart. CreateOrderScreen and
// OrderDetailScreen are thin callers of this file, they hold no form of
// their own.
//
// Section 14 note: every element stays in the same order as the original
// Create Order screen. The custom order number field is kept exactly as
// it is: its removal was ordered in the original brief but is blocked
// under section 14 until the user confirms which instruction wins.
// View mode shows the same layout read-only, it removes nothing.
import 'package:drift/drift.dart' as drift;
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../../../shared/models/order.dart' as models;
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/services/core/detailed_logger.dart';
import '../../../../../shared/services/core/performance_logger.dart';
import '../../../../../shared/services/notifications/timezone_helper.dart';
// Import all the new widgets
import '../../../../../shared/constants/notes_limits.dart';
import '../../../../../shared/services/core/app_language.dart';
import '../../../../../shared/services/notifications/reminder_settings.dart';
import '../../../../../shared/widgets/delivery_date_selector.dart';
import '../../../../../shared/widgets/language_switch_button.dart';
import '../../../../../shared/widgets/image_attachment_widget.dart';
import '../../../../../shared/widgets/order_measurements_editor.dart';
import '../../../../../shared/widgets/order_reminder_widget.dart';
import '../../../data/db/app_database.dart';
import '../../widgets/custom_order_number_field.dart';
import '../../widgets/customer_info_section.dart';
import '../../widgets/garment_selection_section.dart';
import '../../widgets/order_notes_field.dart';
import '../../widgets/payment_info_section.dart';

/// The three modes of the one shared order screen.
enum OrderScreenMode { create, edit, view }

class SharedOrderScreen extends HookConsumerWidget {
  const SharedOrderScreen({super.key, this.orderId, this.mode = OrderScreenMode.create});
  final String? orderId;

  /// create for a new order, edit for an existing order, view for the
  /// same layout read-only. When orderId is set and mode is create, the
  /// screen behaves as edit, for callers that only pass an order id.
  final OrderScreenMode mode;

  bool get _isView => mode == OrderScreenMode.view;

  bool get _isEdit => mode == OrderScreenMode.edit || orderId != null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final formKey = useMemoized(GlobalKey<FormState>.new);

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
    final remainingAmount = useState<double>(0);
    final attachments = useState<List<Attachment>>([]);
    final isLoading = useState(false);
    final reminderEnabled = useState(false);
    final reminderSettings = useState(const ReminderSettings());
    final accountId = _currentAccountId();

    // Load account reminder settings, persisted per account.
    useEffect(() {
      ReminderSettingsStore.load().then((store) {
        reminderSettings.value = store.settingsFor(accountId);
      });
      return null;
    }, [accountId]);

    // Load existing order data if editing or viewing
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

    // Memoize static sections to prevent rebuilds
    final customOrderNumberSection = useMemoized(
      () => CustomOrderNumberField(
        controller: customOrderNumberController,
        focusNode: customOrderNumberFocusNode,
        onFieldSubmitted: moveToCustomerName,
      ),
      [customOrderNumberController, customOrderNumberFocusNode],
    );

    final customerInfoSection = useMemoized(
      () => CustomerInfoSection(
        nameController: customerNameController,
        phoneController: phoneController,
        nameFocusNode: customerNameFocusNode,
        phoneFocusNode: phoneFocusNode,
        onNameSubmitted: moveToPhone,
        onPhoneSubmitted: dismissKeyboardAndShowDeliveryDate,
      ),
      [customerNameController, phoneController],
    );

    final orderNotesSection = useMemoized(
      () => OrderNotesField(
        controller: notesController,
        focusNode: notesFocusNode,
      ),
      [notesController, notesFocusNode],
    );

    return Scaffold(
      appBar: AppBar(
        title: ValueListenableBuilder<AppLanguage>(
          valueListenable: LanguageService.instance.languageNotifier,
          builder: (context, language, _) => Text(
            _isView
                ? AppStrings.text('view_order', language)
                : _isEdit
                ? AppStrings.text('edit_order', language)
                : AppStrings.text('create_order', language),
          ),
        ),
        actions: [
          const LanguageSwitchButton(),
          if (orderId != null && !_isView)
            IconButton(
              icon: const Icon(Icons.delete),
              onPressed: () => _showDeleteDialog(context, ref, orderId!),
            ),
        ],
      ),
      body: DecoratedBox(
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
            padding: const EdgeInsets.all(16),
            child: IgnorePointer(
              ignoring: _isView,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                customOrderNumberSection,
                const SizedBox(height: 20),

                customerInfoSection,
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
                  settings: reminderSettings.value,
                  onSettingsChanged: (next) async {
                    reminderSettings.value = next;
                    final store = await ReminderSettingsStore.load();
                    await store.save(accountId, next);
                  },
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

                orderNotesSection,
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

                if (_isView)
                  _buildViewActions(context)
                else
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
                  reminderSettings.value,
                ),
                const SizedBox(height: 16),
              ],
              ),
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
  ) => Card(
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                    Icons.attach_file,
                    size: 28,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                const SizedBox(width: 12),
                Text(
                  'Attachments',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const Spacer(),
                if (attachments.value.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary,
                      borderRadius: BorderRadius.circular(9999),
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
            const SizedBox(height: 16),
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
                  (a) => a.syncStatus == 'uploading',
                );
                if (!hasProcessing) return const SizedBox.shrink();
                return const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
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

  /// Account id for per account settings. Falls back to 'local' when
  /// no user is signed in or Supabase is not initialised, so the screen
  /// never crashes in tests or offline.
  static String _currentAccountId() {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? 'local';
    } catch (_) {
      return 'local';
    }
  }

  /// View mode has no save action. It shows one Edit button in the same
  /// place, which opens the same screen in edit mode.
  Widget _buildViewActions(BuildContext context) => ElevatedButton.icon(
    onPressed: () {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (context) => SharedOrderScreen(
            orderId: orderId,
            mode: OrderScreenMode.edit,
          ),
        ),
      );
    },
    icon: const Icon(Icons.edit, size: 28),
    label: const Text('Edit Order'),
    style: ElevatedButton.styleFrom(
      padding: const EdgeInsets.symmetric(vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
    ),
  );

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
    ReminderSettings reminderSettings,
  ) => LayoutBuilder(
      builder: (context, constraints) {
        final narrow = constraints.maxWidth < 480;
        if (narrow) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OutlinedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 20),
                label: const Text('Cancel'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
                        reminderSettings,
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
                        size: 20,
                      ),
                label: Text(orderId != null ? 'Update Order' : 'Create Order'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
                icon: const Icon(Icons.close, size: 20),
                label: const Text('Cancel'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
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
                        reminderSettings,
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
                        size: 20,
                      ),
                label: Text(orderId != null ? 'Update Order' : 'Create Order'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );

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
            .decodeOrderMeasurements(order)
            .getData();
        measurements.value = orderMeasurements;

        // Load garments from order data
        final orderWithGarments = await ref
            .read(ordersDaoProvider)
            .getOrderByIdWithGarments(orderId);

        final garmentIds = <String>{};
        final quantities = <String, int>{};

        if (orderWithGarments != null) {
          for (final garment in orderWithGarments.garments) {
            garmentIds.add(garment.typeId);
            quantities[garment.typeId] = garment.quantity;
          }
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
            'garmentsCount': orderWithGarments?.garments.length ?? 0,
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
    ReminderSettings reminderSettings,
  ) async {
    // Notes are capped at 500 characters. The field enforces the cap,
    // this guard is the save path backstop with a visible message.
    if (notesController.text.length > NotesLimits.maxLength) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(NotesLimits.limitMessage)),
        );
      }
      return;
    }

    if (!formKey.currentState!.validate()) {
      DetailedLogger.ui('Form validation failed');
      return;
    }

    if (selectedGarmentIds.isEmpty) {
      DetailedLogger.ui('No garments selected');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please select at least one garment')),
        );
      }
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
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter a valid total amount')),
        );
      }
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

      // Build garments from selection using correct typeId structure
      final garments = <models.Garment>[];
      for (final garmentTypeId in selectedGarmentIds) {
        final quantity = garmentQuantities[garmentTypeId] ?? 1;

        garments.add(
          models.Garment(
            id: 'temp_${DateTime.now().microsecondsSinceEpoch}_$garmentTypeId',
            orderId: '', // Will be set by the service
            typeId: garmentTypeId, // Use typeId instead of type object
            quantity: quantity,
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
          await _updateOrderReminder(
            ref,
            updatedOrder,
            reminderEnabled,
            reminderSettings,
          );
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
          await _updateOrderReminder(
            ref,
            createdOrder,
            reminderEnabled,
            reminderSettings,
          );
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order created successfully')),
        );
      }

      PerformanceLogger.endTiming('saveOrder');
      DetailedLogger.success('Order saved successfully');
      if (context.mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      PerformanceLogger.endTiming('saveOrder');
      DetailedLogger.error('Failed to save order', exception: e);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error saving order: $e')));
      }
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

    if (confirmed ?? false) {
      try {
        await ref.read(orderServiceProvider).deleteOrder(orderId);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Order deleted successfully')),
        );
        Navigator.of(context).pop();
      } catch (e) {
        if (!context.mounted) return;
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
    ReminderSettings reminderSettings,
  ) async {
    try {
      final notificationService = ref.read(reminderNotificationServiceProvider);

      var notificationId = order.notificationId;

      if (reminderEnabled) {
        notificationId = await notificationService.scheduleOrderReminder(
          models.Order(
            id: order.id,
            orderNumber: order.orderNumber,
            customerName: order.customerName,
            phone: order.phone,
            address: order.address,
            orderReceivedAt: order.orderReceivedAt,
            deliveryDate: order.deliveryDate,
            status: order.status,
            notes: order.notes,
            measurements: order.measurements,
            total: order.total,
            paid: order.paid,
            remaining: order.remaining,
            createdAt: order.createdAt,
            updatedAt: order.updatedAt,
            syncStatus: order.syncStatus,
            remoteId: order.remoteId,
            deleted: order.deleted,
            reminderEnabled: reminderEnabled,
            reminderDaysBeforeDelivery: TimezoneHelper.getDaysBeforeDelivery(),
            reminderTime: TimezoneHelper.getTimeString(),
            notificationId: notificationId,
          ),
          daysBeforeDelivery: reminderSettings.daysBeforeDelivery.toList()
            ..sort(),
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
              notificationId: drift.Value(notificationId),
              updatedAt: drift.Value(DateTime.now().toUtc()),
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
