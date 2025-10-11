import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/order.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/orders/order_service.dart';
import '../../../../shared/providers/providers.dart';
import '../domain/printers/pdf_printer.dart';
import '../domain/print_data_provider.dart';
import '../domain/printers/job_sheet_printer.dart';

class EditablePrintPreviewScreen extends HookConsumerWidget {
  final OrderDetail order;
  final String printType; // 'customer_receipt' or 'tailor_sheet'

  const EditablePrintPreviewScreen({
    super.key,
    required this.order,
    required this.printType,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orderService = ref.read(orderServiceProvider);
    final theme = Theme.of(context);

    // Store controllers persistently to prevent focus loss
    final controllers = useMemoized(
      () => <String, Map<String, TextEditingController>>{},
      [],
    );

    // Create advanced controller
    final advancedController = useMemoized(() => TextEditingController(), []);

    // Initialize with order data on first build - delay to avoid build cycle modification
    useEffect(() {
      Future(() {
        ref.read(printDataProvider.notifier).initializeWithOrder(order);
      });
      return null;
    }, []);

    // Initialize advanced controller with current value
    useEffect(() {
      final printData = ref.read(printDataProvider);
      if (advancedController.text.isEmpty) {
        advancedController.text = printData.advanced.toStringAsFixed(2);
      }
      return null;
    }, []);

    // Dispose controllers when widget is disposed
    useEffect(() {
      return () {
        for (final garmentControllers in controllers.values) {
          garmentControllers['quantity']?.dispose();
          garmentControllers['rate']?.dispose();
        }
        controllers.clear();
        advancedController.dispose();
      };
    }, []);

    return Scaffold(
      appBar: AppBar(title: Text(_getTitle())),
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Column(
        children: [
          Expanded(
            child: Consumer(
              builder: (context, ref, child) {
                final printData = ref.watch(printDataProvider);
                final printDataNotifier = ref.read(printDataProvider.notifier);

                if (printData.isLoading) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 16),
                        Text('Loading...', style: theme.textTheme.bodyLarge),
                      ],
                    ),
                  );
                }

                if (printData.error != null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error,
                          size: 64,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text('Error', style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 8),
                        Text(
                          printData.error!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: () => printDataNotifier.clearError(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }

                return _buildEditableTable(
                  printData,
                  printDataNotifier,
                  theme,
                  controllers,
                  advancedController,
                );
              },
            ),
          ),
          // Only show action buttons when keyboard is not visible
          if (MediaQuery.of(context).viewInsets.bottom == 0)
            SafeArea(
              child: Consumer(
                builder: (context, ref, child) {
                  final printData = ref.watch(printDataProvider);
                  return _buildActionButtons(
                    context,
                    printData,
                    orderService,
                    ref,
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  String _getTitle() {
    switch (printType) {
      case 'customer_receipt':
        return 'Customer Receipt Preview';
      case 'tailor_sheet':
        return 'Tailor Job Sheet Preview';
      default:
        return 'Print Preview';
    }
  }

  Widget _buildEditableTable(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
    ThemeData theme,
    Map<String, Map<String, TextEditingController>> controllers,
    TextEditingController advancedController,
  ) {
    return Container(
      margin: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.outline),
        borderRadius: BorderRadius.circular(12),
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        children: [
          // Fixed header with horizontal scroll
          _buildScrollableHeader(theme),
          // Optimized table rows with horizontal scroll
          Expanded(
            child: Consumer(
              builder: (context, ref, child) {
                final printData = ref.watch(printDataProvider);

                // Show loading skeleton while data is loading
                if (printData.isLoading) {
                  return _buildLoadingSkeleton(theme);
                }

                // Show error state if there's an error
                if (printData.error != null) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 48,
                          color: theme.colorScheme.error,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Error loading data',
                          style: TextStyle(
                            fontSize: 16,
                            color: theme.colorScheme.error,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          printData.error!,
                          style: TextStyle(
                            fontSize: 14,
                            color: theme.colorScheme.onSurface.withOpacity(0.7),
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                // Show optimized table rows
                return _buildOptimizedTableRows(
                  printData,
                  ref.read(printDataProvider.notifier),
                  theme,
                  controllers,
                );
              },
            ),
          ),
          // Summary section
          Consumer(
            builder: (context, ref, child) {
              final printData = ref.watch(printDataProvider);
              return _buildSummarySection(
                printData,
                ref.read(printDataProvider.notifier),
                theme,
                advancedController,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildScrollableHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: _getTableWidth(),
            child: Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text(
                    'QTY',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 200,
                  child: Text(
                    'ITEM NAME',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 100,
                  child: Text(
                    'RATE',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 100,
                  child: Text(
                    'SUBTOTAL',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.right,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildOptimizedTableRows(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
    ThemeData theme,
    Map<String, Map<String, TextEditingController>> controllers,
  ) {
    // Performance optimization: Use ListView.builder for large lists
    return ListView.builder(
      itemCount: printData.garments.length,
      // Cache extent for better performance on mobile
      cacheExtent: 200,
      // Smooth scrolling physics
      physics: const BouncingScrollPhysics(),
      // Add performance monitoring
      itemBuilder: (context, index) {
        final stopwatch = Stopwatch()..start();

        final garment = printData.garments[index];
        final widget = _buildOptimizedTableRow(
          garment,
          printDataNotifier,
          theme,
          controllers,
          index,
        );

        stopwatch.stop();
        if (stopwatch.elapsedMilliseconds > 5) {
          _logPerformance('Row $index Build', stopwatch.elapsed);
        }

        return widget;
      },
    );
  }

  Widget _buildOptimizedTableRow(
    EditableGarmentItem garment,
    PrintDataNotifier printDataNotifier,
    ThemeData theme,
    Map<String, Map<String, TextEditingController>> controllers,
    int index,
  ) {
    // Ensure controllers exist for this garment
    if (!controllers.containsKey(garment.id)) {
      controllers[garment.id] = {
        'quantity': TextEditingController(text: garment.quantity.toString()),
        'rate': TextEditingController(text: garment.rate.toString()),
      };
    }

    final quantityController = controllers[garment.id]!['quantity']!;
    final rateController = controllers[garment.id]!['rate']!;

    // Only update controller values if they're empty (initial load)
    if (quantityController.text.isEmpty) {
      quantityController.text = garment.quantity.toString();
    }
    if (rateController.text.isEmpty) {
      rateController.text = garment.rate.toStringAsFixed(2);
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: theme.colorScheme.outline.withOpacity(0.3)),
        ),
        color: theme.colorScheme.surface,
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: _getTableWidth(),
            child: Row(
              children: [
                // Quantity (editable)
                SizedBox(
                  width: 80,
                  child: TextFormField(
                    controller: quantityController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      isDense: true,
                      filled: true,
                      fillColor: theme.colorScheme.surfaceVariant.withOpacity(
                        0.3,
                      ),
                    ),
                    onTap: () {
                      quantityController.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: quantityController.text.length,
                      );
                    },
                    onChanged: (value) {
                      final quantity = int.tryParse(value) ?? 1;
                      printDataNotifier.updateGarmentQuantity(
                        garment.id,
                        quantity,
                      );
                    },
                  ),
                ),
                const SizedBox(width: 16),
                // Item name (fixed)
                SizedBox(
                  width: 200,
                  child: Text(
                    garment.displayName,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 16),
                // Rate (editable)
                SizedBox(
                  width: 100,
                  child: TextFormField(
                    controller: rateController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$')),
                    ],
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurface,
                    ),
                    decoration: InputDecoration(
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                          color: theme.colorScheme.primary,
                          width: 2,
                        ),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      isDense: true,
                      filled: true,
                      fillColor: theme.colorScheme.surfaceVariant.withOpacity(
                        0.3,
                      ),
                    ),
                    onTap: () {
                      rateController.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: rateController.text.length,
                      );
                    },
                    onChanged: (value) {
                      final rate = double.tryParse(value) ?? 0.0;
                      printDataNotifier.updateGarmentRate(garment.id, rate);
                    },
                  ),
                ),
                const SizedBox(width: 16),
                // Sub-total (calculated)
                SizedBox(
                  width: 100,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer.withOpacity(
                        0.3,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: theme.colorScheme.primary.withOpacity(0.3),
                      ),
                    ),
                    child: Text(
                      garment.subTotal.toStringAsFixed(2),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: theme.colorScheme.primary,
                      ),
                      textAlign: TextAlign.right,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Calculate table width for horizontal scrolling
  double _getTableWidth() {
    // Fixed column widths + spacing: 80 + 16 + 200 + 16 + 100 + 16 + 100 = 528px
    return 80 + 16 + 200 + 16 + 100 + 16 + 100;
  }

  // Performance monitoring and debugging
  void _logPerformance(String operation, Duration duration) {
    if (duration.inMilliseconds > 16) {
      // More than one frame
      print(
        'Performance Warning: $operation took ${duration.inMilliseconds}ms',
      );
    }
  }

  // Loading skeleton for better UX
  Widget _buildLoadingSkeleton(ThemeData theme) {
    return ListView.builder(
      itemCount: 3, // Show 3 skeleton rows
      itemBuilder: (context, index) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.colorScheme.outline.withOpacity(0.3),
              ),
            ),
            color: theme.colorScheme.surface,
          ),
          child: Row(
            children: [
              // Skeleton for quantity
              Container(
                width: 80,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              // Skeleton for item name
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              // Skeleton for rate
              Container(
                width: 100,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              const SizedBox(width: 12),
              // Skeleton for subtotal
              Container(
                width: 100,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSummarySection(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
    ThemeData theme,
    TextEditingController advancedController,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceVariant.withOpacity(0.3),
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
        ),
        border: Border(
          top: BorderSide(color: theme.colorScheme.outline.withOpacity(0.3)),
        ),
      ),
      child: Column(
        children: [
          // Total row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.primary.withOpacity(0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'TOTAL',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: theme.colorScheme.primary,
                  ),
                ),
                Text(
                  printData.total.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Advanced row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: theme.colorScheme.secondaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.secondary.withOpacity(0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'ADVANCED',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: theme.colorScheme.secondary,
                  ),
                ),
                Text(
                  printData.advanced.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: theme.colorScheme.secondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // Balance row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: printData.balance < 0
                  ? theme.colorScheme.errorContainer.withOpacity(0.3)
                  : theme.colorScheme.tertiaryContainer.withOpacity(0.3),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: printData.balance < 0
                    ? theme.colorScheme.error.withOpacity(0.3)
                    : theme.colorScheme.tertiary.withOpacity(0.3),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'BALANCE',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: printData.balance < 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.tertiary,
                  ),
                ),
                Text(
                  printData.balance.toStringAsFixed(2),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: printData.balance < 0
                        ? theme.colorScheme.error
                        : theme.colorScheme.tertiary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    PrintDataState printData,
    OrderService orderService,
    WidgetRef ref,
  ) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        boxShadow: [
          BoxShadow(
            color: theme.shadowColor.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 3,
            offset: const Offset(0, -1),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _handlePrint(context, ref, orderService),
              icon: const Icon(Icons.print, size: 20),
              label: const Text('Print', style: TextStyle(fontSize: 14)),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () => _handleSave(context, ref, orderService),
              icon: const Icon(Icons.save, size: 20),
              label: const Text('Save', style: TextStyle(fontSize: 14)),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePrint(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
  ) async {
    await _performAction(context, ref, orderService, 'print');
  }

  Future<void> _handleSave(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
  ) async {
    await _performAction(context, ref, orderService, 'save');
  }

  Future<void> _performAction(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    String action,
  ) async {
    final printDataNotifier = ref.read(printDataProvider.notifier);
    final printData = ref.read(printDataProvider);

    // Validate inputs
    if (!printDataNotifier.validateInputs()) {
      return;
    }

    try {
      printDataNotifier.setLoading(true);

      // Update order in database
      await _updateOrderInDatabase(orderService, printData);

      // Generate PDF
      final printer = PdfPrinter();
      Uint8List pdfBytes;
      switch (printType) {
        case 'customer_receipt':
          pdfBytes = await printer.generateCustomerPdf(
            _createUpdatedOrderDetail(printData),
          );
          break;
        case 'tailor_sheet':
          pdfBytes = await JobSheetPrinter().generate(
            _createUpdatedOrderDetail(printData),
            PdfPrinter.a5Format,
          );
          break;
        default:
          throw Exception('Unknown print type: $printType');
      }

      // Perform the requested action
      switch (action) {
        case 'print':
          await printer.printPdf(pdfBytes);
          break;
        case 'save':
          final filename = _getFileName();
          final filePath = await printer.savePdfToFile(pdfBytes, filename);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('PDF saved to: $filePath'),
                backgroundColor: Colors.green,
              ),
            );
          }
          break;
      }

      printDataNotifier.setLoading(false);
    } catch (e) {
      printDataNotifier.setError('Error performing $action: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _updateOrderInDatabase(
    OrderService orderService,
    PrintDataState printData,
  ) async {
    // Convert editable garments back to regular garments
    final updatedGarments = printData.garments.map((editableGarment) {
      return Garment.create(
        orderId: order.id,
        type: GarmentType.fromString(editableGarment.type),
        quantity: editableGarment.quantity,
        rate: editableGarment.rate,
        notes: editableGarment.notes,
      );
    }).toList();

    // Update the order
    await orderService.updateOrder(
      orderId: order.id,
      customerName: order.customerName,
      phone: order.phone,
      address: order.address,
      deliveryDate: order.deliveryDate,
      notes: order.notes,
      total: printData.total,
      paid: printData.advanced,
      garments: updatedGarments,
    );
  }

  OrderDetail _createUpdatedOrderDetail(PrintDataState printData) {
    final updatedGarments = printData.garments.map((editableGarment) {
      return GarmentDetail(
        id: editableGarment.id,
        type: editableGarment.type,
        displayName: editableGarment.displayName,
        quantity: editableGarment.quantity,
        rate: editableGarment.rate,
        notes: editableGarment.notes,
        measurements:
            const {}, // Will be populated from original order if needed
      );
    }).toList();

    return OrderDetail(
      id: order.id,
      orderNumber: order.orderNumber,
      customerName: order.customerName,
      phone: order.phone,
      address: order.address,
      deliveryDate: order.deliveryDate,
      createdAt: order.createdAt,
      updatedAt: DateTime.now(),
      status: order.status,
      notes: order.notes,
      garments: updatedGarments,
      shopName: order.shopName,
      shopAddress: order.shopAddress,
      shopPhone: order.shopPhone,
      paid: printData.advanced,
    );
  }

  String _getFileName() {
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    switch (printType) {
      case 'customer_receipt':
        return 'receipt_${order.orderNumber}_$timestamp.pdf';
      case 'tailor_sheet':
        return 'tailor_sheet_${order.orderNumber}_$timestamp.pdf';
      default:
        return 'order_${order.orderNumber}_$timestamp.pdf';
    }
  }
}
