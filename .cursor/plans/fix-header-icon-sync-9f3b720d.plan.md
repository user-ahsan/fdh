<!-- 9f3b720d-92b3-4fb1-bba8-ca36fc24704a 67016603-4a6d-4352-abb0-e03bd560402d -->
# Fix Cross-Device Sync for Business Logo and Header Images

## Problem Analysis

**Current Issues:**

1. `AppInitializationService.initialize()` calls `pullFromRemote(skipFileDownloads: true)` which prevents logo/header downloads
2. Background downloads in `SettingsService.pullFromRemote()` use `Future.microtask()` which doesn't guarantee execution
3. No notification mechanism to inform users when downloads complete
4. UI widgets don't refresh after downloads complete - they read static `SettingsService` values once
5. Downloads scheduled during 5-second delay aren't properly triggered

**Root Cause:**

- Line 41 in `lib/shared/services/core/app_initialization_service.dart` passes `skipFileDownloads: true`
- Lines 388-436 in `lib/shared/services/core/settings_service.dart` schedule downloads in `Future.microtask()` but don't await or track completion
- No reactive mechanism to notify UI when `businessLogo` or `pdfHeaderPath` change

## Implementation Steps

### 1. Add Settings Change Notification System

**File:** `lib/shared/services/core/settings_service.dart`

Add a StreamController to broadcast settings changes:

```dart
// Add after line 71 (after _prefs declaration)
static final _settingsChangesController = StreamController<SettingsChangeEvent>.broadcast();
static Stream<SettingsChangeEvent> get settingsChanges => _settingsChangesController.stream;

class SettingsChangeEvent {
  final String key;
  final dynamic value;
  final DateTime timestamp;
  
  SettingsChangeEvent(this.key, this.value) : timestamp = DateTime.now();
}
```

Update `setBusinessLogo()` and `setPdfHeaderPath()` to emit events:

```dart
// Around line 1086-1089
static Future<void> setBusinessLogo(String logoPath) async {
  await _prefs?.setString(_businessLogoKey, logoPath);
  await _updateTimestamp('business_logo');
  _settingsChangesController.add(SettingsChangeEvent('business_logo', logoPath));
  await _pushAllToRemote();
}

// Around line 1100
static Future<void> setPdfHeaderPath(String path) async {
  await _prefs?.setString(_pdfHeaderPathKey, path);
  await _updateTimestamp('pdf_header_path');
  _settingsChangesController.add(SettingsChangeEvent('pdf_header_path', path));
  await _pushAllToRemote();
}
```

### 2. Fix Background File Downloads in pullFromRemote

**File:** `lib/shared/services/core/settings_service.dart` (lines 382-446)

Replace `Future.microtask()` with a tracked async download that notifies completion:

```dart
// Skip file downloads during startup to avoid blocking
if (!skipFileDownloads) {
  final downloadFutures = <Future<void>>[];
  
  if (response['business_logo'] != null &&
      response['business_logo'].toString().isNotEmpty) {
    final cloudUrl = response['business_logo'].toString();
    if (cloudUrl.startsWith('http')) {
      print('[SettingsService] Scheduling business logo download: $cloudUrl');
      
      downloadFutures.add(
        downloadBusinessLogoFromCloud(cloudUrl).then((localPath) async {
          if (localPath != null) {
            await _prefs?.setString(_businessLogoKey, localPath);
            await _updateTimestamp('business_logo');
            _settingsChangesController.add(
              SettingsChangeEvent('business_logo', localPath)
            );
            print('[SettingsService] Business logo downloaded: $localPath');
          }
        }).catchError((e) {
          ErrorHandlingService.handleError(
            'Background logo download failed: $e',
            exception: e,
            type: ErrorType.network,
            context: 'SettingsService.pullFromRemote.backgroundLogoDownload',
          );
        })
      );
    } else {
      await mergeField(
        'business_logo',
        cloudUrl,
        () => businessLogo,
        (v) async => await _prefs?.setString(_businessLogoKey, v),
      );
    }
  }

  if (response['pdf_header_path'] != null &&
      response['pdf_header_path'].toString().isNotEmpty) {
    final cloudUrl = response['pdf_header_path'].toString();
    if (cloudUrl.startsWith('http')) {
      print('[SettingsService] Scheduling header download: $cloudUrl');
      
      downloadFutures.add(
        downloadHeaderFromCloud(cloudUrl).then((localPath) async {
          if (localPath != null) {
            await _prefs?.setString(_pdfHeaderPathKey, localPath);
            await _updateTimestamp('pdf_header_path');
            _settingsChangesController.add(
              SettingsChangeEvent('pdf_header_path', localPath)
            );
            print('[SettingsService] Header downloaded: $localPath');
          }
        }).catchError((e) {
          ErrorHandlingService.handleError(
            'Background header download failed: $e',
            exception: e,
            type: ErrorType.network,
            context: 'SettingsService.pullFromRemote.backgroundHeaderDownload',
          );
        })
      );
    } else {
      await mergeField(
        'pdf_header_path',
        cloudUrl,
        () => pdfHeaderPath,
        (v) async => await _prefs?.setString(_pdfHeaderPathKey, v),
      );
    }
  }
  
  // Wait for all downloads to complete
  if (downloadFutures.isNotEmpty) {
    await Future.wait(downloadFutures, eagerError: false);
  }
}
```

