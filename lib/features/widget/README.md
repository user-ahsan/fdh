# Android Home Widget, Quick Add

## What it is

A home screen widget with one job: tap it, and the app opens straight
into the Quick Add screen, where a customer name and a measurement are
entered and the order is saved. The save is offline first. It goes through
the existing `OrderService.createOrder`, which writes to the local
database with sync status pending and only triggers sync as a
fire-and-forget step, so the widget flow works with no network and the
order syncs later when the connection returns.

## How it is built

- Package: `home_widget` 0.10.0, the maintained Flutter home screen
  widget plugin. It handles data sharing and widget refresh from Dart.
- Native side: a classic `RemoteViews` `AppWidgetProvider`
  (`QuickAddWidgetProvider.kt`), which is the documented stable path in
  the `home_widget` 0.10 example. The Glance route was not used: it would
  add a second widget implementation for the same single button, and the
  `RemoteViews` provider already covers the tap-to-open behaviour.
- Deep link: `fdh://quick-add`, fired by the widget tap as a
  `HomeWidgetLaunchIntent` and also declared as a `VIEW` intent filter on
  `MainActivity`, so the same link works from outside the widget.
- Dart side: `QuickAddDeepLink.parse` turns the launch URI into a
  navigation decision, `QuickAddLaunchQueue` holds it until the app is
  past the login screen, and `AuthWrapper` in `lib/main.dart` consumes it
  once the home screen is showing.

## Files

- `lib/features/widget/quick_add_deep_link.dart`, pure Dart deep link parsing.
- `lib/features/widget/quick_add_input.dart`, pure Dart validation and cleaning.
- `lib/features/widget/quick_add_widget_service.dart`, `home_widget` bridge and launch queue.
- `lib/features/widget/presentation/screens/quick_add_screen.dart`, the new Quick Add screen.
- `android/app/src/main/kotlin/com/affan/fdh/QuickAddWidgetProvider.kt`, native provider.
- `android/app/src/main/res/layout/quick_add_widget.xml`, widget layout.
- `android/app/src/main/res/drawable/quick_add_widget_background.xml` and `quick_add_widget_button.xml`.
- `android/app/src/main/res/xml/quick_add_widget_info.xml`, widget info.
- `android/app/src/main/res/values/strings.xml`, widget description.
- `android/app/src/main/AndroidManifest.xml`, widget receiver and deep link filters.
- `test/quick_add_deep_link_test.dart`, `test/quick_add_input_test.dart`, `test/quick_add_screen_test.dart`.

## Fallbacks, no silent failures

- The widget only exists while the app is installed, because Android
  removes widgets of uninstalled apps. Its tap targets this app's own
  `MainActivity`, so the intent always resolves when installed.
- An unrecognised deep link shows a dialog saying the link could not be
  opened, and stays on the home screen.
- Quick Add validation problems are listed on the screen, and a save
  failure shows an error message and keeps the entered data.

## What still needs a real Android device

This was verified on the Linux VM by `flutter analyze`, `flutter test`
and `flutter build web` only. The native widget cannot be rendered on
this VM. On a real device, check:

1. `flutter build apk` installs, then long press the home screen, add the
   "Quick Add" widget, and confirm it shows the button and label.
2. Tap the widget with the app closed: the app opens into Quick Add.
3. Tap the widget with the app open in the background: Quick Add opens.
4. Tap the widget while signed out: the login screen shows, and after
   signing in Quick Add opens.
5. Enter a name and a measurement with the device offline (airplane
   mode): the order saves, the widget label shows "1 order waiting to
   sync", and the order syncs when the device is back online.
6. Rotate and resize the widget: the button and label stay readable.
