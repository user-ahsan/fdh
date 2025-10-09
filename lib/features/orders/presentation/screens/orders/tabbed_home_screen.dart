import 'dart:async';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/constants/ui_constants.dart';
import '../../../data/db/app_database.dart' as app_db;
import 'create_order_screen.dart';
import 'order_detail_screen.dart';
import '../../../../../shared/widgets/app_drawer.dart';
import '../../widgets/order_card_widget.dart';
import '../../widgets/bottom_dock_widget.dart';
import '../../../../../shared/widgets/skeleton_loader_widget.dart';

class TabbedHomeScreen extends HookConsumerWidget {
  final int initialTabIndex;

  const TabbedHomeScreen({Key? key, this.initialTabIndex = 0})
    : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchQuery = useState('');
    final debouncedSearchQuery = useState('');
    final selectedFilter = useState('all');
    final currentSortField = useState(SettingsService.defaultSortField);
    final currentSortOrder = useState(SettingsService.defaultSortOrder);

    final searchFocusNode = useFocusNode();
    final searchController = useTextEditingController(text: '');
    final allowFocus = useState(false);

    useEffect(() {
      Future.delayed(const Duration(milliseconds: 100), () {
        if (context.mounted) {
          allowFocus.value = true;

          while (Navigator.of(context, rootNavigator: true).canPop()) {
            try {
              Navigator.of(context, rootNavigator: true).pop();
            } catch (_) {
              break;
            }
          }
        }
      });
      return null;
    }, const []);

    useEffect(() {
      final timer = Timer(const Duration(milliseconds: 300), () {
        debouncedSearchQuery.value = searchQuery.value;
      });
      return timer.cancel;
    }, [searchQuery.value]);

    useEffect(() {
      if (searchController.text != searchQuery.value) {
        searchController.value = TextEditingValue(
          text: searchQuery.value,
          selection: TextSelection.collapsed(offset: searchQuery.value.length),
        );
      }
      return null;
    }, [searchQuery.value]);

