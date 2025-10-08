import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'error_handling_service.dart';
import '../../models/garment_type.dart';
import 'connectivity_service.dart';

class SettingsService {
  // Theme settings
  static const String _themeKey = 'theme_mode';
  static const String _timeBasedThemeKey = 'time_based_theme';

  // Sort and display settings
  static const String _defaultSortKey = 'default_sort_order';
  static const String _defaultSortFieldKey = 'default_sort_field';
  static const String _itemsPerPageKey = 'items_per_page';
  static const String _showImagesKey = 'show_images';

  // Garment customization settings
  static const String _garmentTypesKey = 'custom_garment_types';
  static const String _remoteGarmentTypesKey = 'remote_garment_types_cache';
  static const String _builtInsEnabledKey = 'builtins_enabled';
  static const String _defaultGarmentKey = 'default_garment_type';
  static const String _measurementUnitsKey = 'measurement_units';
  static const String _defaultMeasurementsKey = 'default_measurements';

  // Sync settings
  static const String _autoSyncKey = 'auto_sync_enabled';
  static const String _syncIntervalKey = 'sync_interval_minutes';
  static const String _syncOnStartupKey = 'sync_on_startup';

  // Business settings
  static const String _currencyKey = 'currency';
  static const String _businessNameKey = 'business_name';
  static const String _businessLogoKey = 'business_logo';
  static const String _businessNtnKey = 'business_ntn';
  static const String _businessAddressKey = 'business_address';
  static const String _businessPhoneKey = 'business_phone';
  static const String _taxRateKey = 'tax_rate';

  // Date and time settings
  static const String _dateFormatKey = 'date_format';
  static const String _timeFormatKey = 'time_format';

  // Print settings
  static const String _defaultPrintMethodKey = 'default_print_method';
  static const String _printHeaderKey = 'print_header';
  static const String _printFooterKey = 'print_footer';
  static const String _printLogoKey = 'print_logo';
  static const String _pdfHeaderPathKey = 'pdf_header_path';

  // Order numbering settings
  static const String _orderStartCountersKey = 'order_start_counters';

  // Notification settings
  static const String _notificationsEnabledKey = 'notifications_enabled';
  static const String _soundEnabledKey = 'sound_enabled';
  static const String _vibrationEnabledKey = 'vibration_enabled';

  // Language settings
  static const String _languageKey = 'language';

  static SharedPreferences? _prefs;

  static Future<void> initialize() async {
    _prefs = await SharedPreferences.getInstance();
  }

  // =============== Remote sync helpers (Supabase user_settings typed) ===============
  static SupabaseClient get _sp => Supabase.instance.client;
  static bool _pushInFlight = false;
  static bool _suppressRemotePush = false;

  static void suppressRemotePush(bool suppress) {
    _suppressRemotePush = suppress;
  }

