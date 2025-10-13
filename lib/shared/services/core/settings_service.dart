import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'error_handling_service.dart';
import 'performance_logger.dart';
import '../../models/garment_type.dart';
import 'connectivity_service.dart';
import '../printing/header_integrity_service.dart';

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
  static const String _businessAddressKey = 'business_address';
  static const String _businessPhoneKey = 'business_phone';

  // Date and time settings
  static const String _dateFormatKey = 'date_format';
  static const String _timeFormatKey = 'time_format';

  // Print settings
  static const String _printHeaderKey = 'print_header';
  static const String _printLogoKey =
      'print_logo'; // Kept for backward compatibility
  static const String _jobSheetLogoKey =
      'job_sheet_logo'; // New setting for job sheet logos
  static const String _jobSheetLogoSizeKey = 'job_sheet_logo_size';
  static const String _pdfHeaderPathKey = 'pdf_header_path';

  // Watermark settings
  static const String _receiptWatermarkEnabledKey = 'receipt_watermark_enabled';
  static const String _receiptWatermarkTextKey = 'receipt_watermark_text';
  static const String _receiptWatermarkOpacityKey = 'receipt_watermark_opacity';
  static const String _jobSheetWatermarkEnabledKey =
      'job_sheet_watermark_enabled';
  static const String _jobSheetWatermarkTextKey = 'job_sheet_watermark_text';
  static const String _jobSheetWatermarkOpacityKey =
      'job_sheet_watermark_opacity';

  // Page size settings
  static const String _printPageSizeTypeKey = 'print_page_size_type';
  static const String _printCustomWidthKey = 'print_custom_width';
  static const String _printCustomHeightKey = 'print_custom_height';
  static const String _printCustomUnitKey = 'print_custom_unit';

  // Order numbering settings
  static const String _orderStartCountersKey = 'order_start_counters';

  // Notification settings
  static const String _notificationsEnabledKey = 'notifications_enabled';
  static const String _soundEnabledKey = 'sound_enabled';
  static const String _vibrationEnabledKey = 'vibration_enabled';

  // Language settings
  static const String _languageKey = 'language';

  // Timestamp tracking for smart merge
  static const String _settingsTimestampsKey = '_settings_timestamps';

  static SharedPreferences? _prefs;

  // Settings change notification system
  static final _settingsChangesController =
      StreamController<SettingsChangeEvent>.broadcast();
  static Stream<SettingsChangeEvent> get settingsChanges =>
      _settingsChangesController.stream;

  static Future<void> initialize() async {
    try {
      // Add timeout to prevent blocking on slow SharedPreferences initialization
      _prefs = await SharedPreferences.getInstance().timeout(
        const Duration(milliseconds: 100),
        onTimeout: () {
          // Use delayed initialization - will retry on next access
          print(
            '[SettingsService] SharedPreferences initialization timeout, will retry later',
          );
          throw TimeoutException('SharedPreferences initialization timeout');
        },
      );
    } catch (e) {
      // If timeout or error, schedule retry in background
      print('[SettingsService] Initialization failed: $e, scheduling retry');
      Future.delayed(const Duration(milliseconds: 500), () async {
        try {
          _prefs = await SharedPreferences.getInstance();
          print('[SettingsService] Retry initialization successful');
        } catch (retryError) {
          print('[SettingsService] Retry initialization failed: $retryError');
        }
      });
      // Don't throw - allow app to continue with defaults
    }
  }

  // =============== Timestamp tracking helpers ===============
  static Map<String, String> _getTimestamps() {
    final jsonString = _prefs?.getString(_settingsTimestampsKey);
    if (jsonString == null) return {};
    try {
      final decoded = jsonDecode(jsonString);
      if (decoded is Map<String, dynamic>) {
        return decoded.map((k, v) => MapEntry(k, v.toString()));
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  static Future<void> _updateTimestamp(String key) async {
    final timestamps = _getTimestamps();
    timestamps[key] = DateTime.now().toIso8601String();
    await _prefs?.setString(_settingsTimestampsKey, jsonEncode(timestamps));
  }

  static DateTime? _getTimestamp(String key) {
    final timestamps = _getTimestamps();
    final value = timestamps[key];
    if (value == null) return null;
    try {
      return DateTime.parse(value);
    } catch (_) {
      return null;
    }
  }

  // =============== Remote sync helpers (Supabase user_settings typed) ===============
  static SupabaseClient get _sp => Supabase.instance.client;
  static bool _pushInFlight = false;
  static bool _suppressRemotePush = false;
  static bool _pullInFlight = false;
  static DateTime? _lastPullTime;
  static const Duration _pullCooldown = Duration(minutes: 5);

  static void suppressRemotePush(bool suppress) {
    _suppressRemotePush = suppress;
  }

  static Future<void> _pushAllToRemote() async {
    try {
      final user = _sp.auth.currentUser;
      if (user == null) return;
      if (_suppressRemotePush) return;
      if (_pushInFlight) return;
      _pushInFlight = true;

      final payload = {
        'theme_mode': themeMode,
        'default_sort_order': defaultSortOrder,
        'default_sort_field': defaultSortField,
        'items_per_page': itemsPerPage,
        'measurement_units': measurementUnits == 'centimeters'
            ? 'cm'
            : measurementUnits,
        'auto_sync_enabled': autoSyncEnabled,
        'sync_interval_minutes': syncIntervalMinutes,
        'sync_on_startup': syncOnStartup,
        'notifications_enabled': notificationsEnabled,
        'business_name': businessName,
        'business_address': businessAddress,
        'business_phone': businessPhone,
        'business_logo': businessLogo,
        'print_logo': printLogo,
        'job_sheet_logo': jobSheetLogo,
        'pdf_header_path': pdfHeaderPath,
        'order_start_counters': orderStartCounters,
        'currency': currency,
        'date_format': dateFormat,
        'time_format': timeFormat,
        'print_header': printHeader,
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

  // Public sync entrypoint for UI - offline-first approach
  static Future<void> syncToRemote() async {
    // Always save locally first (offline-first)
    // Remote sync happens in background and doesn't block UI
    await _pushAllToRemote().catchError((e) {
      print(
        '[SettingsService] Remote sync failed, but local changes are saved: $e',
      );
      // Don't throw - local changes are preserved even if remote sync fails
    });
  }

  // Force pull files from remote (useful for debugging or manual sync)
  static Future<void> pullFilesFromRemote() async {
    print('[SettingsService] Force pulling files from remote');
    await pullFromRemote(forceSync: true, skipFileDownloads: false);

    // Ensure UI updates are triggered after file downloads
    if (businessLogo.startsWith('http') || pdfHeaderPath.startsWith('http')) {
      print(
        '[SettingsService] Files still need local caching, but UI should show current state',
      );
    }
  }

  // Retry failed file downloads with exponential backoff
  static Future<void> retryFailedFileDownloads() async {
    print('[SettingsService] Retrying failed file downloads');

    final currentLogo = businessLogo;
    final currentHeader = pdfHeaderPath;

    if (currentLogo.startsWith('http') || currentHeader.startsWith('http')) {
      await pullFilesFromRemote();
    } else {
      print('[SettingsService] No cloud URLs to retry');
    }
  }

  static Future<void> pullFromRemote({
    bool forceSync = false,
    bool skipFileDownloads = false,
  }) async {
    print(
      '[SettingsService] pullFromRemote called (skipFileDownloads: $skipFileDownloads, forceSync: $forceSync)',
    );

    if (_pullInFlight && !forceSync) {
      print('[SettingsService] Settings sync already in progress, skipping');
      PerformanceLogger.logMemoryUsage(
        context: 'Settings sync already in progress',
      );
      return;
    }

    final now = DateTime.now();
    if (!forceSync &&
        _lastPullTime != null &&
        now.difference(_lastPullTime!) < _pullCooldown) {
      PerformanceLogger.logMemoryUsage(
        context: 'Settings sync skipped (cooldown)',
      );
      return;
    }

    try {
      _pullInFlight = true;
      PerformanceLogger.startTiming('Settings.pullFromRemote');
      PerformanceLogger.startTiming('Settings.networkFetch');

      // Always work with local data first (offline-first principle)
      // Remote data enhances local data, doesn't replace it

      final user = _sp.auth.currentUser;
      if (user == null) {
        PerformanceLogger.endTiming(
          'Settings.networkFetch',
          context: 'no user',
        );
        PerformanceLogger.endTiming(
          'Settings.pullFromRemote',
          context: 'no user',
        );
        return;
      }

      final response = await _sp
          .from('user_settings')
          .select()
          .eq('owner', user.id)
          .maybeSingle()
          .timeout(
            const Duration(seconds: 2),
            onTimeout: () {
              PerformanceLogger.logNetworkOperation(
                'Settings fetch',
                const Duration(seconds: 2),
                endpoint: 'user_settings',
              );
              throw TimeoutException('Settings fetch timed out after 2s');
            },
          );

      PerformanceLogger.endTiming('Settings.networkFetch', context: 'success');

      if (response == null) return;

      suppressRemotePush(true);

      final remoteUpdatedAt = response['updated_at'] != null
          ? DateTime.tryParse(response['updated_at'].toString())
          : null;

      Future<void> mergeField<T>(
        String key,
        T? remoteValue,
        T Function() localGetter,
        Future<void> Function(T) localSetter,
      ) async {
        if (remoteValue == null) return;
        final localTimestamp = _getTimestamp(key);
        if (localTimestamp == null ||
            (remoteUpdatedAt != null &&
                remoteUpdatedAt.isAfter(localTimestamp))) {
          await localSetter(remoteValue);
          await _updateTimestamp(key);
        }
      }

      await mergeField<String>(
        'theme_mode',
        response['theme_mode'],
        () => themeMode,
        setThemeMode,
      );
      await mergeField<String>(
        'default_sort_order',
        response['default_sort_order'],
        () => defaultSortOrder,
        setDefaultSortOrder,
      );
      await mergeField<String>(
        'default_sort_field',
        response['default_sort_field'],
        () => defaultSortField,
        setDefaultSortField,
      );
      await mergeField<int>(
        'items_per_page',
        response['items_per_page'],
        () => itemsPerPage,
        setItemsPerPage,
      );
      await mergeField<String>(
        'measurement_units',
        response['measurement_units'],
        () => measurementUnits,
        setMeasurementUnits,
      );
      await mergeField<bool>(
        'auto_sync_enabled',
        response['auto_sync_enabled'],
        () => autoSyncEnabled,
        setAutoSyncEnabled,
      );
      await mergeField<int>(
        'sync_interval_minutes',
        response['sync_interval_minutes'],
        () => syncIntervalMinutes,
        setSyncIntervalMinutes,
      );
      await mergeField<bool>(
        'sync_on_startup',
        response['sync_on_startup'],
        () => syncOnStartup,
        setSyncOnStartup,
      );
      await mergeField<bool>(
        'notifications_enabled',
        response['notifications_enabled'],
        () => notificationsEnabled,
        setNotificationsEnabled,
      );
      await mergeField<String>(
        'business_name',
        response['business_name'],
        () => businessName,
        setBusinessName,
      );
      await mergeField<String>(
        'business_address',
        response['business_address'],
        () => businessAddress,
        setBusinessAddress,
      );
      await mergeField<String>(
        'business_phone',
        response['business_phone'],
        () => businessPhone,
        setBusinessPhone,
      );
      await mergeField<bool>(
        'print_logo',
        response['print_logo'],
        () => printLogo,
        setPrintLogo,
      );
      await mergeField<String>(
        'currency',
        response['currency'],
        () => currency,
        setCurrency,
      );
      await mergeField<String>(
        'date_format',
        response['date_format'],
        () => dateFormat,
        setDateFormat,
      );
      await mergeField<String>(
        'time_format',
        response['time_format'],
        () => timeFormat,
        setTimeFormat,
      );
      await mergeField<String>(
        'print_header',
        response['print_header'],
        () => printHeader,
        setPrintHeader,
      );

      // Enhanced file downloads during pull
      if (!skipFileDownloads) {
        print(
          '[SettingsService] File downloads enabled, checking for files to download',
        );
        final downloadFutures = <Future<void>>[];

        // Handle business logo download
        if (response['business_logo'] != null &&
            response['business_logo'].toString().isNotEmpty) {
          final cloudUrl = response['business_logo'].toString();
          print('[SettingsService] Found business_logo in response: $cloudUrl');

          if (cloudUrl.startsWith('http')) {
            print('[SettingsService] Downloading business logo: $cloudUrl');

            try {
              // Download synchronously to ensure it's available for printing
              final localPath = await downloadBusinessLogoFromCloud(cloudUrl);

              if (localPath != null && localPath != cloudUrl) {
                // Store the LOCAL path, not the cloud URL
                print(
                  '[SettingsService] Updating local storage with downloaded path: $localPath',
                );
                await _prefs?.setString(_businessLogoKey, localPath);
                await _updateTimestamp('business_logo');
                _settingsChangesController.add(
                  SettingsChangeEvent('business_logo', localPath),
                );
                print(
                  '[SettingsService] Business logo downloaded and cached: $localPath',
                );
              } else {
                print(
                  '[SettingsService] Download returned same path or null, keeping cloud URL: $cloudUrl',
                );
                // Keep the cloud URL for future attempts
                await _prefs?.setString(_businessLogoKey, cloudUrl);
                await _updateTimestamp('business_logo');
              }
            } catch (e) {
              print('[SettingsService] Error downloading business logo: $e');
              ErrorHandlingService.handleError(
                'Failed to download business logo: $e',
                exception: e,
                type: ErrorType.sync,
                context: 'SettingsService.pullFromRemote.businessLogoDownload',
              );
              // Keep the cloud URL for retry
              await _prefs?.setString(_businessLogoKey, cloudUrl);
              await _updateTimestamp('business_logo');
            }
          } else {
            // It's already a local path or relative path
            print('[SettingsService] Business logo is local path: $cloudUrl');
            await mergeField(
              'business_logo',
              cloudUrl,
              () => businessLogo,
              (v) async => await _prefs?.setString(_businessLogoKey, v),
            );
          }
        } else {
          print('[SettingsService] No business logo in remote settings');
        }

        // Handle header download
        if (response['pdf_header_path'] != null &&
            response['pdf_header_path'].toString().isNotEmpty) {
          final cloudUrl = response['pdf_header_path'].toString();
          print(
            '[SettingsService] Found pdf_header_path in response: $cloudUrl',
          );

          if (cloudUrl.startsWith('http')) {
            print('[SettingsService] Scheduling header download: $cloudUrl');

            downloadFutures.add(
              downloadHeaderFromCloud(cloudUrl)
                  .then((localPath) async {
                    if (localPath != null && localPath != cloudUrl) {
                      print(
                        '[SettingsService] Updating local storage with downloaded header: $localPath',
                      );
                      await _prefs?.setString(_pdfHeaderPathKey, localPath);
                      await _updateTimestamp('pdf_header_path');
                      _settingsChangesController.add(
                        SettingsChangeEvent('pdf_header_path', localPath),
                      );
                      print(
                        '[SettingsService] Header downloaded and cached: $localPath',
                      );
                    } else {
                      print(
                        '[SettingsService] Header download returned same path or null: $localPath',
                      );
                    }
                  })
                  .catchError((e) {
                    print(
                      '[SettingsService] Error in header download future: $e',
                    );
                    ErrorHandlingService.handleError(
                      'Background header download failed: $e',
                      exception: e,
                      type: ErrorType.network,
                      context:
                          'SettingsService.pullFromRemote.backgroundHeaderDownload',
                    );
                  }),
            );
          } else {
            // It's already a local path or relative path
            print('[SettingsService] Header is local path: $cloudUrl');
            await mergeField(
              'pdf_header_path',
              cloudUrl,
              () => pdfHeaderPath,
              (v) async => await _prefs?.setString(_pdfHeaderPathKey, v),
            );
          }
        } else {
          print('[SettingsService] No header in remote settings');
        }

        // Wait for all downloads to complete
        if (downloadFutures.isNotEmpty) {
          print(
            '[SettingsService] Waiting for ${downloadFutures.length} file downloads to complete',
          );
          await Future.wait(downloadFutures, eagerError: false);
          print('[SettingsService] All file downloads completed');
        } else {
          print('[SettingsService] No files to download from cloud');
        }
      } else {
        print(
          '[SettingsService] File downloads skipped (skipFileDownloads=true)',
        );
      }

      if (response['order_start_counters'] != null) {
        try {
          final countersJson = response['order_start_counters'];
          if (countersJson is Map) {
            final counters = countersJson.map(
              (k, v) => MapEntry(k.toString(), (v as num).toInt()),
            );
            await setOrderStartCounters(Map<String, int>.from(counters));
            await _updateTimestamp('order_start_counters');
          }
        } catch (_) {}
      }

      suppressRemotePush(false);
      _lastPullTime = DateTime.now();
      PerformanceLogger.endTiming(
        'Settings.pullFromRemote',
        context: 'completed',
      );
    } catch (e) {
      final isTimeout = e is TimeoutException;
      PerformanceLogger.endTiming(
        'Settings.pullFromRemote',
        context: isTimeout ? 'timeout' : 'network error',
      );
      if (isTimeout) {
        PerformanceLogger.logMemoryUsage(
          context: 'Settings sync timed out, using cache',
        );
      }
      ErrorHandlingService.handleError(
        'Failed to pull settings from remote: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService.pullFromRemote',
      );
    } finally {
      _pullInFlight = false;
      suppressRemotePush(false);
    }
  }

  // Check if storage buckets exist and provide setup instructions
  static Future<bool> _storageBucketsExist() async {
    try {
      // Try to list objects in public bucket
      await _sp.storage.from('public').list();
      return true;
    } catch (e) {
      print('[SettingsService] Storage bucket check failed: $e');

      // Check if it's a bucket not found error
      if (e.toString().contains('BucketNotFound') ||
          e.toString().contains('not found') ||
          e.toString().contains('404')) {
        ErrorHandlingService.handleError(
          'Storage bucket "public" not found. Please create it in Supabase Dashboard > Storage.',
          type: ErrorType.application,
          context: 'SettingsService._storageBucketsExist',
        );
      }
      return false;
    }
  }

  // Create storage buckets (this would need to be done manually in Supabase Dashboard)
  static String getStorageSetupInstructions() {
    return '''
To set up storage for logos and headers:

1. Go to your Supabase Dashboard
2. Navigate to Storage
3. Click "New bucket"
4. Name: "public"
5. Set to "Public bucket"
6. Run the SQL policies from: docs/12-supabase-security-policies.sql

The policies ensure:
- Only authenticated users can upload files
- Files are organized by user ID
- Public access for viewing
''';
  }

  // Upload business logo to Supabase Storage and return cloud URL
  static Future<String?> uploadBusinessLogoToCloud(String localPath) async {
    try {
      // Check if storage buckets exist
      if (!await _storageBucketsExist()) {
        ErrorHandlingService.handleError(
          'Storage buckets not configured. Please create "public" bucket in Supabase Storage.',
          type: ErrorType.application,
          context: 'SettingsService.uploadBusinessLogoToCloud',
        );
        return null;
      }

      final user = _sp.auth.currentUser;
      if (user == null) return null;

      final file = File(localPath);
      if (!await file.exists()) return null;

      final ext = localPath.split('.').last;
      final userId = user.id;
      final fileName =
          'business_logos/$userId/business_logo_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final bytes = await file.readAsBytes();

      await _sp.storage.from('public').uploadBinary(fileName, bytes);
      final signedUrl = await _sp.storage
          .from('public')
          .createSignedUrl(fileName, 31536000);

      return signedUrl;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to upload business logo: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService.uploadBusinessLogoToCloud',
      );
      return null;
    }
  }

  // Download business logo from cloud URL and cache locally
  static Future<String?> downloadBusinessLogoFromCloud(String cloudUrl) async {
    print(
      '[SettingsService] downloadBusinessLogoFromCloud called with: $cloudUrl',
    );

    try {
      if (!cloudUrl.startsWith('http')) {
        print('[SettingsService] Not a cloud URL, returning as-is: $cloudUrl');
        return cloudUrl;
      }

      // Extract the full storage path from the URL
      // URL format: https://.../storage/v1/object/sign/public/business_logos/userId/filename.png?token=...
      final uri = Uri.parse(cloudUrl);
      final pathSegments = uri.pathSegments;

      // Find 'public' in the path and get everything after it
      String? storagePath;
      for (int i = 0; i < pathSegments.length; i++) {
        if (pathSegments[i] == 'public' && i + 1 < pathSegments.length) {
          storagePath = pathSegments.sublist(i + 1).join('/');
          break;
        }
      }

      if (storagePath == null || storagePath.isEmpty) {
        print(
          '[SettingsService] Could not extract storage path from URL: $cloudUrl',
        );
        return null;
      }

      print('[SettingsService] Extracted storage path: $storagePath');

      // Use just the filename for local storage (last segment)
      final localFileName = pathSegments.last
          .split('?')
          .first; // Remove query params

      // Use app documents directory for persistent storage
      final directory = await getApplicationDocumentsDirectory();
      final localFile = File(path.join(directory.path, localFileName));

      print('[SettingsService] Local file path: ${localFile.path}');

      // Check if already cached locally
      if (await localFile.exists()) {
        print('[SettingsService] Logo already cached at: ${localFile.path}');
        return localFile.path;
      }

      print(
        '[SettingsService] Downloading logo from cloud using path: $storagePath',
      );

      // Download directly from the signed URL using HTTP instead of storage API
      // This avoids bucket access issues with the Supabase client
      print('[SettingsService] Using direct HTTP download from signed URL');
      final response = await http
          .get(Uri.parse(cloudUrl))
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('Failed to download logo: HTTP ${response.statusCode}');
      }

      final bytes = response.bodyBytes;
      print('[SettingsService] Downloaded ${bytes.length} bytes');

      await localFile.writeAsBytes(bytes);
      print('[SettingsService] Logo downloaded to: ${localFile.path}');

      return localFile.path;
    } catch (e) {
      print('[SettingsService] Error in downloadBusinessLogoFromCloud: $e');
      ErrorHandlingService.handleError(
        'Failed to download business logo: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'SettingsService.downloadBusinessLogoFromCloud',
      );
      return null;
    }
  }

  // Download header from cloud URL and cache locally (called during sync only)
  static Future<String?> downloadHeaderFromCloud(String cloudUrl) async {
    print('[SettingsService] downloadHeaderFromCloud called with: $cloudUrl');
    PerformanceLogger.startTiming('SettingsService.downloadHeader');

    try {
      print('[SettingsService] Starting header download: $cloudUrl');

      if (!cloudUrl.startsWith('http')) {
        print('[SettingsService] Not a cloud URL, treating as local path');
        PerformanceLogger.endTiming(
          'SettingsService.downloadHeader',
          context: 'not_cloud_url',
        );
        return cloudUrl;
      }

      // Extract the full storage path from the URL
      // URL format: https://.../storage/v1/object/sign/public/headers/userId/filename.png?token=...
      final uri = Uri.parse(cloudUrl);
      final pathSegments = uri.pathSegments;

      // Find 'public' in the path and get everything after it
      String? storagePath;
      for (int i = 0; i < pathSegments.length; i++) {
        if (pathSegments[i] == 'public' && i + 1 < pathSegments.length) {
          storagePath = pathSegments.sublist(i + 1).join('/');
          break;
        }
      }

      if (storagePath == null || storagePath.isEmpty) {
        print(
          '[SettingsService] Could not extract storage path from URL: $cloudUrl',
        );
        PerformanceLogger.endTiming(
          'SettingsService.downloadHeader',
          context: 'invalid_url',
        );
        return null;
      }

      print('[SettingsService] Extracted storage path: $storagePath');

      // Use just the filename for local storage (last segment)
      final localFileName = pathSegments.last
          .split('?')
          .first; // Remove query params

      final appDir = await getApplicationDocumentsDirectory();
      final localFile = File(path.join(appDir.path, localFileName));
      print('[SettingsService] Local file path: ${localFile.path}');

      if (await localFile.exists()) {
        print('[SettingsService] File already cached locally');

        if (await validateHeader(localFile.path)) {
          print('[SettingsService] Cached file is valid, using it');
          PerformanceLogger.endTiming(
            'SettingsService.downloadHeader',
            context: 'cache_hit',
          );
          return localFile.path;
        } else {
          print('[SettingsService] Cached file is corrupted, re-downloading');
          await localFile.delete();
        }
      }

      print(
        '[SettingsService] Downloading from Supabase Storage using path: $storagePath',
      );

      // Download directly from the signed URL using HTTP instead of storage API
      // This avoids bucket access issues with the Supabase client
      print('[SettingsService] Using direct HTTP download from signed URL');
      final response = await http
          .get(Uri.parse(cloudUrl))
          .timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to download header: HTTP ${response.statusCode}',
        );
      }

      final bytes = response.bodyBytes;
      print(
        '[SettingsService] Downloaded ${(bytes.length / 1024).toStringAsFixed(2)} KB',
      );

      await localFile.writeAsBytes(bytes);
      print('[SettingsService] Saved to: ${localFile.path}');

      if (!await validateHeader(localFile.path)) {
        print('[SettingsService] Downloaded file failed validation');
        await localFile.delete();

        PerformanceLogger.endTiming(
          'SettingsService.downloadPdfHeader',
          context: 'invalid',
        );

        ErrorHandlingService.handleError(
          'Downloaded header failed validation',
          type: ErrorType.validation,
          context: 'SettingsService.downloadHeaderFromCloud',
        );
        return null;
      }

      await HeaderIntegrityService.createBackup(localFile.path);
      print('[SettingsService] Backup created for downloaded file');

      // No PDF conversion needed - direct image upload only

      PerformanceLogger.endTiming(
        'SettingsService.downloadHeader',
        context: 'success',
      );

      ErrorHandlingService.logUserAction(
        'Header downloaded',
        context: 'SettingsService',
        metadata: {
          'file_size_kb': bytes.length ~/ 1024,
          'extension': path.extension(localFile.path),
        },
      );

      print('[SettingsService] Header download completed successfully');
      return localFile.path;
    } catch (e, stackTrace) {
      print('[SettingsService] Download error: $e');

      PerformanceLogger.endTiming(
        'SettingsService.downloadHeader',
        context: 'error',
      );

      ErrorHandlingService.handleError(
        'Failed to download header: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.sync,
        context: 'SettingsService.downloadHeaderFromCloud',
      );
      return null;
    }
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
        'print_logo': keys.contains('print_logo'),
        'job_sheet_logo': keys.contains('job_sheet_logo'),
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
    await _updateTimestamp('business_name');
    await _pushAllToRemote();
  }

  static String get businessAddress =>
      _prefs?.getString(_businessAddressKey) ?? '';
  static Future<void> setBusinessAddress(String address) async {
    await _prefs?.setString(_businessAddressKey, address);
    await _updateTimestamp('business_address');
    await _pushAllToRemote();
  }

  static String get businessPhone => _prefs?.getString(_businessPhoneKey) ?? '';
  static Future<void> setBusinessPhone(String phone) async {
    await _prefs?.setString(_businessPhoneKey, phone);
    await _updateTimestamp('business_phone');
    await _pushAllToRemote();
  }

  static String get businessLogo => _prefs?.getString(_businessLogoKey) ?? '';
  static Future<void> setBusinessLogo(String logoPath) async {
    await _prefs?.setString(_businessLogoKey, logoPath);
    await _updateTimestamp('business_logo');
    _settingsChangesController.add(
      SettingsChangeEvent('business_logo', logoPath),
    );
    await _pushAllToRemote();
  }

  static String get currency => _prefs?.getString(_currencyKey) ?? 'PKR';
  static Future<void> setCurrency(String currency) async {
    await _prefs?.setString(_currencyKey, currency);
    await _updateTimestamp('currency');
    await _pushAllToRemote();
  }

  static String get dateFormat =>
      _prefs?.getString(_dateFormatKey) ?? 'dd/MM/yyyy';
  static Future<void> setDateFormat(String format) async {
    await _prefs?.setString(_dateFormatKey, format);
    await _updateTimestamp('date_format');
    await _pushAllToRemote();
  }

  static String get timeFormat => _prefs?.getString(_timeFormatKey) ?? '24';
  static Future<void> setTimeFormat(String format) async {
    await _prefs?.setString(_timeFormatKey, format);
    await _updateTimestamp('time_format');
    await _pushAllToRemote();
  }

  // Print settings
  static String get printHeader =>
      _prefs?.getString(_printHeaderKey) ?? 'DulhaHouse Order Management';
  static Future<void> setPrintHeader(String header) async {
    await _prefs?.setString(_printHeaderKey, header);
    await _updateTimestamp('print_header');
    await _pushAllToRemote();
  }

  static bool get printLogo => _prefs?.getBool(_printLogoKey) ?? false;
  static Future<void> setPrintLogo(bool enabled) async {
    await _prefs?.setBool(_printLogoKey, enabled);
    await _updateTimestamp('print_logo');
    await _pushAllToRemote();
  }

  static bool get jobSheetLogo => _prefs?.getBool(_jobSheetLogoKey) ?? true;
  static Future<void> setJobSheetLogo(bool enabled) async {
    await _prefs?.setBool(_jobSheetLogoKey, enabled);
    await _updateTimestamp('job_sheet_logo');
    await _pushAllToRemote();
  }

  static double get jobSheetLogoSize =>
      _prefs?.getDouble(_jobSheetLogoSizeKey) ?? 100.0;
  static Future<void> setJobSheetLogoSize(double size) async {
    final clampedSize = size.clamp(50.0, 200.0);
    await _prefs?.setDouble(_jobSheetLogoSizeKey, clampedSize);
    await _updateTimestamp('job_sheet_logo_size');
  }

  static String get pdfHeaderPath => _prefs?.getString(_pdfHeaderPathKey) ?? '';
  static Future<void> setPdfHeaderPath(String path) async {
    await _prefs?.setString(_pdfHeaderPathKey, path);
    await _updateTimestamp('pdf_header_path');
    _settingsChangesController.add(
      SettingsChangeEvent('pdf_header_path', path),
    );

    // No PDF conversion needed - direct image upload only

    await _pushAllToRemote();
  }

  static Future<String?> getHeaderImagePath() async {
    try {
      final headerPath = pdfHeaderPath;
      if (headerPath.isEmpty) return null;

      // Only return direct image paths - no PDF conversion needed
      return headerPath;
    } catch (e) {
      return null;
    }
  }

  // Watermark settings - Receipt
  static bool get receiptWatermarkEnabled =>
      _prefs?.getBool(_receiptWatermarkEnabledKey) ?? false;
  static Future<void> setReceiptWatermarkEnabled(bool enabled) async {
    await _prefs?.setBool(_receiptWatermarkEnabledKey, enabled);
    await _updateTimestamp('receipt_watermark_enabled');
    // Local-only setting - no remote sync
  }

  static String get receiptWatermarkText =>
      _prefs?.getString(_receiptWatermarkTextKey) ?? '';
  static Future<void> setReceiptWatermarkText(String text) async {
    await _prefs?.setString(_receiptWatermarkTextKey, text);
    await _updateTimestamp('receipt_watermark_text');
    // Local-only setting - no remote sync
  }

  static double get receiptWatermarkOpacity =>
      _prefs?.getDouble(_receiptWatermarkOpacityKey) ?? 0.05;
  static Future<void> setReceiptWatermarkOpacity(double opacity) async {
    await _prefs?.setDouble(
      _receiptWatermarkOpacityKey,
      opacity.clamp(0.01, 1.0),
    );
    await _updateTimestamp('receipt_watermark_opacity');
    // Local-only setting - no remote sync
  }

  // Watermark settings - Job Sheet
  static bool get jobSheetWatermarkEnabled =>
      _prefs?.getBool(_jobSheetWatermarkEnabledKey) ?? false;
  static Future<void> setJobSheetWatermarkEnabled(bool enabled) async {
    await _prefs?.setBool(_jobSheetWatermarkEnabledKey, enabled);
    await _updateTimestamp('job_sheet_watermark_enabled');
    // Local-only setting - no remote sync
  }

  static String get jobSheetWatermarkText =>
      _prefs?.getString(_jobSheetWatermarkTextKey) ?? '';
  static Future<void> setJobSheetWatermarkText(String text) async {
    await _prefs?.setString(_jobSheetWatermarkTextKey, text);
    await _updateTimestamp('job_sheet_watermark_text');
    // Local-only setting - no remote sync
  }

  static double get jobSheetWatermarkOpacity =>
      _prefs?.getDouble(_jobSheetWatermarkOpacityKey) ?? 0.05;
  static Future<void> setJobSheetWatermarkOpacity(double opacity) async {
    await _prefs?.setDouble(
      _jobSheetWatermarkOpacityKey,
      opacity.clamp(0.01, 1.0),
    );
    await _updateTimestamp('job_sheet_watermark_opacity');
    // Local-only setting - no remote sync
  }

  // Page size settings
  static String get printPageSizeType =>
      _prefs?.getString(_printPageSizeTypeKey) ?? 'a5';
  static Future<void> setPrintPageSizeType(String type) async {
    await _prefs?.setString(_printPageSizeTypeKey, type);
    await _updateTimestamp('print_page_size_type');
    // Local-only setting - no remote sync
  }

  static double get printCustomWidth =>
      _prefs?.getDouble(_printCustomWidthKey) ?? 5.83;
  static Future<void> setPrintCustomWidth(double width) async {
    await _prefs?.setDouble(_printCustomWidthKey, width);
    await _updateTimestamp('print_custom_width');
    // Local-only setting - no remote sync
  }

  static double get printCustomHeight =>
      _prefs?.getDouble(_printCustomHeightKey) ?? 8.27;
  static Future<void> setPrintCustomHeight(double height) async {
    await _prefs?.setDouble(_printCustomHeightKey, height);
    await _updateTimestamp('print_custom_height');
    // Local-only setting - no remote sync
  }

  static String get printCustomUnit =>
      _prefs?.getString(_printCustomUnitKey) ?? 'inches';
  static Future<void> setPrintCustomUnit(String unit) async {
    await _prefs?.setString(_printCustomUnitKey, unit);
    await _updateTimestamp('print_custom_unit');
    // Local-only setting - no remote sync
  }

  static Future<bool> validateHeader(String headerPath) async {
    try {
      final file = File(headerPath);
      if (!await file.exists()) return false;

      final stat = await file.stat();
      if (stat.size == 0) return false;

      final ext = path.extension(headerPath).toLowerCase();
      if (!['.png', '.jpg', '.jpeg', '.svg'].contains(ext)) {
        return false;
      }

      return await HeaderIntegrityService.validateHeaderIntegrity(headerPath);
    } catch (e) {
      return false;
    }
  }

  static Future<void> regenerateHeaderImage() async {
    try {
      final headerPath = pdfHeaderPath;
      if (headerPath.isEmpty) {
        return;
      }

      ErrorHandlingService.logUserAction(
        'Regenerating header image',
        context: 'SettingsService.regenerateHeaderImage',
      );

      // No regeneration needed for direct image uploads
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to regenerate header image: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        type: ErrorType.file,
        context: 'SettingsService.regenerateHeaderImage',
      );
    }
  }

  /// Upload header file to Supabase storage (background, non-blocking)
  static Future<String?> uploadHeaderToCloud(String localPath) async {
    PerformanceLogger.startTiming('SettingsService.uploadHeader');

    try {
      print('[SettingsService] Starting header upload: $localPath');

      // Check if storage buckets exist
      if (!await _storageBucketsExist()) {
        ErrorHandlingService.handleError(
          'Storage buckets not configured. Please create "public" bucket in Supabase Storage.',
          type: ErrorType.application,
          context: 'SettingsService.uploadHeaderToCloud',
        );
        PerformanceLogger.endTiming(
          'SettingsService.uploadHeader',
          context: 'no_buckets',
        );
        return null;
      }

      final user = _sp.auth.currentUser;
      if (user == null) {
        print('[SettingsService] Upload skipped: No authenticated user');
        PerformanceLogger.endTiming(
          'SettingsService.uploadHeader',
          context: 'no_user',
        );
        return null;
      }

      final file = File(localPath);
      if (!await file.exists()) {
        print('[SettingsService] Upload failed: File does not exist');
        PerformanceLogger.endTiming(
          'SettingsService.uploadHeader',
          context: 'not_found',
        );
        return null;
      }

      final stat = await file.stat();
      print(
        '[SettingsService] File size: ${(stat.size / 1024).toStringAsFixed(2)} KB',
      );

      if (!await validateHeader(localPath)) {
        print('[SettingsService] Upload failed: Validation failed');
        PerformanceLogger.endTiming(
          'SettingsService.uploadHeader',
          context: 'invalid',
        );
        return null;
      }

      await HeaderIntegrityService.createBackup(localPath);
      print('[SettingsService] Backup created before upload');

      final ext = path.extension(localPath);
      final userId = user.id;
      final fileName =
          'headers/$userId/header_${DateTime.now().millisecondsSinceEpoch}$ext';
      final bytes = await file.readAsBytes();

      print('[SettingsService] Uploading to Supabase Storage: $fileName');

      await _sp.storage
          .from('public')
          .uploadBinary(fileName, bytes)
          .timeout(const Duration(seconds: 30));

      final signedUrl = await _sp.storage
          .from('public')
          .createSignedUrl(fileName, 31536000);
      final publicUrl = signedUrl;

      print('[SettingsService] Upload successful: $publicUrl');

      PerformanceLogger.endTiming(
        'SettingsService.uploadHeader',
        context: 'success',
      );

      ErrorHandlingService.logUserAction(
        'Header uploaded',
        context: 'SettingsService',
        metadata: {'file_size_kb': stat.size ~/ 1024, 'extension': ext},
      );

      return publicUrl;
    } catch (e, stackTrace) {
      print('[SettingsService] Upload error: $e');

      PerformanceLogger.endTiming(
        'SettingsService.uploadHeader',
        context: 'error',
      );

      ErrorHandlingService.handleError(
        'Failed to upload header: $e',
        exception: e is Exception ? e : Exception(e.toString()),
        stackTrace: stackTrace,
        type: ErrorType.sync,
        context: 'SettingsService.uploadHeaderToCloud',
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
    await _updateTimestamp('order_start_counters');
    await _pushAllToRemote();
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
      'businessAddress': businessAddress,
      'businessPhone': businessPhone,
      'currency': currency,
      'dateFormat': dateFormat,
      'timeFormat': timeFormat,
      'printHeader': printHeader,
      'printLogo': printLogo,
      'pdfHeaderPath': pdfHeaderPath,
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
    if (settings.containsKey('businessAddress')) {
      await setBusinessAddress(settings['businessAddress']);
    }
    if (settings.containsKey('businessPhone')) {
      await setBusinessPhone(settings['businessPhone']);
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
    if (settings.containsKey('printHeader')) {
      await setPrintHeader(settings['printHeader']);
    }
    if (settings.containsKey('printLogo')) {
      await setPrintLogo(settings['printLogo']);
    }
    if (settings.containsKey('jobSheetLogo')) {
      await setJobSheetLogo(settings['jobSheetLogo']);
    }
    if (settings.containsKey('pdfHeaderPath')) {
      await setPdfHeaderPath(settings['pdfHeaderPath']);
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

/// Event emitted when a setting changes
class SettingsChangeEvent {
  final String key;
  final dynamic value;
  final DateTime timestamp;

  SettingsChangeEvent(this.key, this.value) : timestamp = DateTime.now();
}
