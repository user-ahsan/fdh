import 'package:flutter/foundation.dart';

/// Service for automatic timezone detection across all platforms
class TimezoneService {
  static String? _cachedTimezone;

  const TimezoneService._();
  static final TimezoneService instance = TimezoneService._();

  // Static API (keeps current call sites working)
  static String getCurrentTimezone() => instance._getCurrentTimezone();
  static int getTimezoneOffsetHours() => instance._getTimezoneOffsetHours();
  static int getTimezoneOffsetMinutes() => instance._getTimezoneOffsetMinutes();
  static String getTimezoneName() => instance._getTimezoneName();
  static bool isUTC() => instance._isUTC();
  static String getTimezoneDescription() => instance._getTimezoneDescription();
  static void clearCache() => instance._clearCache();
  static Map<String, dynamic> getTimezoneInfo() => instance._getTimezoneInfo();

  // Instance implementations (satisfy lint: class has instance members)
  String _getCurrentTimezone() {
    if (_cachedTimezone != null) {
      return _cachedTimezone!;
    }

    try {
      final now = DateTime.now();
      final timezoneOffset = now.timeZoneOffset;

      String timezoneString;
      if (timezoneOffset.inHours == 0) {
        timezoneString = 'UTC';
      } else {
        final offsetHours = timezoneOffset.inHours;
        final offsetMinutes = timezoneOffset.inMinutes % 60;
        if (offsetMinutes == 0) {
          timezoneString = 'UTC${offsetHours >= 0 ? '+' : ''}$offsetHours';
        } else {
          timezoneString =
              'UTC${offsetHours >= 0 ? '+' : ''}$offsetHours:${offsetMinutes.toString().padLeft(2, '0')}';
        }
      }

      _cachedTimezone = timezoneString;
      return timezoneString;
    } catch (e) {
      _cachedTimezone = 'UTC';
      return 'UTC';
    }
  }

  int _getTimezoneOffsetHours() {
    try {
      final now = DateTime.now();
      return now.timeZoneOffset.inHours;
    } catch (e) {
      return 0;
    }
  }

  int _getTimezoneOffsetMinutes() {
    try {
      final now = DateTime.now();
      return now.timeZoneOffset.inMinutes;
    } catch (e) {
      return 0;
    }
  }

  String _getTimezoneName() {
    try {
      final now = DateTime.now();
      return now.timeZoneName;
    } catch (e) {
      return 'UTC';
    }
  }

  bool _isUTC() => _getTimezoneOffsetHours() == 0;

  String _getTimezoneDescription() {
    final timezone = _getCurrentTimezone();
    final name = _getTimezoneName();
    if (timezone == 'UTC') {
      return 'UTC (Coordinated Universal Time)';
    } else if (name != 'UTC') {
      return '$name ($timezone)';
    } else {
      return timezone;
    }
  }

  void _clearCache() {
    _cachedTimezone = null;
  }

  Map<String, dynamic> _getTimezoneInfo() {
    return {
      'timezone': _getCurrentTimezone(),
      'name': _getTimezoneName(),
      'offsetHours': _getTimezoneOffsetHours(),
      'offsetMinutes': _getTimezoneOffsetMinutes(),
      'description': _getTimezoneDescription(),
      'isUTC': _isUTC(),
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    };
  }
}
