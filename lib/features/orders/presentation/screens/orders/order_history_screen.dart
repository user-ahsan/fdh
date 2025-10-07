import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../data/db/app_database.dart';
import 'order_detail_screen.dart';

class OrderHistoryScreen extends HookConsumerWidget {
  const OrderHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchController = useTextEditingController();
    final searchQuery = useState('');
    final selectedStatus = useState('all');
    final selectedDateRange = useState<DateTimeRange?>(null);
    final sortBy = useState('created_at');
    final sortOrder = useState('desc');

    final allOrdersAsync = ref.watch(allOrdersStreamProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Order History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.search),
            onPressed: () {
              showSearch(
                context: context,
                delegate: OrderHistorySearchDelegate(ref),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value.startsWith('status_')) {
                selectedStatus.value = value.substring(7);
              } else if (value.startsWith('sort_')) {
                final parts = value.substring(5).split('_');
                sortBy.value = parts[0];
                sortOrder.value = parts[1];
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'status_all',
                child: Text('All Status'),
              ),
              const PopupMenuItem(
                value: 'status_active',
                child: Text('Active'),
              ),
              const PopupMenuItem(
                value: 'status_completed',
                child: Text('Completed'),
              ),
              const PopupMenuItem(
                value: 'status_cancelled',
                child: Text('Cancelled'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'sort_created_at_desc',
                child: Text('Newest First'),
              ),
              const PopupMenuItem(
                value: 'sort_created_at_asc',
                child: Text('Oldest First'),
              ),
              const PopupMenuItem(
                value: 'sort_delivery_date_desc',
                child: Text('Delivery Date (Latest)'),
              ),
              const PopupMenuItem(
                value: 'sort_delivery_date_asc',
                child: Text('Delivery Date (Earliest)'),
              ),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Search and filter bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              children: [
                // Search field
                TextField(
                  controller: searchController,
                  decoration: InputDecoration(
                    hintText: 'Search orders...',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    suffixIcon: searchQuery.value.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              searchController.clear();
                              searchQuery.value = '';
                            },
                          )
                        : null,
                  ),
                  onChanged: (value) {
                    searchQuery.value = value;
                  },
                ),
                const SizedBox(height: 12),

                // Filter chips
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip(
                        'All',
                        selectedStatus.value == 'all',
                        () => selectedStatus.value = 'all',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Active',
                        selectedStatus.value == 'active',
                        () => selectedStatus.value = 'active',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Completed',
                        selectedStatus.value == 'completed',
                        () => selectedStatus.value = 'completed',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Cancelled',
                        selectedStatus.value == 'cancelled',
                        () => selectedStatus.value = 'cancelled',
                      ),
                      const SizedBox(width: 8),
                      _buildFilterChip(
                        'Date Range',
                        selectedDateRange.value != null,
                        () => _selectDateRange(context, selectedDateRange),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Orders list
          Expanded(
            child: allOrdersAsync.when(
              data: (orders) {
                // Apply filters
                var filteredOrders = orders.where((order) {
                  // Status filter
                  if (selectedStatus.value != 'all' &&
                      order.status != selectedStatus.value) {
                    return false;
                  }

                  // Search filter
                  if (searchQuery.value.isNotEmpty) {
                    final query = searchQuery.value.toLowerCase();
                    if (!order.customerName.toLowerCase().contains(query) &&
                        !order.orderNumber.toLowerCase().contains(query) &&
                        !order.phone.contains(query)) {
                      return false;
                    }
                  }

                  // Date range filter
                  if (selectedDateRange.value != null) {
                    final orderDate = order.createdAt;
                    final startDate = selectedDateRange.value!.start;
                    final endDate = selectedDateRange.value!.end;
                    if (orderDate.isBefore(startDate) ||
                        orderDate.isAfter(endDate)) {
                      return false;
                    }
                  }

                  return true;
                }).toList();

                // Apply sorting
                filteredOrders.sort((a, b) {
                  int comparison = 0;
                  switch (sortBy.value) {
                    case 'created_at':
                      comparison = a.createdAt.compareTo(b.createdAt);
                      break;
                    case 'delivery_date':
                      comparison = a.deliveryDate.compareTo(b.deliveryDate);
                      break;
                    case 'customer_name':
                      comparison = a.customerName.compareTo(b.customerName);
                      break;
                    case 'order_number':
                      comparison = a.orderNumber.compareTo(b.orderNumber);
                      break;
                  }

                  return sortOrder.value == 'desc' ? -comparison : comparison;
                });

                if (filteredOrders.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.history, size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(
                          searchQuery.value.isNotEmpty ||
                                  selectedStatus.value != 'all' ||
                                  selectedDateRange.value != null
                              ? 'No orders match your filters'
                              : 'No orders found',
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (searchQuery.value.isNotEmpty ||
                            selectedStatus.value != 'all' ||
                            selectedDateRange.value != null)
                          TextButton(
                            onPressed: () {
                              searchController.clear();
                              searchQuery.value = '';
                              selectedStatus.value = 'all';
                              selectedDateRange.value = null;
                            },
                            child: const Text('Clear Filters'),
                          ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filteredOrders.length,
                  itemBuilder: (context, index) {
                    final order = filteredOrders[index];
                    return OrderHistoryCard(
                      order: order,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                OrderDetailScreen(orderId: order.id),
                          ),
                        );
                      },
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, stack) => Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error, size: 64, color: Colors.red),
                    const SizedBox(height: 16),
                    Text(
                      'Error loading orders',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      error.toString(),
                      style: Theme.of(
                        context,
                      ).textTheme.bodyMedium?.copyWith(color: Colors.grey[600]),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        ref.invalidate(allOrdersStreamProvider);
                      },
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, bool isSelected, VoidCallback onTap) {
    return FilterChip(
      label: Text(label),
      selected: isSelected,
      onSelected: (_) => onTap(),
      selectedColor: Colors.blue.withValues(alpha: 0.2),
      checkmarkColor: Colors.blue,
    );
  }

  Future<void> _selectDateRange(
    BuildContext context,
    ValueNotifier<DateTimeRange?> selectedDateRange,
  ) async {
    final dateRange = await showDateRangePicker(
      context: context,
      initialEntryMode: DatePickerEntryMode.input,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now(),
      initialDateRange: selectedDateRange.value,
    );

    if (dateRange != null) {
      selectedDateRange.value = dateRange;
    }
  }
}

class OrderHistoryCard extends StatelessWidget {
  final Order order;
  final VoidCallback onTap;

  const OrderHistoryCard({super.key, required this.order, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: _getStatusColor(order.status),
          child: Text(
            order.customerName[0].toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        title: Text(
          order.customerName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(order.orderNumber),
            Text(order.phone),
            Row(
              children: [
                Text(
                  'Created: ${_formatDate(order.createdAt)}',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(width: 16),
                Text(
                  'Delivery: ${_formatDate(order.deliveryDate)}',
                  style: TextStyle(
                    fontSize: 12,
                    color: _isOverdue(order.deliveryDate)
                        ? Colors.red
                        : Colors.grey,
                  ),
                ),
              ],
            ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildStatusChip(order.status),
            const SizedBox(height: 4),
            _buildSyncStatusIcon(order.syncStatus),
          ],
        ),
        isThreeLine: true,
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
        style: const TextStyle(color: Colors.white, fontSize: 10),
      ),
      backgroundColor: color,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildSyncStatusIcon(String syncStatus) {
    switch (syncStatus) {
      case 'synced':
        return const Icon(Icons.cloud_done, color: Colors.green, size: 16);
      case 'syncing':
        return const Icon(Icons.cloud_sync, color: Colors.blue, size: 16);
      case 'failed':
        return const Icon(Icons.cloud_off, color: Colors.red, size: 16);
      default:
        return const Icon(Icons.cloud_upload, color: Colors.orange, size: 16);
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'active':
        return Colors.blue;
      case 'completed':
        return Colors.green;
      case 'cancelled':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  String _formatDate(DateTime date) {
    final localDate = date.isUtc ? date.toLocal() : date;
    return '${localDate.day}/${localDate.month}/${localDate.year}';
  }

  bool _isOverdue(DateTime deliveryDate) {
    return deliveryDate.isBefore(DateTime.now());
  }
}

class OrderHistorySearchDelegate extends SearchDelegate<String> {
  final WidgetRef ref;

  OrderHistorySearchDelegate(this.ref);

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
        close(context, '');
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
    return FutureBuilder<List<Order>>(
      future: ref.read(ordersDaoProvider).searchOrders(query),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}'));
        }

        final orders = snapshot.data ?? [];

        if (orders.isEmpty) {
          return const Center(child: Text('No orders found'));
        }

        return ListView.builder(
          itemCount: orders.length,
          itemBuilder: (context, index) {
            final order = orders[index];
            return OrderHistoryCard(
              order: order,
              onTap: () {
                close(context, '');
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
    );
  }
}
