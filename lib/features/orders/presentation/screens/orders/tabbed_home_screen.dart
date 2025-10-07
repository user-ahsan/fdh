import 'dart:async';
import 'dart:io';
import 'dart:developer' as developer;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../../../../../shared/services/media/image_attachment_service.dart';
import '../../../data/db/app_database.dart' as app_db;
// Removed unused export/import service import
import 'create_order_screen.dart';
import 'order_detail_screen.dart';
import '../../../../../shared/widgets/app_drawer.dart';

class TabbedHomeScreen extends HookConsumerWidget {
  final int initialTabIndex;

  const TabbedHomeScreen({Key? key, this.initialTabIndex = 0})
    : super(key: key);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchQuery = useState('');
    final debouncedSearchQuery = useState('');
    final selectedFilter = useState('all');
    final selectedTabIndex = useState(0);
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
      child: Scaffold(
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
          title: SizedBox(
            height: 40,
            child: TextField(
              controller: searchController,
              decoration: InputDecoration(
                hintText: 'Search by customer name or order number',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searchQuery.value.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          searchQuery.value = '';
                          searchController.clear();
                          FocusScope.of(context).unfocus();
                        },
                        tooltip: 'Clear search',
                      )
                    : null,
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
              onChanged: (q) => searchQuery.value = q,
            ),
          ),
          bottom: TabBar(
            onTap: (index) {
              selectedTabIndex.value = index;
              developer.log(
                'Tab selected: ${index == 0 ? 'Active' : 'Completed'}',
                name: 'UI.Tab',
              );
            },
            tabs: const [
              Tab(icon: Icon(Icons.assignment), text: 'Active'),
              Tab(icon: Icon(Icons.check_circle), text: 'Completed'),
            ],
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
        body: TabBarView(
          children: [
            // Active Orders Tab
            RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(activeOrdersStreamProvider);
                developer.log(
                  'Pull-to-refresh Active Orders',
                  name: 'UI.Refresh',
                );
                // Also ping database sync status immediately
                try {
                  final result = await ref
                      .read(syncStatusServiceProvider)
                      .refreshSyncStatus();
                  if (result.lastSyncTime != null) {
                    ref.read(lastSyncTimeProvider.notifier).state =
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
                    ref.invalidate(completedOrdersStreamProvider);
                    developer.log(
                      'Pull-to-refresh Completed Orders',
                      name: 'UI.Refresh',
                    );
                    try {
                      final result = await ref
                          .read(syncStatusServiceProvider)
                          .refreshSyncStatus();
                      if (result.lastSyncTime != null) {
                        ref.read(lastSyncTimeProvider.notifier).state =
                            result.lastSyncTime;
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
        floatingActionButton: FloatingActionButton(
          onPressed: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => const CreateOrderScreen(),
              ),
            );
          },
          child: const Icon(Icons.add),
        ),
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
      padding: const EdgeInsets.all(16),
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
        return _OrderListCard(order: order, isCompleted: isCompleted);
      },
    );
  }

  // Order list card moved to its own widget to allow memoization and reduce flicker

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
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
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

class _OrderListCard extends HookConsumerWidget {
  final app_db.Order order;
  final bool isCompleted;

  const _OrderListCard({required this.order, required this.isCompleted});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final imageService = ref.read(imageAttachmentServiceProvider);

    final isOverdue =
        !isCompleted && order.deliveryDate.isBefore(DateTime.now());

    return Card(
      key: ValueKey(order.id),
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => OrderDetailScreen(orderId: order.id),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Builder(
                builder: (context) {
                  final attsAsync = ref.watch(
                    attachmentsPreviewProvider(order.id),
                  );
                  return attsAsync.when(
                    data: (atts) {
                      if (atts.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.grey.shade200,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: Colors.grey.shade300,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.image,
                                  color: Colors.grey,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Text('No images'),
                            ],
                          ),
                        );
                      }
                      return SizedBox(
                        height: 48,
                        child: Stack(
                          children: [
                            for (int i = 0; i < atts.length; i++)
                              Positioned(
                                left: i * 24.0,
                                child: _Thumb(
                                  imageService: imageService,
                                  attachment: atts[i],
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                    loading: () => const SizedBox.shrink(),
                    error: (e, _) => const SizedBox.shrink(),
                  );
                },
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.orderNumber,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          order.customerName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isCompleted
                              ? Colors.green
                              : isOverdue
                              ? Colors.red
                              : Colors.blue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          isCompleted
                              ? 'Completed'
                              : isOverdue
                              ? 'Overdue'
                              : 'Active',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        SettingsService.formatDate(order.deliveryDate),
                        style: TextStyle(
                          fontSize: 12,
                          color: isOverdue ? Colors.red : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.phone, size: 16, color: Colors.grey[600]),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (context) {
                      final countAsync = ref.watch(
                        garmentCountProvider(order.id),
                      );
                      final count = countAsync.asData?.value ?? 0;
                      return Text(
                        '$count item${count != 1 ? 's' : ''}',
                        style: TextStyle(fontSize: 14, color: Colors.grey[600]),
                      );
                    },
                  ),
                ],
              ),
              if (order.total > 0) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    Text(
                      'Total: ${SettingsService.formatCurrency(order.total)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (order.paid > 0)
                      Text(
                        'Paid: ${SettingsService.formatCurrency(order.paid)}',
                        style: TextStyle(
                          fontSize: 14,
                          color: Colors.green[600],
                        ),
                      ),
                    if (order.remaining > 0)
                      Text(
                        'Remaining: ${SettingsService.formatCurrency(order.remaining)}',
                        style: TextStyle(fontSize: 14, color: Colors.red[600]),
                      ),
                  ],
                ),
              ],
              if (!isCompleted) ...[
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: () async {
                        try {
                          await ref
                              .read(ordersDaoProvider)
                              .markOrderComplete(order.id);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Order ${order.orderNumber} marked as complete',
                                ),
                                backgroundColor: Colors.green,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Error marking order complete: $e',
                                ),
                                backgroundColor: Colors.red,
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.check_circle, size: 18),
                      label: const Text('Mark Complete'),
                      style: TextButton.styleFrom(
                        foregroundColor: Colors.green,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumb extends HookWidget {
  final app_db.Attachment attachment;
  final ImageAttachmentService imageService;

  const _Thumb({required this.imageService, required this.attachment});

  @override
  Widget build(BuildContext context) {
    final allowIo = useState<bool>(false);
    final isMounted = useIsMounted();
    useEffect(() {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (isMounted()) {
          allowIo.value = true;
        }
      });
      return null;
    }, const []);
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white, width: 2),
        borderRadius: BorderRadius.circular(8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: FutureBuilder<File?>(
          future: allowIo.value
              ? imageService.getAttachmentThumbnail(attachment)
              : null,
          builder: (context, snapshot) {
            if (attachment.thumbnailPath != null &&
                attachment.thumbnailPath!.isNotEmpty) {
              final file = File(attachment.thumbnailPath!);
              if (file.existsSync()) {
                return Image.file(file, fit: BoxFit.cover);
              }
            }
            if (!allowIo.value ||
                snapshot.connectionState == ConnectionState.waiting) {
              return Container(
                color: Colors.grey.shade200,
                child: const Icon(Icons.image, color: Colors.grey, size: 18),
              );
            }
            final file = snapshot.data;
            if (file != null) {
              return Image.file(file, fit: BoxFit.cover);
            }
            if (attachment.thumbnailRemoteUrl != null &&
                attachment.thumbnailRemoteUrl!.isNotEmpty) {
              return Image.network(
                attachment.thumbnailRemoteUrl!,
                fit: BoxFit.cover,
              );
            }
            if (attachment.remoteUrl != null &&
                attachment.remoteUrl!.isNotEmpty) {
              return Image.network(attachment.remoteUrl!, fit: BoxFit.cover);
            }
            return Container(
              color: Colors.grey.shade200,
              child: const Icon(Icons.image, color: Colors.grey, size: 18),
            );
          },
        ),
      ),
    );
  }
}