    final activeOrdersAsync = ref.watch(activeOrdersStreamProvider);
    final activePrev = useRef<List<app_db.Order>?>(
      activeOrdersAsync.asData?.value,
    );
    if (activeOrdersAsync.hasValue) {
      activePrev.value = activeOrdersAsync.value;
    }
    // Defer sync-status watch until after first frame to speed up initial paint
    final watchSync = useState(false);
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        watchSync.value = true;
      });
      return null;
    }, const []);
    final AsyncValue<String> syncStatus = watchSync.value
        ? ref.watch(databaseSyncStatusProvider)
        : const AsyncData('connected');
    final lastSyncTime = ref.watch(cloudLastSyncProvider);
    final connectivityStatus = ref.watch(connectivityStatusProvider);

    // Removed pulse animation per request

    return DefaultTabController(
      length: 2,
      initialIndex: initialTabIndex,
      child: Builder(
        builder: (context) => Scaffold(
          resizeToAvoidBottomInset: true,
          drawer: Builder(
            builder: (drawerContext) => AppDrawer(
              onNewOrder: () {
                Navigator.of(drawerContext).push(
                  MaterialPageRoute(
                    builder: (context) => const CreateOrderScreen(),
                  ),
                );
              },
              onSelectActiveTab: () {
                DefaultTabController.of(drawerContext).animateTo(0);
              },
              onSelectCompletedTab: () {
                DefaultTabController.of(drawerContext).animateTo(1);
              },
              onSyncNow: () => _triggerSync(drawerContext, ref),
            ),
          ),
          appBar: AppBar(
            title: AnimatedBuilder(
              animation: DefaultTabController.of(context),
              builder: (context, child) {
                final tabController = DefaultTabController.of(context);
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      tabController.index == 0
                          ? Icons.assignment
                          : Icons.check_circle,
                      size: UIConstants.iconSize,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: UIConstants.spacingSm),
                    Text(
                      tabController.index == 0
                          ? 'Active Orders'
                          : 'Completed Orders',
                    ),
                  ],
                );
              },
            ),
            actions: [
              // Sync status indicator (no animation)
              IconButton(
                icon: syncStatus.when(
                  data: (status) => Icon(
                    _cloudIconForStatus(status),
                    color: _cloudColorForStatus(status),
                  ),
                  loading: () =>
                      const Icon(Icons.cloud_sync, color: Colors.orange),
                  error: (error, stack) =>
                      const Icon(Icons.cloud_off, color: Colors.red),
                ),
                onPressed: () {
                  // Show sync status dialog
                  _showSyncStatusDialog(
                    context,
                    syncStatus,
                    lastSyncTime,
                    connectivityStatus,
                  );
                },
                tooltip: syncStatus.when(
                  data: (status) => _tooltipForStatus(status, lastSyncTime),
                  loading: () => 'Checking database connection...',
                  error: (error, stack) => 'Database connection error',
                ),
              ),
              // Printer status indicator (temporarily disabled)
              // if (printService.printMethod == PrintMethod.thermal)
              //   IconButton(
              //     icon: const Icon(Icons.print_disabled, color: Colors.red),
              //     onPressed: () {
              //       Navigator.of(context).push(
              //         MaterialPageRoute(
              //           builder: (context) => const PrinterSettingsScreen(),
              //         ),
              //       );
              //     },
              //     tooltip:
              //         'Thermal printing not available in cross-platform mode',
              //   ),
              // Removed search icon; search field present in AppBar title
              // Only search and connection indicator remain in the AppBar
            ],
          ),
          body: Builder(
            builder: (tabContext) => GestureDetector(
              onTap: () {
                searchFocusNode.unfocus();
                FocusScope.of(context).unfocus();
              },
              behavior: HitTestBehavior.translucent,
              child: Column(
                children: [
                  RepaintBoundary(
                    child: _SearchBarWidget(
                      controller: searchController,
                      searchQuery: searchQuery,
                      focusNode: searchFocusNode,
                      canRequestFocus: allowFocus.value,
                    ),
                  ),
                  Expanded(
                    child: Stack(
                      children: [
                        RepaintBoundary(
                          child: TabBarView(
                            children: [
                              _ActiveOrdersTab(
                                ref: ref,
                                debouncedSearchQuery:
                                    debouncedSearchQuery.value,
                                selectedFilter: selectedFilter.value,
                                currentSortField: currentSortField.value,
                                currentSortOrder: currentSortOrder.value,
                              ),
                              _CompletedOrdersTab(
                                ref: ref,
                                debouncedSearchQuery:
                                    debouncedSearchQuery.value,
                                selectedFilter: selectedFilter.value,
                                currentSortField: currentSortField.value,
                                currentSortOrder: currentSortOrder.value,
                              ),
                            ],
                          ),
                        ),
                        _KeyboardAwareDock(tabContext: tabContext),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<app_db.Order> _filterOrders(
    List<app_db.Order> orders,
    String searchQuery,
    String filter, {
    String? statusFilter,
  }) {
    var filteredOrders = orders;

    if (searchQuery.isNotEmpty) {
      filteredOrders = filteredOrders.where((order) {
        return order.customerName.toLowerCase().contains(
              searchQuery.toLowerCase(),
            ) ||
            order.phone.contains(searchQuery) ||
            order.orderNumber.toLowerCase().contains(searchQuery.toLowerCase());
      }).toList();
    }

    if (statusFilter != null) {
      if (statusFilter == 'active') {
        filteredOrders = filteredOrders
            .where((order) => order.status != 'completed')
            .toList();
      } else if (statusFilter == 'completed') {
        filteredOrders = filteredOrders
            .where((order) => order.status == 'completed')
            .toList();
      }
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startOfWeek = today.subtract(Duration(days: today.weekday - 1));

    switch (filter) {
      case 'today':
        filteredOrders = filteredOrders.where((order) {
          final orderDate = DateTime(
            order.createdAt.year,
            order.createdAt.month,
            order.createdAt.day,
          );
          return orderDate.isAtSameMomentAs(today);
        }).toList();
        break;
      case 'this_week':
        filteredOrders = filteredOrders.where((order) {
          final orderDate = DateTime(
            order.createdAt.year,
            order.createdAt.month,
            order.createdAt.day,
          );
          return orderDate.isAtSameMomentAs(startOfWeek) ||
              orderDate.isAfter(startOfWeek);
        }).toList();
        break;
      case 'overdue':
        filteredOrders = filteredOrders.where((order) {
          return order.deliveryDate.isBefore(DateTime.now());
        }).toList();
        break;
    }

    return filteredOrders;
  }

  List<app_db.Order> _sortOrders(
    List<app_db.Order> orders,
    String sortField,
    String sortOrder,
  ) {
    final sortedOrders = List<app_db.Order>.from(orders);

    sortedOrders.sort((a, b) {
      int comparison = 0;

      switch (sortField) {
        case 'created_at':
          comparison = a.createdAt.compareTo(b.createdAt);
          break;
        case 'updated_at':
          comparison = a.updatedAt.compareTo(b.updatedAt);
          break;
        case 'order_number':
          comparison = a.orderNumber.compareTo(b.orderNumber);
          break;
        case 'customer_name':
          comparison = a.customerName.compareTo(b.customerName);
          break;
        case 'delivery_date':
          comparison = a.deliveryDate.compareTo(b.deliveryDate);
          break;
        case 'total':
          comparison = a.total.compareTo(b.total);
          break;
        case 'status':
          comparison = a.status.compareTo(b.status);
          break;
        default:
          comparison = a.createdAt.compareTo(b.createdAt);
      }

      return sortOrder == 'desc' ? -comparison : comparison;
    });

    return sortedOrders;
  }

  void _handleSmartNavigation(BuildContext context, app_db.Order order) {
    final tabController = DefaultTabController.of(context);
    final isOrderCompleted = order.status == 'completed';
    final currentTabIndex = tabController.index;

    // Determine target tab: 0 = active, 1 = completed
    final targetTabIndex = isOrderCompleted ? 1 : 0;

    // If we need to switch tabs, do it first
    if (currentTabIndex != targetTabIndex) {
      tabController.animateTo(targetTabIndex);

      // Wait for tab animation to complete before navigating to detail screen
      Future.delayed(const Duration(milliseconds: 300), () {
        if (context.mounted) {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => OrderDetailScreen(orderId: order.id),
            ),
          );
        }
      });
    } else {
      // Same tab, navigate directly
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (context) => OrderDetailScreen(orderId: order.id),
        ),
      );
    }
  }

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
  }

  IconData _cloudIconForStatus(String status) {
    switch (status) {
      case 'synced':
      case 'connected':
        return Icons.cloud_done;
      case 'pending':
        return Icons.cloud_sync;
      case 'not_authenticated':
      case 'failed':
      case 'error':
        return Icons.cloud_off;
      default:
        return Icons.cloud_sync;
    }
  }

  Color _cloudColorForStatus(String status) {
    switch (status) {
      case 'synced':
      case 'connected':
        return Colors.green;
      case 'pending':
        return Colors.orange;
      case 'not_authenticated':
      case 'failed':
      case 'error':
        return Colors.red;
      default:
        return Colors.orange;
    }
  }

  String _tooltipForStatus(String status, DateTime? lastSyncTime) {
    switch (status) {
      case 'synced':
        return 'All data synced - Last sync: ${lastSyncTime != null ? _formatDateTime(lastSyncTime) : 'Never'}';
      case 'connected':
        return 'Connected to cloud database - Last sync: ${lastSyncTime != null ? _formatDateTime(lastSyncTime) : 'Never'}';
      case 'pending':
        return 'Pending uploads - check Sync Diagnostics';
      case 'not_authenticated':
        return 'Not authenticated';
      case 'error':
        return 'Database connection error';
      default:
        return 'Checking database connection...';
    }
  }

  void _showSyncStatusDialog(
    BuildContext context,
    AsyncValue<String> syncStatus,
    DateTime? lastSyncTime,
    bool connectivityStatus,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Database Sync Status'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  connectivityStatus ? Icons.wifi : Icons.wifi_off,
                  color: connectivityStatus ? Colors.green : Colors.red,
                ),
                const SizedBox(width: 8),
                Text(
                  connectivityStatus ? 'Connected' : 'No Internet',
                  style: TextStyle(
                    color: connectivityStatus ? Colors.green : Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            syncStatus.when(
              data: (status) =>
                  Text('Database Status: ${_getStatusText(status)}'),
              loading: () => const Text('Checking database connection...'),
              error: (error, stack) => Text('Error: $error'),
            ),
            const SizedBox(height: 8),
            Text(
              'Last Sync: ${lastSyncTime != null ? _formatDateTime(lastSyncTime) : 'Never'}',
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'connected':
        return 'Connected to cloud database';
      case 'not_authenticated':
        return 'Not authenticated';
      case 'error':
        return 'Database connection error';
      default:
        return 'Unknown status';
    }
  }

  Future<void> _triggerSync(BuildContext context, WidgetRef ref) async {
    BuildContext? dialogContext;
    try {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (ctx) {
          dialogContext = ctx;
          return const Center(child: CircularProgressIndicator());
        },
      );

      ref.read(syncStatusProvider.notifier).state = 'syncing';

      await ref.read(syncServiceProvider).syncPendingOrders();

      ref.read(syncStatusProvider.notifier).state = 'synced';
      ref.read(lastSyncTimeProvider.notifier).state = DateTime.now();

      if (dialogContext != null && dialogContext!.mounted) {
        Navigator.of(dialogContext!).pop();
      } else if (context.mounted &&
          Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Database sync completed successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (dialogContext != null && dialogContext!.mounted) {
        Navigator.of(dialogContext!).pop();
      } else if (context.mounted &&
          Navigator.of(context, rootNavigator: true).canPop()) {
        Navigator.of(context, rootNavigator: true).pop();
      }

      ref.read(syncStatusProvider.notifier).state = 'failed';

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Database sync failed: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}

class _ActiveOrdersTab extends StatefulWidget {
  final WidgetRef ref;
  final String debouncedSearchQuery;
  final String selectedFilter;
  final String currentSortField;
  final String currentSortOrder;

  const _ActiveOrdersTab({
    required this.ref,
    required this.debouncedSearchQuery,
    required this.selectedFilter,
    required this.currentSortField,
    required this.currentSortOrder,
  });

  @override
  State<_ActiveOrdersTab> createState() => _ActiveOrdersTabState();
}

class _ActiveOrdersTabState extends State<_ActiveOrdersTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final ordersAsync = widget.ref.watch(allOrdersStreamProvider);

    return RefreshIndicator(
      onRefresh: () async {
        developer.log('Pull-to-refresh Active Orders', name: 'UI.Refresh');
        try {
          final syncEngine = widget.ref.read(syncEngineProvider);
          await syncEngine.syncAll();

          final result = await widget.ref
              .read(syncStatusServiceProvider)
              .refreshSyncStatus();
          if (result.lastSyncTime != null) {
            widget.ref.read(lastSyncTimeProvider.notifier).state =
                result.lastSyncTime;
          }
        } catch (_) {}
      },
      child: _buildOrdersList(
        context,
        widget.ref,
        ordersAsync,
        widget.debouncedSearchQuery,
        widget.selectedFilter,
        false,
        widget.currentSortField,
        widget.currentSortOrder,
      ),
    );
  }

  Widget _buildOrdersList(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<app_db.Order>> ordersAsync,
    String debouncedSearchQuery,
    String filter,
    bool isCompleted,
    String sortField,
    String sortOrder,
  ) {
    return ordersAsync.when(
      data: (orders) {
        final parent = context
            .findAncestorWidgetOfExactType<TabbedHomeScreen>();
        if (parent == null) return const SizedBox();

        final filteredOrders = parent._filterOrders(
          orders,
          debouncedSearchQuery,
          filter,
          statusFilter: debouncedSearchQuery.isNotEmpty ? null : 'active',
        );
        final sortedOrders = parent._sortOrders(
          filteredOrders,
          sortField,
          sortOrder,
        );

        return _buildOrdersListBody(
          context,
          sortedOrders,
          debouncedSearchQuery,
          isCompleted,
        );
      },
      loading: () => const SkeletonListView(itemCount: 5),
      error: (error, stack) {
        developer.log(
          'Orders stream error: $error',
          name: 'UI.Orders',
          error: error,
          stackTrace: stack,
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 64, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Error loading orders',
                    style: TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrdersListBody(
    BuildContext context,
    List<app_db.Order> sortedOrders,
    String debouncedSearchQuery,
    bool isCompleted,
  ) {
    if (sortedOrders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 120,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isCompleted
                      ? Icons.check_circle_outline
                      : Icons.assignment_outlined,
                  size: 64,
                  color: Colors.grey[400],
                ),
                const SizedBox(height: 16),
                Text(
                  debouncedSearchQuery.isNotEmpty
                      ? 'No orders found matching "$debouncedSearchQuery"'
                      : isCompleted
                      ? 'No completed orders yet'
                      : 'No active orders found',
                  style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                  textAlign: TextAlign.center,
                ),
                if (debouncedSearchQuery.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Try adjusting your search terms',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ] else if (!isCompleted) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Tap the + button to create your first order',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 120),
      itemCount: sortedOrders.length,
      addAutomaticKeepAlives: true,
      addRepaintBoundaries: true,
      itemBuilder: (context, index) {
        final order = sortedOrders[index];
        return RepaintBoundary(
          key: ValueKey('order_${order.id}'),
          child: OrderCardWidget(
            order: order,
            onCustomNavigation: () {
              final parent = context
                  .findAncestorWidgetOfExactType<TabbedHomeScreen>();
              if (parent != null) {
                parent._handleSmartNavigation(context, order);
              }
            },
            isCurrentTabActive: true,
          ),
        );
      },
    );
  }
}

class _CompletedOrdersTab extends StatefulWidget {
  final WidgetRef ref;
  final String debouncedSearchQuery;
  final String selectedFilter;
  final String currentSortField;
  final String currentSortOrder;

  const _CompletedOrdersTab({
    required this.ref,
    required this.debouncedSearchQuery,
    required this.selectedFilter,
    required this.currentSortField,
    required this.currentSortOrder,
  });

  @override
  State<_CompletedOrdersTab> createState() => _CompletedOrdersTabState();
}

class _CompletedOrdersTabState extends State<_CompletedOrdersTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final ordersAsync = widget.ref.watch(allOrdersStreamProvider);

    return RefreshIndicator(
      onRefresh: () async {
        developer.log('Pull-to-refresh Completed Orders', name: 'UI.Refresh');
        try {
          final syncEngine = widget.ref.read(syncEngineProvider);
          await syncEngine.syncAll();

          final result = await widget.ref
              .read(syncStatusServiceProvider)
              .refreshSyncStatus();
          if (result.lastSyncTime != null) {
            widget.ref.read(lastSyncTimeProvider.notifier).state =
                result.lastSyncTime;
          }
        } catch (_) {}
      },
      child: _buildOrdersList(
        context,
        widget.ref,
        ordersAsync,
        widget.debouncedSearchQuery,
        widget.selectedFilter,
        true,
        widget.currentSortField,
        widget.currentSortOrder,
      ),
    );
  }

  Widget _buildOrdersList(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<app_db.Order>> ordersAsync,
    String debouncedSearchQuery,
    String filter,
    bool isCompleted,
    String sortField,
    String sortOrder,
  ) {
    return ordersAsync.when(
      data: (orders) {
        final parent = context
            .findAncestorWidgetOfExactType<TabbedHomeScreen>();
        if (parent == null) return const SizedBox();

        final filteredOrders = parent._filterOrders(
          orders,
          debouncedSearchQuery,
          filter,
          statusFilter: debouncedSearchQuery.isNotEmpty ? null : 'completed',
        );
        final sortedOrders = parent._sortOrders(
          filteredOrders,
          sortField,
          sortOrder,
        );

        return _buildOrdersListBody(
          context,
          sortedOrders,
          debouncedSearchQuery,
          isCompleted,
        );
      },
      loading: () => const SkeletonListView(itemCount: 5),
      error: (error, stack) {
        developer.log(
          'Orders stream error: $error',
          name: 'UI.Orders',
          error: error,
          stackTrace: stack,
        );
        return ListView(
          padding: const EdgeInsets.all(16),
          children: const [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.error_outline, size: 64, color: Colors.red),
                  SizedBox(height: 16),
                  Text(
                    'Error loading orders',
                    style: TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildOrdersListBody(
    BuildContext context,
    List<app_db.Order> sortedOrders,
    String debouncedSearchQuery,
    bool isCompleted,
  ) {
    if (sortedOrders.isEmpty) {
      return ListView(
        padding: const EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: 120,
        ),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isCompleted
                      ? Icons.check_circle_outline
                      : Icons.assignment_outlined,
                  size: 64,
                  color: Colors.grey[400],
                ),
                const SizedBox(height: 16),
                Text(
                  debouncedSearchQuery.isNotEmpty
                      ? 'No orders found matching "$debouncedSearchQuery"'
                      : isCompleted
                      ? 'No completed orders yet'
                      : 'No active orders found',
                  style: TextStyle(fontSize: 18, color: Colors.grey[600]),
                  textAlign: TextAlign.center,
                ),
                if (debouncedSearchQuery.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Try adjusting your search terms',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ] else if (!isCompleted) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Tap the + button to create your first order',
                    style: TextStyle(fontSize: 14, color: Colors.grey[500]),
                  ),
                ],
              ],
            ),
          ),
        ],
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 120),
      itemCount: sortedOrders.length,
      addAutomaticKeepAlives: true,
      addRepaintBoundaries: true,
      itemBuilder: (context, index) {
        final order = sortedOrders[index];
        return RepaintBoundary(
          key: ValueKey('order_${order.id}'),
          child: OrderCardWidget(
            order: order,
            onCustomNavigation: () {
              final parent = context
                  .findAncestorWidgetOfExactType<TabbedHomeScreen>();
              if (parent != null) {
                parent._handleSmartNavigation(context, order);
              }
            },
            isCurrentTabActive: false,
          ),
        );
      },
    );
  }
}

class _SearchBarWidget extends StatelessWidget {
  final TextEditingController controller;
  final ValueNotifier<String> searchQuery;
  final FocusNode focusNode;
  final bool canRequestFocus;

  const _SearchBarWidget({
    required this.controller,
    required this.searchQuery,
    required this.focusNode,
    required this.canRequestFocus,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(
        UIConstants.spacing,
        UIConstants.spacingSm,
        UIConstants.spacing,
        UIConstants.spacingSm,
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(UIConstants.radiusMd),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.04),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: controller,
        focusNode: focusNode,
        canRequestFocus: canRequestFocus,
        autofocus: false,
        enableInteractiveSelection: true,
        style: TextStyle(
          fontSize: UIConstants.fontSizeMd,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        decoration: InputDecoration(
          hintText: 'Search by customer name or order number',
          hintStyle: TextStyle(
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withOpacity(0.6),
            fontSize: UIConstants.fontSizeMd,
          ),
          prefixIcon: Icon(
            Icons.search,
            color: Theme.of(
              context,
            ).colorScheme.onSurfaceVariant.withOpacity(0.6),
            size: UIConstants.iconSize,
          ),
          suffixIcon: searchQuery.value.isNotEmpty
              ? IconButton(
                  icon: Icon(
                    Icons.clear,
                    color: Theme.of(
                      context,
                    ).colorScheme.onSurfaceVariant.withOpacity(0.6),
                    size: UIConstants.iconSize,
                  ),
                  onPressed: () {
                    searchQuery.value = '';
                    controller.clear();
                    FocusScope.of(context).unfocus();
                  },
                  tooltip: 'Clear search',
                )
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(UIConstants.radiusMd),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(UIConstants.radiusMd),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.outline.withOpacity(0.2),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(UIConstants.radiusMd),
            borderSide: BorderSide(
              color: Theme.of(context).colorScheme.primary,
              width: 2,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: UIConstants.spacing,
            vertical: UIConstants.spacingMd,
          ),
        ),
        onChanged: (q) => searchQuery.value = q,
      ),
    );
  }
}

class OrderSearchDelegate extends SearchDelegate<app_db.Order?> {
  final WidgetRef ref;

  OrderSearchDelegate(this.ref);

  @override
  List<Widget> buildActions(BuildContext context) {
    return [
      IconButton(
        icon: const Icon(Icons.clear),
        onPressed: () {
          query = '';
        },
      ),
    ];
  }

  @override
  Widget buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () {
        close(context, null);
      },
    );
  }

  @override
  Widget buildResults(BuildContext context) {
    return _buildSearchResults(context);
  }

  @override
  Widget buildSuggestions(BuildContext context) {
    return _buildSearchResults(context);
  }

  Widget _buildSearchResults(BuildContext context) {
    final activeOrdersAsync = ref.watch(activeOrdersStreamProvider);
    final completedOrdersAsync = ref.watch(completedOrdersStreamProvider);

    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Active'),
              Tab(text: 'Completed'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildSearchResultsForOrders(context, activeOrdersAsync),
                _buildSearchResultsForOrders(context, completedOrdersAsync),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResultsForOrders(
    BuildContext context,
    AsyncValue<List<app_db.Order>> ordersAsync,
  ) {
    return ordersAsync.when(
      data: (orders) {
        final filteredOrders = orders.where((order) {
          return order.customerName.toLowerCase().contains(
                query.toLowerCase(),
              ) ||
              order.phone.contains(query) ||
              order.orderNumber.toLowerCase().contains(query.toLowerCase());
        }).toList();

        final sortedOrders = _sortOrders(
          filteredOrders,
          SettingsService.defaultSortField,
          SettingsService.defaultSortOrder,
        );

        if (sortedOrders.isEmpty) {
          return const Center(child: Text('No orders found'));
        }

        return ListView.builder(
          itemCount: sortedOrders.length,
          itemBuilder: (context, index) {
            final order = sortedOrders[index];
            return ListTile(
              title: Text(order.orderNumber),
              subtitle: Text(order.customerName),
              onTap: () {
                close(context, order);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (context) => OrderDetailScreen(orderId: order.id),
                  ),
                );
              },
            );
          },
        );
      },
      loading: () => const SkeletonListView(itemCount: 5),
      error: (error, stack) => Center(child: Text('Error: $error')),
    );
  }

  List<app_db.Order> _sortOrders(
    List<app_db.Order> orders,
    String sortField,
    String sortOrder,
  ) {
    final sortedOrders = List<app_db.Order>.from(orders);

    sortedOrders.sort((a, b) {
      int comparison = 0;

      switch (sortField) {
        case 'created_at':
          comparison = a.createdAt.compareTo(b.createdAt);
          break;
        case 'updated_at':
          comparison = a.updatedAt.compareTo(b.updatedAt);
          break;
        case 'order_number':
          comparison = a.orderNumber.compareTo(b.orderNumber);
          break;
        case 'customer_name':
          comparison = a.customerName.compareTo(b.customerName);
          break;
        case 'delivery_date':
          comparison = a.deliveryDate.compareTo(b.deliveryDate);
          break;
        case 'total':
          comparison = a.total.compareTo(b.total);
          break;
        case 'status':
          comparison = a.status.compareTo(b.status);
          break;
        default:
          comparison = a.createdAt.compareTo(b.createdAt);
      }

      return sortOrder == 'desc' ? -comparison : comparison;
    });

    return sortedOrders;
  }
}

