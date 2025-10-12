import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/orders/data/db/app_database.dart';
import '../repositories/order_repository.dart';
import 'providers.dart';

/// State for paginated orders
class PaginatedOrdersState {
  final List<Order> orders;
  final int page;
  final bool hasMore;
  final bool isLoading;
  final bool isRefreshing;
  final String? error;
  final int totalCount;

  const PaginatedOrdersState({
    this.orders = const [],
    this.page = 1,
    this.hasMore = true,
    this.isLoading = false,
    this.isRefreshing = false,
    this.error,
    this.totalCount = 0,
  });

  /// Check if this is the first page
  bool get isFirstPage => page == 1;

  /// Check if there are orders
  bool get hasOrders => orders.isNotEmpty;

  /// Check if in error state
  bool get hasError => error != null;

  /// Copy with new values
  PaginatedOrdersState copyWith({
    List<Order>? orders,
    int? page,
    bool? hasMore,
    bool? isLoading,
    bool? isRefreshing,
    String? error,
    int? totalCount,
    bool clearError = false,
  }) {
    return PaginatedOrdersState(
      orders: orders ?? this.orders,
      page: page ?? this.page,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      error: clearError ? null : (error ?? this.error),
      totalCount: totalCount ?? this.totalCount,
    );
  }

  @override
  String toString() {
    return 'PaginatedOrdersState(page: $page, orders: ${orders.length}, hasMore: $hasMore, loading: $isLoading)';
  }
}

/// Notifier for managing paginated orders
class PaginatedOrdersNotifier extends StateNotifier<PaginatedOrdersState> {
  PaginatedOrdersNotifier(this._repository)
    : super(const PaginatedOrdersState()) {
    // Auto-load first page on creation
    loadMore();
  }

  final OrderRepository _repository;
  static const int _pageSize = 20;

  /// Load more orders (next page)
  Future<void> loadMore() async {
    // Don't load if already loading or no more items
    if (state.isLoading || !state.hasMore) {
      print(
        '[PaginatedOrders] Skipping load: isLoading=${state.isLoading}, hasMore=${state.hasMore}',
      );
      return;
    }

    print('[PaginatedOrders] Loading page ${state.page}...');

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final offset = (state.page - 1) * _pageSize;
      final newOrders = await _repository.getAll(
        filters: {'limit': _pageSize, 'offset': offset},
      );

      print('[PaginatedOrders] Loaded ${newOrders.length} orders');

      // Update state with new orders
      state = state.copyWith(
        orders: [...state.orders, ...newOrders],
        page: state.page + 1,
        hasMore: newOrders.length == _pageSize,
        isLoading: false,
      );

      print(
        '[PaginatedOrders] State updated: ${state.orders.length} total orders, page ${state.page}',
      );
    } catch (e, stackTrace) {
      print('[PaginatedOrders] Error loading orders: $e');
      print(stackTrace);

      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  /// Refresh (reload from first page)
  Future<void> refresh() async {
    if (state.isRefreshing) {
      print('[PaginatedOrders] Already refreshing');
      return;
    }

    print('[PaginatedOrders] Refreshing...');

    state = state.copyWith(isRefreshing: true, clearError: true);

    try {
      final freshOrders = await _repository.getAll(
        filters: {'limit': _pageSize, 'offset': 0},
      );

      print('[PaginatedOrders] Refresh loaded ${freshOrders.length} orders');

      // Reset to first page with fresh data
      state = PaginatedOrdersState(
        orders: freshOrders,
        page: 2, // Next page to load is 2
        hasMore: freshOrders.length == _pageSize,
        isLoading: false,
        isRefreshing: false,
      );

      print('[PaginatedOrders] Refresh complete');
    } catch (e, stackTrace) {
      print('[PaginatedOrders] Error refreshing: $e');
      print(stackTrace);

      state = state.copyWith(isRefreshing: false, error: e.toString());
    }
  }

  /// Clear error
  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Reset to initial state
  void reset() {
    state = const PaginatedOrdersState();
    loadMore();
  }
}

/// Provider for paginated orders
final paginatedOrdersProvider =
    StateNotifierProvider.autoDispose<
      PaginatedOrdersNotifier,
      PaginatedOrdersState
    >((ref) {
      final repository = ref.watch(orderRepositoryProvider);
      return PaginatedOrdersNotifier(repository);
    });

/// Filtered paginated orders
class FilteredPaginatedOrdersNotifier
    extends StateNotifier<PaginatedOrdersState> {
  FilteredPaginatedOrdersNotifier(this._repository, this._filter)
    : super(const PaginatedOrdersState()) {
    loadMore();
  }

  final OrderRepository _repository;
  final String _filter; // e.g., 'active', 'completed', 'pending'
  static const int _pageSize = 20;

  Future<void> loadMore() async {
    if (state.isLoading || !state.hasMore) return;

    state = state.copyWith(isLoading: true, clearError: true);

    try {
      final offset = (state.page - 1) * _pageSize;
      final newOrders = await _repository.getAll(
        filters: {'status': _filter, 'limit': _pageSize, 'offset': offset},
      );

      state = state.copyWith(
        orders: [...state.orders, ...newOrders],
        page: state.page + 1,
        hasMore: newOrders.length == _pageSize,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;

    state = state.copyWith(isRefreshing: true, clearError: true);

    try {
      final freshOrders = await _repository.getAll(
        filters: {'status': _filter, 'limit': _pageSize, 'offset': 0},
      );

      state = PaginatedOrdersState(
        orders: freshOrders,
        page: 2,
        hasMore: freshOrders.length == _pageSize,
        isLoading: false,
        isRefreshing: false,
      );
    } catch (e) {
      state = state.copyWith(isRefreshing: false, error: e.toString());
    }
  }
}

/// Provider for filtered paginated orders
final filteredPaginatedOrdersProvider = StateNotifierProvider.autoDispose
    .family<FilteredPaginatedOrdersNotifier, PaginatedOrdersState, String>((
      ref,
      filter,
    ) {
      final repository = ref.watch(orderRepositoryProvider);
      return FilteredPaginatedOrdersNotifier(repository, filter);
    });

/// Convenience provider for active orders pagination
/// Usage: ref.watch(paginatedActiveOrdersProvider.notifier).loadMore()
final paginatedActiveOrdersProvider = filteredPaginatedOrdersProvider('active');

/// Convenience provider for completed orders pagination
/// Usage: ref.watch(paginatedCompletedOrdersProvider.notifier).loadMore()
final paginatedCompletedOrdersProvider = filteredPaginatedOrdersProvider(
  'completed',
);
