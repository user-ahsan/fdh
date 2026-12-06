/// Dart side bridge between the app and the Android home widget.
///
/// Uses the maintained `home_widget` package (0.10.x) for data sharing and
/// widget refresh. The native widget itself is a classic `RemoteViews`
/// `AppWidgetProvider` (see `QuickAddWidgetProvider.kt`), which is the
/// documented stable path in the `home_widget` 0.10 example. The Glance
/// route was not used: it would add a second widget implementation for the
/// same single button, and the `RemoteViews` provider already covers the
/// tap-to-open behaviour this widget needs.
///
/// All calls are guarded so a widget failure can never crash the app, and
/// every call is skipped off Android, so the web build is unaffected.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'quick_add_deep_link.dart';

/// Fully qualified name of the native widget provider.
const String quickAddWidgetProviderName = 'com.affan.fdh.QuickAddWidgetProvider';

/// Key the native widget reads for the pending orders label.
const String quickAddWidgetPendingOrdersKey = 'pending_orders';

/// Key the native widget reads for the last refresh time.
const String quickAddWidgetUpdatedAtKey = 'widget_updated_at';

/// Holds a widget deep link until the app is past the login screen.
///
/// The widget can launch the app while the user is still signed out, and
/// Quick Add must not open over the login screen. The app state stores the
/// launch URI here, and `AuthWrapper` consumes it once the home screen is
/// showing. A launch that arrives while the app is already open is stored
/// the same way, so there is exactly one pending link at a time.
class QuickAddLaunchQueue {
  QuickAddLaunchQueue._();

  static final ValueNotifier<Uri?> notifier = ValueNotifier<Uri?>(null);

  /// Stores [uri] as the pending launch, replacing any earlier one.
  static void offer(Uri? uri) {
    if (uri == null) return;
    notifier.value = uri;
  }

  /// Takes the pending launch, clearing it so it is handled exactly once.
  static Uri? take() {
    final uri = notifier.value;
    notifier.value = null;
    return uri;
  }
}

/// Thin wrapper around the `home_widget` plugin for the Quick Add widget.
class QuickAddWidgetService {
  const QuickAddWidgetService();

  /// True only on Android, the only platform with this widget.
  bool get isSupported => defaultTargetPlatform == TargetPlatform.android;

  /// URI the app was launched from, if it was launched from the widget.
  Future<Uri?> initialLaunchUri() async {
    if (!isSupported) return null;
    try {
      return await HomeWidget.initiallyLaunchedFromHomeWidget();
    } catch (_) {
      return null;
    }
  }

  /// Stream of URIs fired when the widget is tapped while the app runs.
  Stream<Uri?> get widgetLaunches {
    if (!isSupported) return const Stream<Uri?>.empty();
    return HomeWidget.widgetClicked.handleError((_) => null);
  }

  /// Pushes the pending orders count to the widget and asks Android to
  /// redraw it. Never throws, and never blocks the caller.
  Future<bool> refreshWidget({required int pendingOrders}) async {
    if (!isSupported) return false;
    try {
      await HomeWidget.saveWidgetData<int>(
        quickAddWidgetPendingOrdersKey,
        pendingOrders,
      );
      await HomeWidget.saveWidgetData<String>(
        quickAddWidgetUpdatedAtKey,
        DateTime.now().toIso8601String(),
      );
      final updated = await HomeWidget.updateWidget(
        qualifiedAndroidName: quickAddWidgetProviderName,
      );
      return updated ?? false;
    } catch (_) {
      return false;
    }
  }
}

/// Handles a widget launch URI and turns it into a navigation decision.
///
/// Kept separate from the UI so the tap handling rules are unit testable:
/// a recognised link opens Quick Add, anything else stays home and shows
/// the fallback message instead of failing silently.
class QuickAddLaunchHandler {
  const QuickAddLaunchHandler();

  /// Parses [uri] into the result the UI should act on.
  QuickAddDeepLinkResult handle(Uri? uri) => QuickAddDeepLink.parse(uri);
}