  static Future<void> _pushAllToRemote() async {
    try {
      final user = _sp.auth.currentUser;
      if (user == null) return; // not authenticated
      if (_suppressRemotePush) return;
      if (_pushInFlight) return;
      _pushInFlight = true;

      final payload = {
        'theme_mode': themeMode,
        'default_sort_order': defaultSortOrder,
        'default_sort_field': defaultSortField,
        'items_per_page': itemsPerPage,
        // Map extended units to schema values
        'measurement_units': measurementUnits == 'centimeters'
            ? 'cm'
            : measurementUnits,
        // Optional fields (may not exist remotely)
        'auto_sync_enabled': autoSyncEnabled,
        'sync_interval_minutes': syncIntervalMinutes,
        'sync_on_startup': syncOnStartup,
        'notifications_enabled': notificationsEnabled,
        'business_name': businessName,
        'business_logo': businessLogo,
        'tax_rate': taxRate,
        'currency': currency,
        'pdf_header_path': pdfHeaderPath,
      };
      await _upsertUserSettingsRemote(payload);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to upsert user settings: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService._pushAllToRemote',
      );
    } finally {
      _pushInFlight = false;
    }
  }

  // Public sync entrypoint for UI
  static Future<void> syncToRemote() async {
    await _pushAllToRemote();
  }

  // =============== Formatting helpers ==================
  static String formatDate(DateTime date) {
    // Convert to local time if the date is in UTC
    final localDate = date.isUtc ? date.toLocal() : date;
    final y = localDate.year.toString().padLeft(4, '0');
    final m = localDate.month.toString().padLeft(2, '0');
    final d = localDate.day.toString().padLeft(2, '0');
    switch (dateFormat) {
      case 'MM/dd/yyyy':
        return '$m/$d/$y';
      case 'yyyy-MM-dd':
        return '$y-$m-$d';
      case 'dd-MM-yyyy':
        return '$d-$m-$y';
      case 'dd/MM/yyyy':
      default:
        return '$d/$m/$y';
    }
  }

  static String formatTime(DateTime dateTime) {
    // Convert to local time if the datetime is in UTC
    final localTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    int hour = localTime.hour;
    final minute = localTime.minute.toString().padLeft(2, '0');
    if (timeFormat == '12') {
      final suffix = hour >= 12 ? 'PM' : 'AM';
      hour = hour % 12;
      if (hour == 0) hour = 12;
      return '$hour:$minute $suffix';
    }
    return '${hour.toString().padLeft(2, '0')}:$minute';
  }

  static String formatDateTime(DateTime dateTime) {
    // Convert to local time if the datetime is in UTC
    final localDateTime = dateTime.isUtc ? dateTime.toLocal() : dateTime;
    return '${formatDate(localDateTime)} ${formatTime(localDateTime)}';
  }

  static String formatCurrency(num amount) {
    final symbol = currencySymbol(currency);
    return '$symbol${amount.toStringAsFixed(2)}';
  }

  static String currencySymbol(String code) {
    switch (code) {
      case 'USD':
        return '  '; // placeholder $ will render as $ anyway, but keep explicit
      case 'EUR':
        return '€';
      case 'GBP':
        return '£';
      case 'INR':
        return '₹';
      case 'PKR':
      default:
        return '₨';
    }
  }

  static Future<void> _upsertUserSettingsRemote(
    Map<String, dynamic> payload,
  ) async {
    final user = _sp.auth.currentUser;
    if (user == null) return;
    final enriched = {
      ...payload,
      'owner': user.id,
      'updated_at': DateTime.now().toIso8601String(),
    };

    // Discover existing columns to avoid unknown column errors.
    // Start with a minimal safe baseline and expand if a row exists.
    Set<String> serverColumns = {'owner', 'updated_at'};
    try {
      final existing = await _sp
          .from('user_settings')
          .select()
          .eq('owner', user.id)
          .limit(1)
          .maybeSingle();
      if (existing != null && existing.isNotEmpty) {
        serverColumns = existing.keys.toSet();
        serverColumns.add('owner');
        serverColumns.add('updated_at');
      }
    } catch (_) {}

    Map<String, dynamic> filtered = {
      for (final entry in enriched.entries)
        if (serverColumns.contains(entry.key)) entry.key: entry.value,
    };
    filtered['owner'] = user.id;
    filtered['updated_at'] = DateTime.now().toIso8601String();

    Future<void> tryDirectUpsertWithBackoff() async {
      // Attempt upsert and on 42703 remove the offending column and retry.
      // Limit retries to avoid infinite loops.
      const int maxRetries = 6;
      int attempt = 0;
      while (true) {
        attempt++;
        try {
          await _sp
              .from('user_settings')
              .upsert(filtered, onConflict: 'owner')
              .select()
              .maybeSingle()
              .timeout(const Duration(seconds: 4));
          return; // success
        } on PostgrestException catch (e) {
          if (e.code == '42703') {
            final msg = e.message;
            final match = RegExp(
              r"column\s+user_settings\.(\w+)\s+does not exist",
            ).firstMatch(msg);
            final missing = match != null ? match.group(1) : null;
            if (missing != null && filtered.containsKey(missing)) {
              filtered.remove(missing);
              if (attempt < maxRetries) {
                continue; // retry without the missing column
              }
            }
          }
          rethrow; // non-recoverable
        }
      }
    }

    try {
      await tryDirectUpsertWithBackoff();
      return;
    } catch (_) {
      // Fallback to RPCs (if present in the backend), without causing crashes if absent
      try {
        await _sp
            .rpc('upsert_settings', params: {'payload': filtered})
            .timeout(const Duration(seconds: 4));
        return;
      } catch (_) {
        try {
          await _sp
              .rpc('upsert_user_settings', params: {'payload': filtered})
              .timeout(const Duration(seconds: 4));
          return;
        } catch (_) {}
      }
    }
  }

  // === Diagnostics ===
  static Future<Map<String, bool>> probeBusinessProfileSupport() async {
    final user = _sp.auth.currentUser;
    if (user == null) return {};
    try {
      final row = await _sp
          .from('user_settings')
          .select()
          .eq('owner', user.id)
          .order('updated_at', ascending: false)
          .limit(1)
          .maybeSingle();
      final keys = row?.keys.toSet() ?? <String>{};
      return {
        'business_name': keys.contains('business_name'),
        'business_address': keys.contains('business_address'),
        'business_phone': keys.contains('business_phone'),
        'business_logo': keys.contains('business_logo'),
        'business_ntn': keys.contains('business_ntn'),
        'tax_rate': keys.contains('tax_rate'),
        'currency': keys.contains('currency'),
      };
    } catch (_) {
      return {};
    }
  }

  // Theme settings
  static String get themeMode => _prefs?.getString(_themeKey) ?? 'system';
  static Future<void> setThemeMode(String mode) async {
    await _prefs?.setString(_themeKey, mode);
    ErrorHandlingService.logUserAction(
      'Set theme mode',
      context: 'SettingsService',
      metadata: {'theme_mode': mode},
    );
    await _pushAllToRemote();
  }

  static bool get timeBasedTheme =>
      _prefs?.getBool(_timeBasedThemeKey) ?? false;
  static Future<void> setTimeBasedTheme(bool enabled) async {
    await _prefs?.setBool(_timeBasedThemeKey, enabled);
  }

  // Sort and display settings
  static String get defaultSortOrder =>
      _prefs?.getString(_defaultSortKey) ?? 'desc';
  static Future<void> setDefaultSortOrder(String order) async {
    await _prefs?.setString(_defaultSortKey, order);
    ErrorHandlingService.logUserAction(
      'Set default sort order',
      context: 'SettingsService',
      metadata: {'default_sort_order': order},
    );
    await _pushAllToRemote();
  }

  static String get defaultSortField =>
      _prefs?.getString(_defaultSortFieldKey) ?? 'created_at';
  static Future<void> setDefaultSortField(String field) async {
    await _prefs?.setString(_defaultSortFieldKey, field);
    await _pushAllToRemote();
  }

  static int get itemsPerPage => _prefs?.getInt(_itemsPerPageKey) ?? 20;
  static Future<void> setItemsPerPage(int count) async {
    await _prefs?.setInt(_itemsPerPageKey, count);
    ErrorHandlingService.logUserAction(
      'Set items per page',
      context: 'SettingsService',
      metadata: {'items_per_page': count},
    );
    await _pushAllToRemote();
  }

  static bool get showImages => _prefs?.getBool(_showImagesKey) ?? true;
  static Future<void> setShowImages(bool show) async {
    await _prefs?.setBool(_showImagesKey, show);
  }

  // Garment type settings
  static bool get builtInsEnabled =>
      _prefs?.getBool(_builtInsEnabledKey) ?? true;
  static Future<void> setBuiltInsEnabled(bool enabled) async {
    await _prefs?.setBool(_builtInsEnabledKey, enabled);
  }

  static List<GarmentType> get cachedRemoteGarmentTypes {
    final jsonString = _prefs?.getString(_remoteGarmentTypesKey);
    if (jsonString == null) return [];
    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => GarmentType.fromJson(json)).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> setCachedRemoteGarmentTypes(
    List<GarmentType> types,
  ) async {
    final sorted = List<GarmentType>.from(types)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final jsonString = jsonEncode(sorted.map((t) => t.toJson()).toList());
    await _prefs?.setString(_remoteGarmentTypesKey, jsonString);
  }

  static Future<void> clearCachedRemoteGarmentTypes() async {
    await _prefs?.remove(_remoteGarmentTypesKey);
  }

  static List<GarmentType> get customGarmentTypes {
    final jsonString = _prefs?.getString(_garmentTypesKey);
    if (jsonString == null) return [];

    try {
      final List<dynamic> jsonList = jsonDecode(jsonString);
      return jsonList.map((json) => GarmentType.fromJson(json)).toList();
    } catch (e) {
      return [];
    }
  }

  static Future<void> setCustomGarmentTypes(List<GarmentType> types) async {
    final jsonString = jsonEncode(types.map((type) => type.toJson()).toList());
    await _prefs?.setString(_garmentTypesKey, jsonString);
  }

  static GarmentType get defaultGarmentType {
    final jsonString = _prefs?.getString(_defaultGarmentKey);
    if (jsonString == null) return GarmentType.sherwani;

    try {
      final json = jsonDecode(jsonString);
      final parsed = GarmentType.fromJson(json);
      // Always map to a built-in by name
      return GarmentType.fromString(parsed.name);
    } catch (e) {
      return GarmentType.sherwani;
    }
  }

  static Future<void> setDefaultGarmentType(GarmentType type) async {
    // Persist only built-in representation
    final builtIn = GarmentType.fromString(type.name);
    final jsonString = jsonEncode(builtIn.toJson());
    await _prefs?.setString(_defaultGarmentKey, jsonString);
  }

  // Garment categories removed - simplified to just garment types

  static String get measurementUnits =>
      _prefs?.getString(_measurementUnitsKey) ?? 'inches';
  static Future<void> setMeasurementUnits(String units) async {
    await _prefs?.setString(_measurementUnitsKey, units);
    await _pushAllToRemote();
  }

  static Map<String, String> get defaultMeasurements {
    final jsonString = _prefs?.getString(_defaultMeasurementsKey);
    if (jsonString == null) return {};

    try {
      return Map<String, String>.from(jsonDecode(jsonString));
    } catch (e) {
      return {};
    }
  }

  static Future<void> setDefaultMeasurements(
    Map<String, String> measurements,
  ) async {
    final jsonString = jsonEncode(measurements);
    await _prefs?.setString(_defaultMeasurementsKey, jsonString);
  }

  // Sync settings
  static bool get autoSyncEnabled => _prefs?.getBool(_autoSyncKey) ?? true;
  static Future<void> setAutoSyncEnabled(bool enabled) async {
    await _prefs?.setBool(_autoSyncKey, enabled);
    await _pushAllToRemote();
    // Apply to connectivity
    try {
      ConnectivityService.applySettings();
    } catch (_) {}
  }

  static int get syncIntervalMinutes => _prefs?.getInt(_syncIntervalKey) ?? 30;
  static Future<void> setSyncIntervalMinutes(int minutes) async {
    await _prefs?.setInt(_syncIntervalKey, minutes);
    await _pushAllToRemote();
    // Apply to connectivity
    try {
      ConnectivityService.applySettings();
    } catch (_) {}
  }

  static bool get syncOnStartup => _prefs?.getBool(_syncOnStartupKey) ?? true;
  static Future<void> setSyncOnStartup(bool enabled) async {
    await _prefs?.setBool(_syncOnStartupKey, enabled);
    await _pushAllToRemote();
  }

  // Business settings
  static String get businessName =>
      _prefs?.getString(_businessNameKey) ?? 'DulhaHouse';
  static Future<void> setBusinessName(String name) async {
    await _prefs?.setString(_businessNameKey, name);
    await _pushAllToRemote();
  }

  static String get businessAddress =>
      _prefs?.getString(_businessAddressKey) ?? '';
  static Future<void> setBusinessAddress(String address) async {
    await _prefs?.setString(_businessAddressKey, address);
    await _pushAllToRemote();
  }

  static String get businessPhone => _prefs?.getString(_businessPhoneKey) ?? '';
  static Future<void> setBusinessPhone(String phone) async {
    await _prefs?.setString(_businessPhoneKey, phone);
    await _pushAllToRemote();
  }

  static String get businessLogo => _prefs?.getString(_businessLogoKey) ?? '';
  static Future<void> setBusinessLogo(String logoPath) async {
    await _prefs?.setString(_businessLogoKey, logoPath);
    await _pushAllToRemote();
  }

  static String get businessNtn => _prefs?.getString(_businessNtnKey) ?? '';
  static Future<void> setBusinessNtn(String ntn) async {
    await _prefs?.setString(_businessNtnKey, ntn);
    await _pushAllToRemote();
  }

  static double get taxRate => _prefs?.getDouble(_taxRateKey) ?? 0.0;
  static Future<void> setTaxRate(double rate) async {
    await _prefs?.setDouble(_taxRateKey, rate);
    await _pushAllToRemote();
  }

  static String get currency => _prefs?.getString(_currencyKey) ?? 'PKR';
  static Future<void> setCurrency(String currency) async {
    await _prefs?.setString(_currencyKey, currency);
    await _pushAllToRemote();
  }

  static String get dateFormat =>
      _prefs?.getString(_dateFormatKey) ?? 'dd/MM/yyyy';
  static Future<void> setDateFormat(String format) async {
    await _prefs?.setString(_dateFormatKey, format);
  }

  static String get timeFormat => _prefs?.getString(_timeFormatKey) ?? '24';
  static Future<void> setTimeFormat(String format) async {
    await _prefs?.setString(_timeFormatKey, format);
  }

  // Print settings
  static String get defaultPrintMethod =>
      _prefs?.getString(_defaultPrintMethodKey) ?? 'pdf';
  static Future<void> setDefaultPrintMethod(String method) async {
    await _prefs?.setString(_defaultPrintMethodKey, method);
  }

  static String get printHeader =>
      _prefs?.getString(_printHeaderKey) ?? 'DulhaHouse Order Management';
  static Future<void> setPrintHeader(String header) async {
    await _prefs?.setString(_printHeaderKey, header);
  }

  static String get printFooter =>
      _prefs?.getString(_printFooterKey) ?? 'Thank you for your business!';
  static Future<void> setPrintFooter(String footer) async {
    await _prefs?.setString(_printFooterKey, footer);
  }

  static bool get printLogo => _prefs?.getBool(_printLogoKey) ?? false;
  static Future<void> setPrintLogo(bool enabled) async {
    await _prefs?.setBool(_printLogoKey, enabled);
  }

  static String get pdfHeaderPath => _prefs?.getString(_pdfHeaderPathKey) ?? '';
  static Future<void> setPdfHeaderPath(String path) async {
    await _prefs?.setString(_pdfHeaderPathKey, path);
    await _pushAllToRemote();
  }

  /// Upload PDF header file to Supabase storage
  static Future<String?> uploadPdfHeaderToCloud(String localPath) async {
    try {
      final user = _sp.auth.currentUser;
      if (user == null) return null;

      final file = File(localPath);
      if (!await file.exists()) return null;

      final fileName =
          'pdf_header_${user.id}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final bytes = await file.readAsBytes();

      // Upload to Supabase storage
      final response = await _sp.storage
          .from('user_files')
          .uploadBinary(fileName, bytes);

      if (response.isNotEmpty) {
        // Get the public URL
        final publicUrl = _sp.storage.from('user_files').getPublicUrl(fileName);

        return publicUrl;
      }
      return null;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to upload PDF header: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService.uploadPdfHeaderToCloud',
      );
      return null;
    }
  }

  /// Download PDF header file from Supabase storage
  static Future<String?> downloadPdfHeaderFromCloud(String cloudPath) async {
    try {
      final user = _sp.auth.currentUser;
      if (user == null) return null;

      // Extract filename from URL
      final uri = Uri.parse(cloudPath);
      final fileName = uri.pathSegments.last;

      // Download from Supabase storage
      final bytes = await _sp.storage.from('user_files').download(fileName);

      // Save to local temp directory
      final appDir = Directory.systemTemp;
      final localFileName =
          'header_${DateTime.now().millisecondsSinceEpoch}.pdf';
      final localFile = File('${appDir.path}/$localFileName');

      await localFile.writeAsBytes(bytes);
      return localFile.path;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to download PDF header: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService.downloadPdfHeaderFromCloud',
      );
      return null;
    }
  }

  // Order numbering: per-year starting counters
  static Map<String, int> get orderStartCounters {
    final raw = _prefs?.getString(_orderStartCountersKey);
    if (raw == null) return <String, int>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return decoded.map((k, v) => MapEntry(k, (v as num).toInt()));
      }
      return <String, int>{};
    } catch (_) {
      return <String, int>{};
    }
  }

  static Future<void> setOrderStartCounters(Map<String, int> data) async {
    await _prefs?.setString(_orderStartCountersKey, jsonEncode(data));
  }

  static int getOrderStartCounterForYear(int year) {
    final map = orderStartCounters;
    return map['$year'] ?? 1;
  }

  static Future<void> setOrderStartCounterForYear(int year, int start) async {
    final map = orderStartCounters;
    map['$year'] = start < 1 ? 1 : start;
    await setOrderStartCounters(map);
  }

  // Garment type management
  static Future<void> addCustomGarmentType(GarmentType type) async {
    final currentTypes = customGarmentTypes;
    if (!currentTypes.any((t) => t.name == type.name)) {
      currentTypes.add(type);
      await setCustomGarmentTypes(currentTypes);
    }
  }

  static Future<void> removeCustomGarmentType(String typeName) async {
    final currentTypes = customGarmentTypes;
    currentTypes.removeWhere((t) => t.name == typeName);
    await setCustomGarmentTypes(currentTypes);
  }

  static Future<void> updateCustomGarmentType(
    String oldName,
    GarmentType newType,
  ) async {
    final currentTypes = customGarmentTypes;
    final index = currentTypes.indexWhere((t) => t.name == oldName);
    if (index != -1) {
      currentTypes[index] = newType;
      await setCustomGarmentTypes(currentTypes);
    }
  }

  // Get all available garment types (built-in only)
  static List<GarmentType> getAllGarmentTypes() {
    return List<GarmentType>.from(GarmentType.builtInValues)
      ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  }

  // Get only active garment types (built-in only)
  static List<GarmentType> getActiveGarmentTypes() {
    return getAllGarmentTypes().where((type) => type.isActive).toList();
  }

  // Helper methods - garment categories removed

  // Reset all settings to default
  static Future<void> resetToDefaults() async {
    await _prefs?.clear();
  }

  // Export settings
  static Map<String, dynamic> exportSettings() {
    return {
      'themeMode': themeMode,
      'timeBasedTheme': timeBasedTheme,
      'defaultSortOrder': defaultSortOrder,
      'defaultSortField': defaultSortField,
      'itemsPerPage': itemsPerPage,
      'showImages': showImages,
      'customGarmentTypes': customGarmentTypes.map((t) => t.toJson()).toList(),
      'measurementUnits': measurementUnits,
      'defaultMeasurements': defaultMeasurements,
      'defaultGarmentType': defaultGarmentType.toJson(),
      'autoSyncEnabled': autoSyncEnabled,
      'syncIntervalMinutes': syncIntervalMinutes,
      'syncOnStartup': syncOnStartup,
      'businessName': businessName,
      'businessLogo': businessLogo,
      'businessNtn': businessNtn,
      'businessAddress': businessAddress,
      'businessPhone': businessPhone,
      'taxRate': taxRate,
      'currency': currency,
      'dateFormat': dateFormat,
      'timeFormat': timeFormat,
      'defaultPrintMethod': defaultPrintMethod,
      'printHeader': printHeader,
      'printFooter': printFooter,
      'printLogo': printLogo,
      'orderStartCounters': orderStartCounters,
    };
  }

  // Import settings
  static Future<void> importSettings(Map<String, dynamic> settings) async {
    // Theme settings
    if (settings.containsKey('themeMode')) {
      await setThemeMode(settings['themeMode']);
    }
    if (settings.containsKey('timeBasedTheme')) {
      await setTimeBasedTheme(settings['timeBasedTheme']);
    }

    // Display settings
    if (settings.containsKey('defaultSortOrder')) {
      await setDefaultSortOrder(settings['defaultSortOrder']);
    }
    if (settings.containsKey('defaultSortField')) {
      await setDefaultSortField(settings['defaultSortField']);
    }
    if (settings.containsKey('itemsPerPage')) {
      await setItemsPerPage(settings['itemsPerPage']);
    }
    if (settings.containsKey('showImages')) {
      await setShowImages(settings['showImages']);
    }

    // Garment settings
    if (settings.containsKey('customGarmentTypes')) {
      final types = (settings['customGarmentTypes'] as List)
          .map((json) => GarmentType.fromJson(json))
          .toList();
      await setCustomGarmentTypes(types);
    }
    if (settings.containsKey('measurementUnits')) {
      await setMeasurementUnits(settings['measurementUnits']);
    }
    if (settings.containsKey('defaultMeasurements')) {
      await setDefaultMeasurements(
        Map<String, String>.from(settings['defaultMeasurements']),
      );
    }
    if (settings.containsKey('defaultGarmentType')) {
      await setDefaultGarmentType(
        GarmentType.fromJson(settings['defaultGarmentType']),
      );
    }

    // Sync settings
    if (settings.containsKey('autoSyncEnabled')) {
      await setAutoSyncEnabled(settings['autoSyncEnabled']);
    }
    if (settings.containsKey('syncIntervalMinutes')) {
      await setSyncIntervalMinutes(settings['syncIntervalMinutes']);
    }
    if (settings.containsKey('syncOnStartup')) {
      await setSyncOnStartup(settings['syncOnStartup']);
    }

    // Business settings
    if (settings.containsKey('businessName')) {
      await setBusinessName(settings['businessName']);
    }
    if (settings.containsKey('businessLogo')) {
      await setBusinessLogo(settings['businessLogo']);
    }
    if (settings.containsKey('businessNtn')) {
      await setBusinessNtn(settings['businessNtn']);
    }
    if (settings.containsKey('businessAddress')) {
      await setBusinessAddress(settings['businessAddress']);
    }
    if (settings.containsKey('businessPhone')) {
      await setBusinessPhone(settings['businessPhone']);
    }
    if (settings.containsKey('taxRate')) {
      await setTaxRate(settings['taxRate']);
    }
    if (settings.containsKey('currency')) {
      await setCurrency(settings['currency']);
    }

    // Date and time settings
    if (settings.containsKey('dateFormat')) {
      await setDateFormat(settings['dateFormat']);
    }
    if (settings.containsKey('timeFormat')) {
      await setTimeFormat(settings['timeFormat']);
    }

    // Print settings
    if (settings.containsKey('defaultPrintMethod')) {
      await setDefaultPrintMethod(settings['defaultPrintMethod']);
    }
    if (settings.containsKey('printHeader')) {
      await setPrintHeader(settings['printHeader']);
    }
    if (settings.containsKey('printFooter')) {
      await setPrintFooter(settings['printFooter']);
    }
    if (settings.containsKey('printLogo')) {
      await setPrintLogo(settings['printLogo']);
    }
    if (settings.containsKey('orderStartCounters')) {
      final raw = settings['orderStartCounters'];
      if (raw is Map) {
        final map = raw.map(
          (k, v) => MapEntry(k.toString(), (v as num).toInt()),
        );
        await setOrderStartCounters(Map<String, int>.from(map));
      }
    }
  }

  // Notification settings getters and setters
  static bool get notificationsEnabled {
    return _prefs?.getBool(_notificationsEnabledKey) ?? true;
  }

  static Future<void> setNotificationsEnabled(bool enabled) async {
    await _prefs?.setBool(_notificationsEnabledKey, enabled);
  }

  static bool get soundEnabled {
    return _prefs?.getBool(_soundEnabledKey) ?? true;
  }

  static Future<void> setSoundEnabled(bool enabled) async {
    await _prefs?.setBool(_soundEnabledKey, enabled);
  }

  static bool get vibrationEnabled {
    return _prefs?.getBool(_vibrationEnabledKey) ?? true;
  }

  static Future<void> setVibrationEnabled(bool enabled) async {
    await _prefs?.setBool(_vibrationEnabledKey, enabled);
  }

  // Language settings getters and setters
  static String get language {
    return _prefs?.getString(_languageKey) ?? 'en';
  }

  static Future<void> setLanguage(String language) async {
    await _prefs?.setString(_languageKey, language);
  }
}
