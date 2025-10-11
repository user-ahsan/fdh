import 'dart:async';
import 'dart:collection';
import 'package:shared_preferences/shared_preferences.dart';

/// Service for caching frequently accessed data to reduce database calls
/// and minimize RLS policy overhead
class CacheService {
  static CacheService? _instance;
  static const Duration _defaultExpiration = Duration(minutes: 5);

  final Map<String, _CacheEntry> _memoryCache = {};
  Timer? _cleanupTimer;

  // Persistent cache for non-sensitive data only
  static const String _persistentOrdersKey = 'cached_orders_summary';
  static const String _persistentUserSettingsKey = 'cached_user_settings';

  /// Security: Only cache non-sensitive data in persistent storage
  /// Sensitive data should use memory cache only with short expiration

  CacheService._internal() {
    _startCleanupTimer();
  }

  static CacheService get instance {
    _instance ??= CacheService._internal();
    return _instance!;
  }

  void _startCleanupTimer() {
    // Clean up expired entries every minute
    _cleanupTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _cleanupExpiredEntries();
    });
  }

  void _cleanupExpiredEntries() {
    final now = DateTime.now();
    _memoryCache.removeWhere((key, entry) => entry.isExpired(now));
  }

  /// Get cached data with automatic expiration
  T? get<T>(String key) {
    final entry = _memoryCache[key];
    if (entry == null || entry.isExpired(DateTime.now())) {
      _memoryCache.remove(key);
      return null;
    }
    return entry.value as T?;
  }

  /// Set cached data with expiration time
  void set<T>(String key, T value, {Duration? expiration}) {
    final expiry = expiration ?? _defaultExpiration;
    _memoryCache[key] = _CacheEntry(
      value: value,
      expiresAt: DateTime.now().add(expiry),
    );
  }

  /// Set cached data with custom expiration
  /// WARNING: Do not use for sensitive data - use memory cache only
  void setWithExpiration(String key, dynamic value, DateTime expiresAt) {
    _memoryCache[key] = _CacheEntry(value: value, expiresAt: expiresAt);
  }

  /// Set sensitive data in memory cache only (not persistent)
  /// This ensures sensitive data is not stored unencrypted on disk
  void setSensitive(String key, dynamic value, {Duration? expiration}) {
    final expiry = expiration ?? const Duration(minutes: 1); // Short expiration for sensitive data
    _memoryCache[key] = _CacheEntry(
      value: value,
      expiresAt: DateTime.now().add(expiry),
    );
  }

  /// Clear specific cache entry
  void clear(String key) {
    _memoryCache.remove(key);
  }

  /// Clear all cache entries
  void clearAll() {
    _memoryCache.clear();
  }

  /// Check if cache has valid entry
  bool has(String key) {
    final entry = _memoryCache[key];
    return entry != null && !entry.isExpired(DateTime.now());
  }

  /// Get or set pattern for lazy loading
  Future<T> getOrSet<T>(
    String key,
    Future<T> Function() fetcher, {
    Duration? expiration,
  }) async {
    final cached = get<T>(key);
    if (cached != null) {
      return cached;
    }

    final value = await fetcher();
    set(key, value, expiration: expiration);
    return value;
  }

  /// Batch operations for multiple keys
  Future<Map<String, T>> getOrSetMultiple<T>(
    Map<String, Future<T> Function()> fetchers, {
    Duration? expiration,
  }) async {
    final results = <String, T>{};
    final keysToFetch = <String>[];

    // Check cache first
    for (final key in fetchers.keys) {
      final cached = get<T>(key);
      if (cached != null) {
        results[key] = cached;
      } else {
        keysToFetch.add(key);
      }
    }

    // Fetch missing data
    if (keysToFetch.isNotEmpty) {
      final futures = keysToFetch.map((key) => fetchers[key]!()).toList();
      final values = await Future.wait(futures);

      for (int i = 0; i < keysToFetch.length; i++) {
        final key = keysToFetch[i];
        final value = values[i];
        results[key] = value;
        set(key, value, expiration: expiration);
      }
    }

    return results;
  }

  /// Dispose of the cache service
  void dispose() {
    _cleanupTimer?.cancel();
    _memoryCache.clear();
  }
}

class _CacheEntry {
  final dynamic value;
  final DateTime expiresAt;

  _CacheEntry({required this.value, required this.expiresAt});

  bool isExpired(DateTime now) => now.isAfter(expiresAt);
}
