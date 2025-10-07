import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'error_handling_service.dart';

class UserActionLogger {
  static bool _initialized = false;

  static void init() {
    if (_initialized) return;
    _initialized = true;

    // Global pointer/tap logger (position + kind)
    GestureBinding.instance.pointerRouter.addGlobalRoute((PointerEvent event) {
      if (event is PointerDownEvent) {
        // ignore: avoid_print
        print('[USER] Tap down at ${event.position} (${event.kind.name})');
        ErrorHandlingService.logUserAction(
          'Tap down',
          context: 'GlobalPointer',
          metadata: {
            'dx': event.position.dx,
            'dy': event.position.dy,
            'kind': event.kind.name,
          },
        );
      }
    });
  }
}

class LoggingNavigatorObserver extends NavigatorObserver {
  void _log(
    String action,
    Route<dynamic>? route,
    Route<dynamic>? previousRoute,
  ) {
    final name = route?.settings.name ?? route.runtimeType.toString();
    final prev =
        previousRoute?.settings.name ?? previousRoute?.runtimeType.toString();
    // ignore: avoid_print
    print('[NAV] $action → $name (from: $prev)');
    ErrorHandlingService.logUserAction(
      'Navigation: $action',
      context: 'Navigator',
      metadata: {'route': name, if (prev != null) 'from': prev},
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _log('push', route, previousRoute);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _log('pop', previousRoute, route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _log('replace', newRoute, oldRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _log('remove', previousRoute, route);
  }
}