### 3. Enable File Downloads During Initialization

**File:** `lib/shared/services/core/app_initialization_service.dart` (line 41)

Change from `skipFileDownloads: true` to `skipFileDownloads: false`:

```dart
// Skip file downloads during startup for better performance
await SettingsService.pullFromRemote(skipFileDownloads: false);
```

### 4. Add Settings Sync Listener in Main App Initialization

**File:** `lib/main.dart` (after line 334, inside the 5-second delayed block)

Add a settings download listener that shows notifications:

```dart
// After line 334, before AppInitializationService().initialize()
Future.delayed(const Duration(seconds: 5), () {
  if (mounted) {
    // Listen for settings file downloads and notify user
    _settingsDownloadSubscription = SettingsService.settingsChanges
      .where((event) => 
        event.key == 'business_logo' || event.key == 'pdf_header_path'
      )
      .listen((event) {
        if (mounted && context.mounted) {
          final displayName = event.key == 'business_logo' 
            ? 'Business Logo' 
            : 'Header Image';
          
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('$displayName synced from cloud'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
              action: SnackBarAction(
                label: 'View',
                textColor: Colors.white,
                onPressed: () {
                  // Navigate to Tools screen
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => const ToolsScreen(),
                    ),
                  );
                },
              ),
            ),
          );
        }
      });
    
    AppInitializationService().initialize().catchError((e) {
      ErrorHandlingService.handleError(
        'App initialization failed: $e',
        exception: e,
        type: ErrorType.application,
        context: 'AuthWrapper._initializeCriticalServices',
      );
    });
  }
});
```

Add subscription variable to `_AuthWrapperState` class (after line 161):

```dart
StreamSubscription<SettingsChangeEvent>? _settingsDownloadSubscription;
```

Dispose the subscription in dispose method (add to dispose method):

```dart
@override
void dispose() {
  _settingsDownloadSubscription?.cancel();
  super.dispose();
}
```

### 5. Make Tools Screen Reactive to Settings Changes

**File:** `lib/features/orders/presentation/screens/tools/tools_screen.dart`

Convert to StatefulHookConsumerWidget and listen to settings changes:

```dart
// Change line 18 from HookConsumerWidget to StatefulHookConsumerWidget
class ToolsScreen extends StatefulHookConsumerWidget {
  const ToolsScreen({Key? key}) : super(key: key);

  @override
  ConsumerState<ToolsScreen> createState() => _ToolsScreenState();
}

class _ToolsScreenState extends ConsumerState<ToolsScreen> {
  StreamSubscription<SettingsChangeEvent>? _settingsSubscription;
  
  @override
  void initState() {
    super.initState();
    // Listen for settings changes to refresh UI
    _settingsSubscription = SettingsService.settingsChanges
      .where((event) => 
        event.key == 'business_logo' || event.key == 'pdf_header_path'
      )
      .listen((_) {
        if (mounted) {
          setState(() {
            // Trigger rebuild to show new images
          });
        }
      });
  }
  
  @override
  void dispose() {
    _settingsSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Move existing build method here
    return Scaffold(...);
  }
  
  // Keep all existing helper methods (_section, _nav, _businessProfileSection)
}
```

