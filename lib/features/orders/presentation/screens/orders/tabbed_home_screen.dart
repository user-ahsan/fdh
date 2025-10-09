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
    // final printService = ref.read(printServiceProvider);

    // Debounce search query
    useEffect(() {
      final timer = Timer(const Duration(milliseconds: 300), () {
        debouncedSearchQuery.value = searchQuery.value;
      });
      return timer.cancel;
    }, [searchQuery.value]);

    // Persistent controller to avoid rebuilding TextEditingController each frame
    final searchController = useTextEditingController(text: '');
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
    // Completed tab watched lazily only inside its tab builder to reduce initial work
    // Keep previous data to avoid flicker when providers briefly report loading
    final activePrev = useRef<List<app_db.Order>?>(
      activeOrdersAsync.asData?.value,
    );
    // completedPrev will be filled lazily when Completed tab watches its stream
    final completedPrev = useRef<List<app_db.Order>?>(null);
    if (activeOrdersAsync.hasValue) {
      activePrev.value = activeOrdersAsync.value;
    }
    // completedPrev updated inside the Completed tab builder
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
            builder: (tabContext) => Column(
              children: [
                RepaintBoundary(
                  child: _buildSearchBar(
                    context,
                    searchController,
                    searchQuery,
                  ),
                ),
                Expanded(
                  child: Stack(
                    children: [
                      RepaintBoundary(
                        child: TabBarView(
                          children: [
                            // Active Orders Tab
                            RefreshIndicator(
                              onRefresh: () async {
                                developer.log(
                                  'Pull-to-refresh Active Orders',
                                  name: 'UI.Refresh',
                                );
                                // Trigger full sync instead of invalidating stream
                                // Stream will naturally emit only if data changes
                                try {
                                  final syncEngine = ref.read(
                                    syncEngineProvider,
                                  );
                                  await syncEngine.syncAll();

                                  final result = await ref
                                      .read(syncStatusServiceProvider)
                                      .refreshSyncStatus();
                                  if (result.lastSyncTime != null) {
                                    ref
                                            .read(lastSyncTimeProvider.notifier)
                                            .state =
                                        result.lastSyncTime;
                                  }
                                } catch (_) {}
                              },
                              child: _buildOrdersList(
                                context,
                                ref,
                                activeOrdersAsync,
                                debouncedSearchQuery.value,
                                selectedFilter.value,
                                false, // isCompleted = false
                                currentSortField.value,
                                currentSortOrder.value,
                                debouncedSearchQuery.value,
                                activePrev.value,
                              ),
                            ),
                            // Completed Orders Tab (lazy)
                            Builder(
                              builder: (context) {
                                final completedOrdersAsync = ref.watch(
                                  completedOrdersStreamProvider,
                                );
                                return RefreshIndicator(
                                  onRefresh: () async {
                                    developer.log(
                                      'Pull-to-refresh Completed Orders',
                                      name: 'UI.Refresh',
                                    );
                                    // Trigger full sync instead of invalidating stream
                                    // Stream will naturally emit only if data changes
                                    try {
                                      final syncEngine = ref.read(
                                        syncEngineProvider,
                                      );
                                      await syncEngine.syncAll();

                                      final result = await ref
                                          .read(syncStatusServiceProvider)
                                          .refreshSyncStatus();
                                      if (result.lastSyncTime != null) {
                                        ref
                                            .read(lastSyncTimeProvider.notifier)
                                            .state = result
                                            .lastSyncTime;
                                      }
                                    } catch (_) {}
                                  },
                                  child: _buildOrdersList(
                                    context,
                                    ref,
                                    completedOrdersAsync,
                                    debouncedSearchQuery.value,
                                    selectedFilter.value,
                                    true, // isCompleted = true
                                    currentSortField.value,
                                    currentSortOrder.value,
                                    debouncedSearchQuery.value,
                                    completedPrev.value,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      AnimatedPositioned(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                        left: 0,
                        right: 0,
                        bottom: MediaQuery.of(context).viewInsets.bottom,
                        child: RepaintBoundary(
                          child: _DockTabSelector(tabContext: tabContext),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSearchBar(
    BuildContext context,
    TextEditingController searchController,
    ValueNotifier<String> searchQuery,
  ) {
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
        controller: searchController,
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
                    searchController.clear();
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

  // _buildThumb migrated into _Thumb widget below

  Widget _buildOrdersList(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<List<app_db.Order>> ordersAsync,
    String searchQuery,
    String filter,
    bool isCompleted,
    String sortField,
    String sortOrder,
    String debouncedSearchQuery,
    List<app_db.Order>? previousData,
  ) {
    // If loading but we have previous data, render from cache to avoid flicker
    if (ordersAsync.isLoading && previousData != null) {
      developer.log(
        'Orders loading; using cached data (len=${previousData.length})',
        name: 'UI.Orders',
      );
      final filteredOrders = _filterOrders(previousData, searchQuery, filter);
      final sortedOrders = _sortOrders(filteredOrders, sortField, sortOrder);
      return _buildOrdersListBody(
        context,
        ref,
        sortedOrders,
        searchQuery,
        debouncedSearchQuery,
        isCompleted,
      );
    }

    return ordersAsync.when(
      data: (orders) {
        developer.log(
          'Orders data received (len=${orders.length}) isCompleted=$isCompleted',
          name: 'UI.Orders',
        );
        final filteredOrders = _filterOrders(orders, searchQuery, filter);
        final sortedOrders = _sortOrders(filteredOrders, sortField, sortOrder);
        return _buildOrdersListBody(
          context,
          ref,
          sortedOrders,
          searchQuery,
          debouncedSearchQuery,
          isCompleted,
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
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
    WidgetRef ref,
    List<app_db.Order> sortedOrders,
    String searchQuery,
    String debouncedSearchQuery,
    bool isCompleted,
  ) {
    // Always return a scrollable to keep RefreshIndicator happy and avoid layout issues
    final bool showCounter = searchQuery.isNotEmpty;
    final int baseCount = sortedOrders.isEmpty ? 1 : sortedOrders.length;
    final int counterCount = showCounter ? 1 : 0;
    final int itemCount = baseCount + counterCount;

    return ListView.builder(
      padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 120),
      itemCount: itemCount,
      itemBuilder: (context, index) {
        // Optional counter header at the top
        if (showCounter && index == 0) {
          return Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Theme.of(context).colorScheme.surfaceVariant,
            child: Row(
              children: [
                if (searchQuery != debouncedSearchQuery)
                  const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  const Icon(Icons.search, size: 16),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    searchQuery == debouncedSearchQuery
                        ? '${sortedOrders.length} order${sortedOrders.length == 1 ? '' : 's'} found for "$debouncedSearchQuery"'
                        : 'Searching...',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          );
        }

        final int dataIndex = index - counterCount;
        if (sortedOrders.isEmpty) {
          // Empty state item
          return Padding(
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
          );
        }

        final order = sortedOrders[dataIndex];
        return OrderCardWidget(order: order);
      },
    );
  }

  List<app_db.Order> _filterOrders(
    List<app_db.Order> orders,
    String searchQuery,
    String filter,
  ) {
    var filteredOrders = orders;

    // Apply search filter
    if (searchQuery.isNotEmpty) {
      filteredOrders = filteredOrders.where((order) {
        return order.customerName.toLowerCase().contains(
              searchQuery.toLowerCase(),
            ) ||
            order.phone.contains(searchQuery) ||
            order.orderNumber.toLowerCase().contains(searchQuery.toLowerCase());
      }).toList();
    }

    // Apply date filter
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

  // _formatDate no longer used (date formatting handled inline)

  String _formatDateTime(DateTime dateTime) {
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${localTime.day}/${localTime.month}/${localTime.year} ${localTime.hour}:${localTime.minute.toString().padLeft(2, '0')}';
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

  // Removed unused _showImportResult helper

  Future<void> _triggerSync(BuildContext context, WidgetRef ref) async {
    try {
      // Show loading indicator
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => const Center(child: CircularProgressIndicator()),
      );

      // Update sync status
      ref.read(syncStatusProvider.notifier).state = 'syncing';

      // Perform sync
      await ref.read(syncServiceProvider).syncPendingOrders();

      // Update sync status and time
      ref.read(syncStatusProvider.notifier).state = 'synced';
      ref.read(lastSyncTimeProvider.notifier).state = DateTime.now();

      // Close loading dialog
      if (context.mounted) {
        Navigator.of(context).pop();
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
      // Close loading dialog if still open
      if (context.mounted) {
        Navigator.of(context).pop();
      }

      // Update sync status to failed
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

  // _getGarmentCount migrated into _OrderListCard

  // _markOrderComplete migrated into _OrderListCard

  // Sort orders based on field and order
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

  // Removed unused _showSortDialog (sort is not in drawer; handled elsewhere)
}

// Search delegate for orders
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

        // Apply default sorting to search results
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
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stack) => Center(child: Text('Error: $error')),
    );
  }

  // Sort orders based on field and order (for search delegate)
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
      selectedIndex: _tabController.index == 0
          ? 0
          : 2, // Map TabController index to dock index
      onTabSelected: (index) {
        // Map dock indices to TabController indices
        // Dock: [Active=0, +Center=1, Completed=2]
        // TabController: [Active=0, Completed=1]
        int tabControllerIndex;
        if (index == 0) {
          tabControllerIndex = 0; // Active
        } else if (index == 2) {
          tabControllerIndex = 1; // Completed
        } else {
          // Center button (index 1) - don't animate tab controller
          return;
        }

        _tabController.animateTo(tabControllerIndex);
        developer.log(
          'Tab selected: ${tabControllerIndex == 0 ? 'Active' : 'Completed'}',
          name: 'UI.Tab',
        );
      },
      onCenterAction: () {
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
