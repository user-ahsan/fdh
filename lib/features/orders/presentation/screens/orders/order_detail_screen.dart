import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:drift/drift.dart' as drift;
import '../../../../../shared/providers/providers.dart';
import '../../../data/db/app_database.dart' as app_db;
import '../../../../../shared/models/garment_type.dart';
import '../../../../../shared/models/order_detail.dart';
import 'create_order_screen.dart';
import '../../../../printing/presentation/print_preview_screen.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/core/detailed_logger.dart';
import '../../../../../shared/services/notifications/timezone_helper.dart';
import '../../../../../shared/widgets/measurement_display.dart';
import '../../../../../shared/widgets/order_reminder_widget.dart';
import '../../../../../shared/models/order.dart' as models;

class OrderDetailScreen extends HookConsumerWidget {
  final String orderId;

  const OrderDetailScreen({super.key, required this.orderId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final order = ref.watch(orderByIdProvider(orderId));
    final isLoading = useState(false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Details'),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit),
            onPressed: () => _editOrder(context),
          ),
          PopupMenuButton<String>(
            onSelected: (value) =>
                _handleMenuAction(context, ref, value, isLoading),
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'print_receipt',
                child: Row(
                  children: [
                    Icon(Icons.receipt),
                    SizedBox(width: 8),
                    Text('Print Receipt'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'print_job_sheet',
                child: Row(
                  children: [
                    Icon(Icons.assignment),
                    SizedBox(width: 8),
                    Text('Print Job Sheet'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'mark_completed',
                child: Row(
                  children: [
                    Icon(Icons.check_circle),
                    SizedBox(width: 8),
                    Text('Mark Completed'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete),
                    SizedBox(width: 8),
                    Text('Delete Order'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: order.when(
        data: (orderData) => orderData != null
            ? _buildOrderDetails(context, ref, orderData, isLoading)
            : const Center(child: Text('Order not found')),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, stack) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.error, size: 64, color: Colors.red),
              const SizedBox(height: 16),
              Text('Error loading order: $error'),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () => ref.refresh(orderByIdProvider(orderId)),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOrderDetails(
    BuildContext context,
    WidgetRef ref,
    app_db.Order order,
    ValueNotifier<bool> isLoading,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Order Header
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        order.orderNumber,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      _buildStatusChip(order.status),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Created: ${_formatDateTime(order.createdAt)}',
                    style: const TextStyle(color: Colors.grey),
                  ),
                  if (order.updatedAt != order.createdAt)
                    Text(
                      'Updated: ${_formatDateTime(order.updatedAt)}',
                      style: const TextStyle(color: Colors.grey),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Customer Information
          _buildSectionCard('Customer Information', [
            _buildInfoRow('Name', order.customerName),
            _buildInfoRow('Phone', order.phone),
            // Address removed as requested
          ]),
          const SizedBox(height: 16),

          // Delivery Information
          _buildSectionCard('Delivery Information', [
            _buildInfoRow('Delivery Date', _formatDate(order.deliveryDate)),
            _buildInfoRow(
              'Order Received',
              _formatDateTime(order.orderReceivedAt),
            ),
          ]),
          const SizedBox(height: 16),

          // Reminder
          _buildReminderSection(ref, order),
          const SizedBox(height: 16),

          // Garments
          _buildGarmentsSection(ref, order),
          const SizedBox(height: 16),

          // Measurements
          _buildMeasurementsSection(ref, order),
          const SizedBox(height: 16),

          // Notes
          if (order.notes != null)
            _buildSectionCard('Notes', [_buildInfoRow('', order.notes!)]),
          const SizedBox(height: 16),

          // Attachments
          _buildAttachmentsSection(ref, order),
          const SizedBox(height: 16),

          // Sync Status
          _buildSyncStatusCard(order),
          const SizedBox(height: 16),

          // Action Buttons
          if (isLoading.value)
            const Center(child: CircularProgressIndicator())
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _printReceipt(context, ref, order),
                    icon: const Icon(Icons.receipt),
                    label: const Text('Print Receipt'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _printJobSheet(context, ref, order),
                    icon: const Icon(Icons.assignment),
                    label: const Text('Print Job Sheet'),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildAttachmentsSection(WidgetRef ref, app_db.Order order) {
    final reloadKey = GlobalKey();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Attachments',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Colors.blue,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Load',
                  icon: const Icon(Icons.refresh),
                  onPressed: () async {
                    await ref
                        .read(imageAttachmentServiceProvider)
                        .refreshAttachmentsForOrder(order.id);
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            StatefulBuilder(
              builder: (context, setStateSB) {
                return FutureBuilder<List<app_db.Attachment>>(
                  key: reloadKey,
                  future: ref
                      .read(ordersDaoProvider)
                      .getAttachmentsForOrder(order.id),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const CircularProgressIndicator();
                    }
                    if (snapshot.hasError) {
                      return Text(
                        'Error loading attachments: ${snapshot.error}',
                      );
                    }
                    final attachments =
                        snapshot.data ?? const <app_db.Attachment>[];
                    if (attachments.isEmpty) {
                      return const Text('No attachments');
                    }

                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemCount: attachments.length,
                      itemBuilder: (context, index) {
                        final att = attachments[index];
                        return _AttachmentTile(attachment: att);
                      },
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    Color color;
    switch (status.toLowerCase()) {
      case 'active':
        color = Colors.blue;
        break;
      case 'completed':
        color = Colors.green;
        break;
      case 'cancelled':
        color = Colors.red;
        break;
      default:
        color = Colors.grey;
    }

    return Chip(
      label: Text(
        status.toUpperCase(),
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
      backgroundColor: color,
    );
  }

  Widget _buildSectionCard(String title, List<Widget> children) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label.isNotEmpty) ...[
            SizedBox(
              width: 100,
              child: Text(
                '$label:',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _buildGarmentsSection(WidgetRef ref, app_db.Order order) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Garments',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: Colors.blue,
              ),
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<app_db.Garment>>(
              future: ref.read(ordersDaoProvider).getGarmentsForOrder(order.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const CircularProgressIndicator();
                }

                if (snapshot.hasError) {
                  return Text('Error loading garments: ${snapshot.error}');
                }

                final garments = snapshot.data ?? [];
                if (garments.isEmpty) {
                  return const Text('No garments found');
                }

                return Column(
                  children: garments
                      .map((garment) => _buildGarmentCard(garment))
                      .toList(),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGarmentCard(app_db.Garment garment) {
    final type = GarmentType.fromString(garment.type);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  type.displayName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Qty: ${garment.quantity}',
                  style: const TextStyle(fontSize: 14, color: Colors.grey),
                ),
              ],
            ),
            if (garment.notes != null) ...[
              const SizedBox(height: 4),
              Text(garment.notes!, style: const TextStyle(fontSize: 14)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMeasurementsSection(WidgetRef ref, app_db.Order order) {
    DetailedLogger.ui(
      'Building measurements section',
      metadata: {'orderId': order.id},
    );

    final measurements = ref
        .read(ordersDaoProvider)
        .decodeOrderMeasurements(order);

    DetailedLogger.businessLogic(
      'Order measurements loaded',
      data: {
        'orderId': order.id,
        'measurementsCount': measurements.length,
        'fields': measurements.keys.toList(),
      },
    );

    if (measurements.isEmpty) {
      return const SizedBox.shrink();
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: MeasurementDisplay(measurements: measurements),
      ),
    );
  }

  Widget _buildSyncStatusCard(app_db.Order order) {
    Color statusColor;
    String statusText;

    switch (order.syncStatus) {
      case 'synced':
        statusColor = Colors.green;
        statusText = 'Synced';
        break;
      case 'syncing':
        statusColor = Colors.orange;
        statusText = 'Syncing...';
        break;
      case 'failed':
        statusColor = Colors.red;
        statusText = 'Sync Failed';
        break;
      default:
        statusColor = Colors.grey;
        statusText = 'Pending Sync';
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.sync, color: statusColor),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sync Status: $statusText',
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (order.remoteId != null)
                    Text(
                      'ID: ${order.remoteId}',
                      style: const TextStyle(fontSize: 12, color: Colors.grey),
                      overflow: TextOverflow.ellipsis,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatDate(DateTime date) => SettingsService.formatDate(date);
  String _formatDateTime(DateTime dateTime) =>
      SettingsService.formatDateTime(dateTime);

  void _editOrder(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => CreateOrderScreen(orderId: orderId),
      ),
    );
  }

  Future<void> _handleMenuAction(
    BuildContext context,
    WidgetRef ref,
    String action,
    ValueNotifier<bool> isLoading,
  ) async {
    switch (action) {
      case 'print_receipt':
        await _printReceipt(context, ref, null);
        break;
      case 'print_job_sheet':
        await _printJobSheet(context, ref, null);
        break;
      case 'mark_completed':
        await _markCompleted(context, ref, isLoading);
        break;
      case 'delete':
        await _deleteOrder(context, ref);
        break;
    }
  }

  Future<void> _printReceipt(
    BuildContext context,
    WidgetRef ref,
    app_db.Order? order,
  ) async {
    app_db.Order? orderToUse = order;
    if (orderToUse == null) {
      final orderData = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (orderData == null) return;
      orderToUse = orderData;
    }

    _showPrintOptions(context, ref, orderToUse.id, 'customer_receipt');
  }

  Future<void> _printJobSheet(
    BuildContext context,
    WidgetRef ref,
    app_db.Order? order,
  ) async {
    app_db.Order? orderToUse = order;
    if (orderToUse == null) {
      final orderData = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (orderData == null) return;
      orderToUse = orderData;
    }

    _showPrintOptions(context, ref, orderToUse.id, 'tailor_sheet');
  }

  Future<void> _markCompleted(
    BuildContext context,
    WidgetRef ref,
    ValueNotifier<bool> isLoading,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Mark Order Completed'),
        content: const Text(
          'Are you sure you want to mark this order as completed?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Mark Completed'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      isLoading.value = true;
      try {
        await ref.read(orderServiceProvider).markOrderCompleted(orderId);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Order marked as completed')),
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error marking order as completed: $e')),
          );
        }
      } finally {
        isLoading.value = false;
      }
    }
  }

  Future<void> _deleteOrder(BuildContext context, WidgetRef ref) async {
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
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Order deleted successfully')),
          );
          Navigator.of(context).pop();
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error deleting order: $e')));
        }
      }
    }
  }

  void _showPrintOptions(
    BuildContext context,
    WidgetRef ref,
    String orderId,
    String printType,
  ) async {
    try {
      // Get order data
      final orderData = await ref.read(ordersDaoProvider).getOrderById(orderId);
      if (orderData == null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Order not found')));
        return;
      }

      // Get garments for the order
      final garments = await ref
          .read(ordersDaoProvider)
          .getGarmentsForOrder(orderId);

      // Build garment details directly (composite removed)
      final List<GarmentDetail> garmentDetails = garments
          .map((g) => GarmentDetail.fromDatabaseGarment(g))
          .toList();

      // Create OrderDetail with Business Info from Settings
      final orderDetail = OrderDetail.fromDatabaseOrder(
        orderData,
        garments: garmentDetails,
        shopName: SettingsService.businessName,
        shopAddress: SettingsService.businessAddress.isNotEmpty
            ? SettingsService.businessAddress
            : null,
        shopPhone: SettingsService.businessPhone.isNotEmpty
            ? SettingsService.businessPhone
            : null,
      );

      // Navigate to print preview
      if (context.mounted) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) =>
                PrintPreviewScreen(order: orderDetail, printType: printType),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error opening print preview: $e')),
        );
      }
    }
  }

  Widget _buildReminderSection(WidgetRef ref, app_db.Order order) {
    return OrderReminderWidget(
      reminderEnabled: order.reminderEnabled,
      onReminderEnabledChanged: (enabled) {
        _updateOrderReminder(ref, order, enabled);
      },
    );
  }

  Future<void> _updateOrderReminder(
    WidgetRef ref,
    app_db.Order order,
    bool reminderEnabled,
  ) async {
    try {
      final notificationService = ref.read(reminderNotificationServiceProvider);

      int? notificationId = order.notificationId;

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
            garments: const [],
            attachments: const [],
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
            app_db.OrdersCompanion(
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

      ref.invalidate(orderByIdProvider(order.id));
    } catch (e) {
      DetailedLogger.error(
        'Failed to update reminder',
        exception: e,
        metadata: {'orderId': order.id},
      );
    }
  }
}

class _AttachmentTile extends HookConsumerWidget {
  final app_db.Attachment attachment;
  const _AttachmentTile({required this.attachment});

  // Small overlay widget reused above
  Widget _AttachmentMetaBar({required app_db.Attachment attachment}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      color: Colors.black54,
      child: Text(
        _formatSize(attachment.fileSize),
        style: const TextStyle(color: Colors.white, fontSize: 10),
        textAlign: TextAlign.center,
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageService = ref.read(imageAttachmentServiceProvider);
    return GestureDetector(
      onTap: () async {
        // Try to open full-size image in a dialog
        final file = await imageService.getAttachmentFile(attachment);
        if (context.mounted) {
          showDialog(
            context: context,
            builder: (context) => Dialog(
              insetPadding: const EdgeInsets.all(16),
              child: file != null
                  ? InteractiveViewer(
                      child: Image.file(file, fit: BoxFit.contain),
                    )
                  : const Padding(
                      padding: EdgeInsets.all(24.0),
                      child: Text('Unable to open attachment'),
                    ),
            ),
          );
        }
      },
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: FutureBuilder<File?>(
            future: imageService.getAttachmentThumbnail(attachment),
            builder: (context, snapshot) {
              // Immediate local-path fast path
              if (attachment.thumbnailPath != null &&
                  attachment.thumbnailPath!.isNotEmpty) {
                final f = File(attachment.thumbnailPath!);
                if (f.existsSync()) {
                  return Stack(
                    children: [
                      Positioned.fill(child: Image.file(f, fit: BoxFit.cover)),
                      Positioned(
                        left: 4,
                        bottom: 4,
                        right: 4,
                        child: _AttachmentMetaBar(attachment: attachment),
                      ),
                    ],
                  );
                }
              }
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(
                  child: CircularProgressIndicator(strokeWidth: 2),
                );
              }
              final file = snapshot.data;
              if (file != null) {
                return Stack(
                  children: [
                    Positioned.fill(child: Image.file(file, fit: BoxFit.cover)),
                    Positioned(
                      left: 4,
                      bottom: 4,
                      right: 4,
                      child: _AttachmentMetaBar(attachment: attachment),
                    ),
                  ],
                );
              }
              // Fallback to network image if local file/thumbnail not available
              final networkUrl =
                  attachment.thumbnailRemoteUrl ?? attachment.remoteUrl;
              if (networkUrl != null && networkUrl.isNotEmpty) {
                return Stack(
                  children: [
                    Positioned.fill(
                      child: Image.network(networkUrl, fit: BoxFit.cover),
                    ),
                    Positioned(
                      left: 4,
                      bottom: 4,
                      right: 4,
                      child: _AttachmentMetaBar(attachment: attachment),
                    ),
                  ],
                );
              }
              return Container(
                color: Colors.grey.shade200,
                child: const Icon(Icons.image, color: Colors.grey),
              );
            },
          ),
        ),
      ),
    );
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '${bytes}B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)}KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB';
  }
}
