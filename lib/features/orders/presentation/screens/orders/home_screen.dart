import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../../../../shared/providers/providers.dart';
import '../../../data/db/app_database.dart' as app_db;
import 'create_order_screen.dart';
import 'order_detail_screen.dart';
import '../../../../../shared/widgets/app_drawer.dart';
import '../../../../../shared/services/core/settings_service.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends HookConsumerWidget {
  const HomeScreen({Key? key}) : super(key: key);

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
          return order.createdAt.isAfter(
            startOfWeek.subtract(const Duration(days: 1)),
          );
        }).toList();
        break;
      case 'overdue':
        filteredOrders = filteredOrders.where((order) {
          return order.deliveryDate.isBefore(now) &&
              order.status != 'completed';
        }).toList();
        break;
      case 'all':
      default:
        // No additional filtering
        break;
    }

    return filteredOrders;
  }

  void _showFilterDialog(
    BuildContext context,
    ValueNotifier<String> selectedFilter,
  ) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Filter Orders'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            RadioListTile<String>(
              title: const Text('All Orders'),
              value: 'all',
              groupValue: selectedFilter.value,
              onChanged: (value) {
                selectedFilter.value = value!;
                Navigator.of(context).pop();
              },
            ),
            RadioListTile<String>(
              title: const Text('Today'),
              value: 'today',
              groupValue: selectedFilter.value,
              onChanged: (value) {
                selectedFilter.value = value!;
                Navigator.of(context).pop();
              },
            ),
            RadioListTile<String>(
              title: const Text('This Week'),
              value: 'this_week',
              groupValue: selectedFilter.value,
              onChanged: (value) {
                selectedFilter.value = value!;
                Navigator.of(context).pop();
              },
            ),
            RadioListTile<String>(
              title: const Text('Overdue'),
              value: 'overdue',
              groupValue: selectedFilter.value,
              onChanged: (value) {
                selectedFilter.value = value!;
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final searchController = useTextEditingController();
    final searchQuery = useState('');
    final selectedFilter = useState('all');

    final activeOrdersAsync = ref.watch(activeOrdersStreamProvider);

    return Scaffold(
      drawer: AppDrawer(
        onNewOrder: () {
          Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const CreateOrderScreen()),
          );
        },
      ),
      appBar: AppBar(
        title: const Text('Active Orders'),
        actions: [
          // Removed search icon; search field in body
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (context) => const SettingsScreen()),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              selectedFilter.value = value;
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'all', child: Text('All Orders')),
              const PopupMenuItem(value: 'today', child: Text('Today')),
              const PopupMenuItem(value: 'this_week', child: Text('This Week')),
              const PopupMenuItem(value: 'overdue', child: Text('Overdue')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          // Search and filter bar
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: searchController,
                    decoration: const InputDecoration(
                      hintText: 'Search orders...',
                      prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(),
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                    ),
                    onChanged: (value) {
                      searchQuery.value = value;
                    },
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.filter_list),
                  onPressed: () {
                    _showFilterDialog(context, selectedFilter);
                  },
                ),
              ],
            ),
          ),
          // Orders list
          Expanded(
            child: activeOrdersAsync.when(
              data: (orders) {
                // Apply filters
                final filteredOrders = _filterOrders(
                  orders,
                  searchQuery.value,
                  selectedFilter.value,
                );

                if (filteredOrders.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.inbox, size: 64, color: Colors.grey),
                        const SizedBox(height: 16),
                        Text(
                          searchQuery.value.isNotEmpty ||
                                  selectedFilter.value != 'all'
                              ? 'No orders match your filters'
                              : 'No active orders',
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.grey,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          searchQuery.value.isNotEmpty ||
                                  selectedFilter.value != 'all'
                              ? 'Try adjusting your search or filter criteria'
                              : 'Tap + to create your first order',
                          style: const TextStyle(color: Colors.grey),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: filteredOrders.length,
                  itemBuilder: (context, index) {
                    final order = filteredOrders[index];
                    return OrderCard(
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
                        ref.invalidate(activeOrdersStreamProvider);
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
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          // Unfocus any text fields (e.g., search) before navigation
          FocusScope.of(context).unfocus();
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (context) => const CreateOrderScreen()),
          );
          // Ensure focus remains cleared when returning
          if (context.mounted) {
            FocusScope.of(context).unfocus();
          }
        },
        child: const Icon(Icons.add),
      ),
    );
  }
}

class OrderCard extends StatelessWidget {
  final app_db.Order order;
  final VoidCallback onTap;

  const OrderCard({Key? key, required this.order, required this.onTap})
    : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: ListTile(
        onTap: onTap,
        title: Text(
          order.customerName,
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(order.orderNumber),
            Text(order.phone),
            Text(
              'Delivery: ${SettingsService.formatDate(order.deliveryDate)}',
              style: TextStyle(
                color: _isOverdue(order.deliveryDate) ? Colors.red : null,
              ),
            ),
          ],
        ),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildSyncStatusIcon(order.syncStatus),
            const SizedBox(height: 4),
            Text('Order items', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        isThreeLine: true,
      ),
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

  // Removed unused _formatDate; using SettingsService.formatDate

  bool _isOverdue(DateTime deliveryDate) {
    return deliveryDate.isBefore(DateTime.now());
  }
}

class OrderSearchDelegate extends SearchDelegate<String> {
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
    if (query.isEmpty) {
      return const Center(child: Text('Enter a search term to find orders'));
    }

    return FutureBuilder<List<app_db.Order>>(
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
          return const Center(
            child: Text('No orders found matching your search'),
          );
        }

        return ListView.builder(
          itemCount: orders.length,
          itemBuilder: (context, index) {
            final order = orders[index];
            return OrderCard(
              order: order,
              onTap: () {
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
