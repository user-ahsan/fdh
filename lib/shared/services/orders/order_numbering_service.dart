import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/settings_service.dart';
import '../../../features/orders/data/db/orders_dao.dart';

class OrderNumberingService {
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;

  // Cache for order number generation
  static String? _cachedNextOrderNumber;
  static DateTime? _cacheTimestamp;
  static const Duration _cacheDuration = Duration(minutes: 5);

  OrderNumberingService(this._ordersDao, this._supabase);

  // Set custom starting number for order sequence
  Future<void> setCustomStartingNumber(int number) async {
    try {
      final currentYear = DateTime.now().year;
      await SettingsService.setOrderStartCounterForYear(
        currentYear,
        number - 1,
      );
    } catch (e) {
      // Log error but don't throw - this is not critical
      print('Failed to set custom starting number: $e');
    }
  }

  // Generate order number with format: YYYY-N (no zero padding), counter resets per year
  Future<String> generateOrderNumber() async {
    try {
      // Check cache first
      final now = DateTime.now();
      if (_cachedNextOrderNumber != null &&
          _cacheTimestamp != null &&
          now.difference(_cacheTimestamp!) < _cacheDuration) {
        return _cachedNextOrderNumber!;
      }

      final currentYear = now.year;
      final start = SettingsService.getOrderStartCounterForYear(currentYear);

      // Get local max more efficiently using a single query (run in background)
      final localMax = await Future.microtask(
        () => _getLocalMaxForYearOptimized(currentYear),
      );

      // For server max, use a more targeted approach - check if we need to sync first (run in background)
      final serverMax = await Future.microtask(
        () => _getServerMaxForYearOptimized(currentYear),
      );

      final base = <int>[
        start - 1,
        localMax,
        serverMax,
      ].reduce((a, b) => a > b ? a : b);
      final next = base + 1;
      final orderNumber = '$currentYear-$next';

      // Cache the result
      _cachedNextOrderNumber = orderNumber;
      _cacheTimestamp = now;

      return orderNumber;
    } catch (e) {
      // Fallback: year-timestamp-last4 to avoid collisions
      final ts = DateTime.now().millisecondsSinceEpoch;
      final year = DateTime.now().year;
      return '$year-${ts % 10000}';
    }
  }

  // Optimized version: Get highest counter for a given year from local DB
  Future<int> _getLocalMaxForYearOptimized(int year) async {
    try {
      // Use a direct query to get the maximum counter value
      final orders = await _ordersDao.getOrdersForYear(year);
      int maxNumber = 0;

      for (final order in orders) {
        final counter = _extractCounter(order.orderNumber, year);
        if (counter != null && counter > maxNumber) {
          maxNumber = counter;
        }
      }

      return maxNumber;
    } catch (e) {
      return 0;
    }
  }

  // Optimized version: Get highest counter for a given year from server
  Future<int> _getServerMaxForYearOptimized(int year) async {
    try {
      // Use a single query with OR condition for better performance
      final response = await _supabase
          .from('orders')
          .select('order_number')
          .or('order_number.like.$year-%,order_number.like.DH-$year-%')
          .order('order_number', ascending: false)
          .limit(10); // Reduced limit for better performance

      int maxNumber = 0;

      for (final row in response) {
        final orderNumber = row['order_number'] as String;
        final counter = _extractCounter(orderNumber, year);
        if (counter != null && counter > maxNumber) {
          maxNumber = counter;
        }
      }

      return maxNumber;
    } catch (e) {
      return 0;
    }
  }

  int? _extractCounter(String orderNumber, int year) {
    // New: ^YYYY-(\d+)$
    final reNew = RegExp('^$year-(\\d+)\$');
    final mNew = reNew.firstMatch(orderNumber);
    if (mNew != null) {
      return int.tryParse(mNew.group(1)!);
    }
    // Old: ^DH-YYYY-(\d+)$ (zero-padded accepted)
    final reOld = RegExp('^DH-$year-(\\d+)\$');
    final mOld = reOld.firstMatch(orderNumber);
    if (mOld != null) {
      return int.tryParse(mOld.group(1)!);
    }
    return null;
  }

  // Validate order number format
  bool isValidOrderNumber(String orderNumber) {
    // Accept both legacy and new formats
    final legacy = RegExp(r'^DH-\d{4}-\d{6}$');
    final modern = RegExp(r'^\d{4}-\d+$');
    return legacy.hasMatch(orderNumber) || modern.hasMatch(orderNumber);
  }

  // Extract year from order number
  int? extractYearFromOrderNumber(String orderNumber) {
    final legacy = RegExp(r'^DH-(\d{4})-\d{6}$');
    final modern = RegExp(r'^(\d{4})-\d+$');
    final m = modern.firstMatch(orderNumber) ?? legacy.firstMatch(orderNumber);
    return m != null ? int.tryParse(m.group(1)!) : null;
  }

