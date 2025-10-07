import 'package:shared_preferences/shared_preferences.dart';

class OrderNumberGenerator {
  static const String _counterKey = 'order_counter_';
  static const String _dateKey = 'last_order_date';
  static const String _shopCode = 'DHH';

  static Future<String> generateNext() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    // Get the last order date
    final lastOrderDate = prefs.getString(_dateKey);
    final lastDate = lastOrderDate != null
        ? DateTime.parse(lastOrderDate)
        : today.subtract(const Duration(days: 1));

    // Reset counter if it's a new day
    if (!_isSameDay(today, lastDate)) {
      await prefs.setString(_dateKey, today.toIso8601String());
      await prefs.setInt(_counterKey, 0);
    }

    // Get and increment counter
    final counter = prefs.getInt(_counterKey) ?? 0;
    final newCounter = counter + 1;
    await prefs.setInt(_counterKey, newCounter);

    // Format: DHH-YYYYMMDD-XXX
    final dateStr =
        '${now.year.toString().padLeft(4, '0')}'
        '${now.month.toString().padLeft(2, '0')}'
        '${now.day.toString().padLeft(2, '0')}';
    final counterStr = newCounter.toString().padLeft(3, '0');

    return '$_shopCode-$dateStr-$counterStr';
  }

  static Future<String> getNext() async {
    return await generateNext();
  }

  static Future<void> resetCounter() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_counterKey);
    await prefs.remove(_dateKey);
  }

  static Future<int> getCurrentCounter() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_counterKey) ?? 0;
  }

  static Future<String?> getLastOrderDate() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_dateKey);
  }

  static bool _isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
        date1.month == date2.month &&
        date1.day == date2.day;
  }

  static String formatOrderNumber({
    required String shopCode,
    required DateTime date,
    required int counter,
  }) {
    final dateStr =
        '${date.year.toString().padLeft(4, '0')}'
        '${date.month.toString().padLeft(2, '0')}'
        '${date.day.toString().padLeft(2, '0')}';
    final counterStr = counter.toString().padLeft(3, '0');

    return '$shopCode-$dateStr-$counterStr';
  }

  static bool isValidOrderNumber(String orderNumber) {
    final regex = RegExp(r'^[A-Z]{3}-\d{8}-\d{3}$');
    return regex.hasMatch(orderNumber);
  }

  static Map<String, dynamic> parseOrderNumber(String orderNumber) {
    if (!isValidOrderNumber(orderNumber)) {
      throw const FormatException('Invalid order number format');
    }

    final parts = orderNumber.split('-');
    final shopCode = parts[0];
    final dateStr = parts[1];
    final counterStr = parts[2];

    final year = int.parse(dateStr.substring(0, 4));
    final month = int.parse(dateStr.substring(4, 6));
    final day = int.parse(dateStr.substring(6, 8));
    final counter = int.parse(counterStr);

    return {
      'shopCode': shopCode,
      'date': DateTime(year, month, day),
      'counter': counter,
    };
  }
}



