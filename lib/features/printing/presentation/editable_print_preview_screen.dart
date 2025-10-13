import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import '../../../../shared/models/order_detail.dart';
import '../../../../shared/models/order.dart';
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/orders/order_service.dart';
import '../../../../shared/services/core/settings_service.dart';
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

    // Store focus nodes for rate fields
    final rateFocusNodes = useMemoized(() => <String, FocusNode>{}, []);

    // Create advanced controller
    final advancedController = useMemoized(() => TextEditingController(), []);

    // Create notes controller for job sheet notes
    final notesController = useMemoized(() => TextEditingController(), []);

    // Create focus node for first rate field (kept for backward compatibility)
    final firstRateFocus = useFocusNode();

    // Initialize with order data on first build - delay to avoid build cycle modification
    useEffect(() {
      Future(() {
        final printDataNotifier = ref.read(printDataProvider.notifier);
        printDataNotifier.initializeWithOrder(order);

        // Initialize rates from order total if rates are 0
        Future.delayed(const Duration(milliseconds: 100), () {
          final printData = ref.read(printDataProvider);
          final allRatesZero = printData.garments.every((g) => g.rate == 0);

          if (allRatesZero && order.total > 0) {
            final totalQuantity = printData.garments.fold(
              0,
              (sum, g) => sum + g.quantity,
            );
            if (totalQuantity > 0) {
              final orderTotalInt = order.total.toInt();
              for (final garment in printData.garments) {
                final proportionalRate =
                    (orderTotalInt * garment.quantity / totalQuantity).round();
                printDataNotifier.updateGarmentRate(
                  garment.id,
                  proportionalRate,
                );
              }
            }
          }

          // Auto-focus first rate field after initialization
          Future.delayed(const Duration(milliseconds: 300), () {
            firstRateFocus.requestFocus();
            // Select all text after focus
            Future.delayed(const Duration(milliseconds: 50), () {
              final printData = ref.read(printDataProvider);
              if (printData.garments.isNotEmpty) {
                final controller =
                    controllers[printData.garments.first.id]?['rate'];
                if (controller != null) {
                  controller.selection = TextSelection(
                    baseOffset: 0,
                    extentOffset: controller.text.length,
                  );
                }
              }
            });
          });
        });
      });
      return null;
    }, []);

    // Initialize advanced controller with current value
    useEffect(() {
      final printData = ref.read(printDataProvider);
      if (advancedController.text.isEmpty) {
        advancedController.text = printData.advanced.toString();
      }
      return null;
    }, []);

    // Dispose controllers when widget is disposed
    useEffect(() {
      return () {
        // Clear provider state first
        try {
          final printDataNotifier = ref.read(printDataProvider.notifier);
          printDataNotifier.clearError();
          printDataNotifier.setLoading(false);
        } catch (e) {
          // Provider might already be disposed
        }

        // Then dispose controllers
        for (final garmentControllers in controllers.values) {
          garmentControllers['quantity']?.dispose();
          garmentControllers['rate']?.dispose();
        }
        controllers.clear();

        // Dispose focus nodes
        for (final focusNode in rateFocusNodes.values) {
          focusNode.dispose();
        }
        rateFocusNodes.clear();

        advancedController.dispose();
        notesController.dispose();
      };
    }, []);

    return Scaffold(
      appBar: AppBar(
        title: Text(_getTitle()),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            // Clear provider state before popping
            try {
              final printDataNotifier = ref.read(printDataProvider.notifier);
              printDataNotifier.clearError();
              printDataNotifier.setLoading(false);
            } catch (e) {
              // Provider might already be disposed
            }
            Navigator.of(context).pop();
          },
        ),
      ),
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
                  firstRateFocus,
                  notesController,
                  printType,
                  rateFocusNodes,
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
                    notesController,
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
    FocusNode firstRateFocus,
    final TextEditingController notesController,
    String printType,
    Map<String, FocusNode> rateFocusNodes,
  ) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(12),
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.1),
            spreadRadius: 1,
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: _getTableWidth(),
          child: Column(
            children: [
              // Fixed header
              _buildScrollableHeader(theme),
              // Optimized table rows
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
                            const Icon(
                              Icons.error_outline,
                              size: 48,
                              color: Colors.red,
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'Error loading data',
                              style: TextStyle(fontSize: 16, color: Colors.red),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              printData.error!,
                              style: const TextStyle(
                                fontSize: 14,
                                color: Colors.black54,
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
                      firstRateFocus,
                      rateFocusNodes,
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
                    notesController,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScrollableHeader(ThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.grey[300],
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(12),
          topRight: Radius.circular(12),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 60,
            child: Text(
              'QTY',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Colors.black,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          const SizedBox(
            width: 180,
            child: Text(
              'ITEM NAME',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Colors.black,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(width: 8),
          const SizedBox(
            width: 100,
            child: Text(
              'RATE',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Colors.black,
              ),
              textAlign: TextAlign.right,
            ),
          ),
          const SizedBox(width: 8),
          const SizedBox(
            width: 90,
            child: Text(
              'SUBTOTAL',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 14,
                color: Colors.black,
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOptimizedTableRows(
    PrintDataState printData,
    PrintDataNotifier printDataNotifier,
    ThemeData theme,
    Map<String, Map<String, TextEditingController>> controllers,
    FocusNode firstRateFocus,
    Map<String, FocusNode> rateFocusNodes,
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

        // Create or reuse focus node for this garment
        if (!rateFocusNodes.containsKey(garment.id)) {
          rateFocusNodes[garment.id] = FocusNode();
        }

        final widget = _buildOptimizedTableRow(
          garment,
          printDataNotifier,
          theme,
          controllers,
          index,
          index == 0 ? firstRateFocus : rateFocusNodes[garment.id],
          printData.garments,
          rateFocusNodes,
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
    FocusNode? focusNode,
    List<EditableGarmentItem> allGarments,
    Map<String, FocusNode> rateFocusNodes,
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
      rateController.text = garment.rate.toString();
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: Colors.grey[300]!)),
        color: Colors.white,
      ),
      child: Row(
        children: [
          // Quantity (editable)
          SizedBox(
            width: 60,
            child: TextFormField(
              controller: quantityController,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.blue, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                isDense: true,
                filled: true,
                fillColor: Colors.grey[100],
              ),
              onTap: () {
                quantityController.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: quantityController.text.length,
                );
              },
              onChanged: (value) {
                final quantity = int.tryParse(value) ?? 1;
                printDataNotifier.updateGarmentQuantity(garment.id, quantity);
              },
            ),
          ),
          const SizedBox(width: 8),
          // Item name (fixed)
          SizedBox(
            width: 180,
            child: Text(
              garment.displayName,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 8),
          // Rate (editable)
          SizedBox(
            width: 100,
            child: TextFormField(
              controller: rateController,
              focusNode: focusNode,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.right,
              maxLines: 1,
              textInputAction: TextInputAction.next,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Colors.black,
              ),
              decoration: InputDecoration(
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey[300]!),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.blue, width: 2),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 8,
                ),
                isDense: true,
                filled: true,
                fillColor: Colors.grey[100],
              ),
              onTap: () {
                rateController.selection = TextSelection(
                  baseOffset: 0,
                  extentOffset: rateController.text.length,
                );
              },
              onChanged: (value) {
                final rate = int.tryParse(value) ?? 0;
                printDataNotifier.updateGarmentRate(garment.id, rate);
              },
              onFieldSubmitted: (_) {
                // Move to next rate field or dismiss keyboard if last
                if (index < allGarments.length - 1) {
                  final nextGarment = allGarments[index + 1];
                  rateFocusNodes[nextGarment.id]?.requestFocus();
                } else {
                  // Last field - dismiss keyboard
                  focusNode?.unfocus();
                }
              },
            ),
          ),
          const SizedBox(width: 8),
          // Sub-total (calculated)
          SizedBox(
            width: 90,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
              decoration: BoxDecoration(
                color: Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: Text(
                garment.subTotal.toString(),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
                textAlign: TextAlign.right,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Calculate table width for horizontal scrolling
  double _getTableWidth() {
    // Fixed column widths + spacing: 60 + 8 + 180 + 8 + 100 + 8 + 90 = 454px
    // Plus horizontal padding from header: 8px left + 8px right = 16px
    return 60 + 8 + 180 + 8 + 100 + 8 + 90 + 16;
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
    TextEditingController notesController,
  ) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(12),
          bottomRight: Radius.circular(12),
        ),
        border: Border(top: BorderSide(color: Colors.grey[300]!)),
      ),
      child: Column(
        children: [
          // Total row
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'TOTAL',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.black,
                  ),
                ),
                Text(
                  printData.total.toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.black,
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
              color: Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.grey[300]!),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'ADVANCED',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                    color: Colors.black,
                  ),
                ),
                Text(
                  printData.advanced.toString(),
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: Colors.black,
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
              color: printData.balance < 0 ? Colors.red[50] : Colors.grey[100],
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: printData.balance < 0 ? Colors.red : Colors.grey[300]!,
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
                    color: printData.balance < 0 ? Colors.red : Colors.black,
                  ),
                ),
                Text(
                  printData.balance.toString(),
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: printData.balance < 0 ? Colors.red : Colors.black,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Notes field for job sheet (only for tailor sheets)
          if (printType == 'tailor_sheet') ...[
            const Text(
              'Job Sheet Notes',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.black,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.grey[50],
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.grey[300]!),
              ),
              child: TextField(
                controller: notesController,
                maxLines: 3,
                onChanged: (value) => {}, // Update notes in real-time if needed
                decoration: const InputDecoration(
                  hintText: 'Enter notes for job sheet (optional)',
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                ),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildActionButtons(
    BuildContext context,
    PrintDataState printData,
    OrderService orderService,
    WidgetRef ref,
    TextEditingController notesController,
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
              onPressed: () =>
                  _handleSave(context, ref, orderService, notesController),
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
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton(
              onPressed: () => _handleWhatsAppShare(
                context,
                ref,
                orderService,
                notesController,
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF25D366),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.share, size: 20),
                  SizedBox(width: 8),
                  Text('WhatsApp', style: TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: ElevatedButton.icon(
              onPressed: () =>
                  _handlePrint(context, ref, orderService, notesController),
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
        ],
      ),
    );
  }

  Future<void> _handlePrint(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    TextEditingController notesController,
  ) async {
    await _performAction(
      context,
      ref,
      orderService,
      'print',
      notesController: notesController,
    );
  }

  Future<void> _handleSave(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    TextEditingController notesController,
  ) async {
    await _performAction(
      context,
      ref,
      orderService,
      'save',
      notesController: notesController,
    );
  }

  Future<void> _handleWhatsAppShare(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    TextEditingController notesController,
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

      // Generate PDF with timeout
      final printer = PdfPrinter();
      Uint8List pdfBytes;
      try {
        switch (printType) {
          case 'customer_receipt':
            pdfBytes = await printer.generateCustomerPdf(
              _createUpdatedOrderDetail(printData),
            );
            break;
          case 'tailor_sheet':
            final notesText = notesController.text.trim();
            pdfBytes = await JobSheetPrinter().generate(
              _createUpdatedOrderDetail(printData),
              PdfPrinter.getConfiguredPageFormat(),
              logoPath: SettingsService.businessLogo,
              notes: notesText.isEmpty ? null : notesText,
            );
            break;
          default:
            throw Exception('Unknown print type: $printType');
        }
      } catch (e) {
        printDataNotifier.setLoading(false);
        throw Exception(
          'Failed to generate PDF: ${e.toString().replaceAll('Exception: ', '')}',
        );
      }

      // Share PDF using share_plus (works offline and attaches the file)
      final filename = _getFileName();
      await Share.shareXFiles(
        [XFile.fromData(pdfBytes, name: filename, mimeType: 'application/pdf')],
        text: 'Receipt for ${order.customerName} - Order ${order.orderNumber}',
      );

      printDataNotifier.setLoading(false);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('PDF shared successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      printDataNotifier.setLoading(false); // CRITICAL: Always clear loading
      printDataNotifier.setError('Error sharing: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  Future<void> _performAction(
    BuildContext context,
    WidgetRef ref,
    OrderService orderService,
    String action, {
    TextEditingController? notesController,
  }) async {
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

      // Generate PDF with timeout
      final printer = PdfPrinter();
      Uint8List pdfBytes;
      try {
        switch (printType) {
          case 'customer_receipt':
            pdfBytes = await printer.generateCustomerPdf(
              _createUpdatedOrderDetail(printData),
            );
            break;
          case 'tailor_sheet':
            final notesText = notesController?.text.trim() ?? '';
            pdfBytes = await JobSheetPrinter().generate(
              _createUpdatedOrderDetail(printData),
              PdfPrinter.getConfiguredPageFormat(),
              logoPath: SettingsService.businessLogo,
              notes: notesText.isEmpty ? null : notesText,
            );
            break;
          default:
            throw Exception('Unknown print type: $printType');
        }
      } catch (e) {
        printDataNotifier.setLoading(false);
        throw Exception(
          'Failed to generate PDF: ${e.toString().replaceAll('Exception: ', '')}',
        );
      }

      // Perform the requested action
      switch (action) {
        case 'print':
          try {
            await printer.printPdf(pdfBytes);
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Sent to printer'),
                  backgroundColor: Colors.green,
                  duration: Duration(seconds: 2),
                ),
              );
            }
          } catch (printError) {
            // On Android/Windows, printing is handled by OS
            // Don't show error - assume OS is handling it
            if (kDebugMode) {
              print('Print delegated to OS: $printError');
            }
          }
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
      printDataNotifier.setLoading(false); // CRITICAL: Always clear loading
      printDataNotifier.setError('Error performing $action: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Error: ${e.toString().replaceAll('Exception: ', '')}',
            ),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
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
        rate: editableGarment.rate.toDouble(),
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
      total: printData.total.toDouble(),
      paid: printData.advanced.toDouble(),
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
        rate: editableGarment.rate.toDouble(),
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
      paid: printData.advanced.toDouble(),
    );
  }

  String _getFileName() {
    // Sanitize customer name for filename
    final sanitizedCustomerName = order.customerName
        .replaceAll(
          RegExp(r'[<>:"/\\|?*]'),
          '',
        ) // Remove invalid filename chars
        .replaceAll(' ', '-') // Replace spaces with hyphens
        .trim();

    switch (printType) {
      case 'customer_receipt':
        return '${sanitizedCustomerName}-${order.orderNumber}-receipt.pdf';
      case 'tailor_sheet':
        return '${sanitizedCustomerName}-${order.orderNumber}-jobsheet.pdf';
      default:
        return '${sanitizedCustomerName}-${order.orderNumber}.pdf';
    }
  }
}