class _KeyboardAwareDock extends StatelessWidget {
  final BuildContext tabContext;

  const _KeyboardAwareDock({required this.tabContext});

  @override
  Widget build(BuildContext context) {
    final keyboardVisible = MediaQuery.of(context).viewInsets.bottom > 0;

    if (keyboardVisible) {
      return const SizedBox.shrink();
    }

    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: RepaintBoundary(child: _DockTabSelector(tabContext: tabContext)),
    );
  }
}

class _DockTabSelector extends StatefulWidget {
  final BuildContext tabContext;

  const _DockTabSelector({required this.tabContext});

  @override
  State<_DockTabSelector> createState() => _DockTabSelectorState();
}

class _DockTabSelectorState extends State<_DockTabSelector> {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = DefaultTabController.of(widget.tabContext);
    _tabController.addListener(_handleTabChange);
  }

  @override
  void dispose() {
    _tabController.removeListener(_handleTabChange);
    super.dispose();
  }

  void _handleTabChange() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return BottomDockWidget(
      selectedIndex: _tabController.index == 0 ? 0 : 2,
      onTabSelected: (index) {
        FocusScope.of(context).unfocus();

        int tabControllerIndex;
        if (index == 0) {
          tabControllerIndex = 0;
        } else if (index == 2) {
          tabControllerIndex = 1;
        } else {
          return;
        }

        _tabController.animateTo(tabControllerIndex);
        developer.log(
          'Tab selected: ${tabControllerIndex == 0 ? 'Active' : 'Completed'}',
          name: 'UI.Tab',
        );
      },
      onCenterAction: () {
        FocusScope.of(context).unfocus();
        Navigator.of(context).push(
          MaterialPageRoute(builder: (context) => const CreateOrderScreen()),
        );
      },
      tabs: const [
        DockTab(icon: Icons.assignment, label: 'Active'),
        DockTab(icon: Icons.add, label: 'New Order', isCenter: true),
        DockTab(icon: Icons.check_circle, label: 'Completed'),
      ],
    );
  }
}
