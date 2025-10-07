import 'package:flutter/foundation.dart';
// import 'thermal_printer_service.dart'; // Temporarily disabled
// import 'cross_platform_print_service.dart'; // Temporarily disabled

/// Factory class to create platform-appropriate services
class PlatformServiceFactory {
  /// Create a print service appropriate for the current platform (temporarily disabled)
  // static CrossPlatformPrintService createPrintService(OrdersDao ordersDao) {
  //   return CrossPlatformPrintService(ordersDao);
  // }

  /// Create a thermal printer service (only available on mobile platforms) (temporarily disabled)
  // static ThermalPrinterService? createThermalPrinterService(
  //   OrdersDao ordersDao,
  // ) {
  //   if (kIsWeb ||
  //       defaultTargetPlatform == TargetPlatform.windows ||
  //       defaultTargetPlatform == TargetPlatform.macOS ||
  //       defaultTargetPlatform == TargetPlatform.linux) {
  //     // Thermal printing not available on web/desktop
  //     return null;
  //   }

  //   return ThermalPrinterService(ordersDao);
  // }

  /// Check if thermal printing is supported on current platform
  static bool get isThermalPrintingSupported {
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  /// Check if PDF printing is supported on current platform
  static bool get isPdfPrintingSupported {
    return !kIsWeb;
  }

  /// Check if web printing is supported on current platform
  static bool get isWebPrintingSupported {
    return kIsWeb;
  }

  /// Get the recommended print method for the current platform
  static String get recommendedPrintMethod {
    if (kIsWeb) {
      return 'web';
    } else if (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS) {
      return 'thermal';
    } else {
      return 'pdf';
    }
  }

  /// Get all available print methods for the current platform
  static List<String> getAvailablePrintMethods() {
    final methods = <String>[];

    if (isPdfPrintingSupported) {
      methods.add('pdf');
    }

    if (isThermalPrintingSupported) {
      methods.add('thermal');
    }

    if (isWebPrintingSupported) {
      methods.add('web');
    }

    return methods;
  }

  /// Get platform-specific capabilities
  static Map<String, dynamic> getPlatformCapabilities() {
    return {
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
      'isWeb': kIsWeb,
      'isMobile':
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS),
      'isDesktop':
          !kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.linux),
      'thermalPrintingSupported': isThermalPrintingSupported,
      'pdfPrintingSupported': isPdfPrintingSupported,
      'webPrintingSupported': isWebPrintingSupported,
      'recommendedPrintMethod': recommendedPrintMethod,
      'availablePrintMethods': getAvailablePrintMethods(),
    };
  }
}