Update `_businessProfileSection` to be an instance method that uses setState-reactive ValueNotifiers.

### 6. Add Reactive Business Logo Widget

**File:** `lib/shared/widgets/app_logo_widget.dart`

Make AppLogoWidget reactive to settings changes by converting to StatefulWidget:

```dart
// Add after line 189
class AppLogoReactive extends StatefulWidget {
  final double size;
  final Color? backgroundColor;

  const AppLogoReactive({
    Key? key,
    this.size = 96.0,
    this.backgroundColor,
  }) : super(key: key);

  @override
  State<AppLogoReactive> createState() => _AppLogoReactiveState();
}

class _AppLogoReactiveState extends State<AppLogoReactive> {
  late String logoPath;
  StreamSubscription<SettingsChangeEvent>? _subscription;

  @override
  void initState() {
    super.initState();
    logoPath = SettingsService.businessLogo;
    
    _subscription = SettingsService.settingsChanges
      .where((event) => event.key == 'business_logo')
      .listen((event) {
        if (mounted) {
          setState(() {
            logoPath = event.value as String;
          });
        }
      });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppLogoWidget(
      logoPath: logoPath.isNotEmpty ? logoPath : null,
      width: widget.size,
      height: widget.size,
      backgroundColor: widget.backgroundColor,
      borderRadius: BorderRadius.circular(16),
      showBorder: true,
    );
  }
}
```

### 7. Update Splash Screen to Use Reactive Logo

**File:** `lib/shared/widgets/splash_screen.dart` (line 52)

Replace static logo with reactive one (only after initialization complete):

```dart
// Around line 50-54, keep existing static approach since splash is short-lived
// The reactive approach will work for main UI screens
```

### 8. Update App Drawer to Use Reactive Logo

**File:** `lib/shared/widgets/app_drawer.dart`

Find where business logo is displayed and make it reactive by listening to settings changes.

### 9. Add Comprehensive Logging

Add detailed logging throughout the download flow:

- When `pullFromRemote` is called with/without skipFileDownloads
- When cloud URLs are detected
- When downloads start and complete
- When local paths are updated
- When UI notifications are triggered

### 10. Handle Edge Cases

**In `SettingsService.downloadHeaderFromCloud()` and `downloadBusinessLogoFromCloud()`:**

- Add retry logic (1 retry with 2-second delay)
- Better error messages for network failures vs file corruption
- Cache validation before re-downloading
- Atomic file operations to prevent corruption

## Testing Checklist

1. **Device A uploads logo/header** → Verify cloud URL stored in Supabase `user_settings`
2. **Device B logs in** → Wait for 5-second initialization → Verify downloads trigger
3. **Check notification appears** → "Business Logo synced from cloud" or "Header Image synced from cloud"
4. **Navigate to Tools screen** → Verify logo and header display properly
5. **Check logs** → Verify download completion logged
6. **Test offline login** → Verify no blocking or crashes when downloads fail
7. **Test with existing local files** → Verify cache hit, no re-download
8. **Test rapid device switching** → Verify no race conditions or duplicate downloads

## Expected Behavior

1. **On Device A:** User uploads header/logo → Uploads to cloud → Cloud URL stored
2. **On Device B:** User logs in → App initializes (5s) → Downloads start → Notification shows "synced from cloud" → Images appear in Tools screen
3. **UI updates automatically** when downloads complete without requiring app restart
4. **Network errors are graceful** - app continues working with cached/default images

### To-dos

- [ ] Add StreamController and SettingsChangeEvent to SettingsService for broadcasting file path changes
- [ ] Replace Future.microtask with tracked async downloads in pullFromRemote that emit change events
- [ ] Change AppInitializationService to call pullFromRemote with skipFileDownloads: false
- [ ] Add settings change listener in main.dart that shows SnackBar notifications when files download
- [ ] Convert ToolsScreen to StatefulHookConsumerWidget that listens to settings changes and rebuilds
- [ ] Create AppLogoReactive widget that automatically updates when business logo changes
- [ ] Add comprehensive logging throughout download flow for debugging
- [ ] Test complete flow: Device A uploads → Device B logs in → Downloads → Notification → UI updates