  // Extract sequential number from order number
  int? extractSequentialNumber(String orderNumber) {
    final legacy = RegExp(r'^DH-\d{4}-(\d+)$');
    final modern = RegExp(r'^\d{4}-(\d+)$');
    final m = modern.firstMatch(orderNumber) ?? legacy.firstMatch(orderNumber);
    return m != null ? int.tryParse(m.group(1)!) : null;
  }

  // Get order statistics for a given year
  Future<OrderYearStats> getOrderYearStats(int year) async {
    try {
      final prefix = 'DH-$year-';

      // Get local stats
      final localOrders = await _ordersDao.getAllOrders();
      final localYearOrders = localOrders
          .where((order) => order.orderNumber.startsWith(prefix))
          .toList();

      // Get server stats
      final serverResponse = await _supabase
          .from('orders')
          .select('order_number, status, created_at')
          .like('order_number', '$prefix%');

      final serverYearOrders = serverResponse
          .map(
            (data) => {
              'order_number': data['order_number'] as String,
              'status': data['status'] as String,
              'created_at': data['created_at'] as String,
            },
          )
          .toList();

      // Combine and deduplicate
      final allOrders = <Map<String, dynamic>>[];
      final processedNumbers = <String>{};

      // Add local orders
      for (final order in localYearOrders) {
        if (!processedNumbers.contains(order.orderNumber)) {
          allOrders.add({
            'order_number': order.orderNumber,
            'status': order.status,
            'created_at': order.createdAt.toIso8601String(),
            'source': 'local',
          });
          processedNumbers.add(order.orderNumber);
        }
      }

      // Add server orders not in local
      for (final order in serverYearOrders) {
        if (!processedNumbers.contains(order['order_number'])) {
          allOrders.add({...order, 'source': 'server'});
          processedNumbers.add(order['order_number']?.toString() ?? '');
        }
      }

      // Calculate stats
      final totalOrders = allOrders.length;
      final activeOrders = allOrders
          .where((o) => o['status'] == 'active')
          .length;
      final completedOrders = allOrders
          .where((o) => o['status'] == 'completed')
          .length;
      final cancelledOrders = allOrders
          .where((o) => o['status'] == 'cancelled')
          .length;

      return OrderYearStats(
        year: year,
        totalOrders: totalOrders,
        activeOrders: activeOrders,
        completedOrders: completedOrders,
        cancelledOrders: cancelledOrders,
        localOrders: localYearOrders.length,
        serverOrders: serverYearOrders.length,
      );
    } catch (e) {
      return OrderYearStats(
        year: year,
        totalOrders: 0,
        activeOrders: 0,
        completedOrders: 0,
        cancelledOrders: 0,
        localOrders: 0,
        serverOrders: 0,
      );
    }
  }

  // Get next available order number without creating an order
  Future<String> getNextOrderNumber() async {
    return await generateOrderNumber();
  }

  // Reserve an order number (useful for preventing conflicts)
  Future<bool> reserveOrderNumber(String orderNumber) async {
    try {
      // Check if order number already exists locally
      final existingOrder = await _ordersDao.getOrderByNumber(orderNumber);
      if (existingOrder != null) {
        return false;
      }

      // Check if order number exists on server
      final serverResponse = await _supabase
          .from('orders')
          .select('id')
          .eq('order_number', orderNumber)
          .limit(1);

      if (serverResponse.isNotEmpty) {
        return false;
      }

      return true;
    } catch (e) {
      return false;
    }
  }

  // Clear the order number cache (call this after creating an order)
  void clearCache() {
    _cachedNextOrderNumber = null;
    _cacheTimestamp = null;
  }
}

// Order statistics for a year
class OrderYearStats {
  final int year;
  final int totalOrders;
  final int activeOrders;
  final int completedOrders;
  final int cancelledOrders;
  final int localOrders;
  final int serverOrders;

  OrderYearStats({
    required this.year,
    required this.totalOrders,
    required this.activeOrders,
    required this.completedOrders,
    required this.cancelledOrders,
    required this.localOrders,
    required this.serverOrders,
  });

  double get completionRate {
    if (totalOrders == 0) return 0;
    return completedOrders / totalOrders;
  }

  double get cancellationRate {
    if (totalOrders == 0) return 0;
    return cancelledOrders / totalOrders;
  }

  Map<String, dynamic> toJson() {
    return {
      'year': year,
      'totalOrders': totalOrders,
      'activeOrders': activeOrders,
      'completedOrders': completedOrders,
      'cancelledOrders': cancelledOrders,
      'localOrders': localOrders,
      'serverOrders': serverOrders,
      'completionRate': completionRate,
      'cancellationRate': cancellationRate,
    };
  }
}
