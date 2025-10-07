import 'package:flutter/material.dart';

class UIConstants {
  // Spacing Scale (based on 8dp/16dp grid)
  static const double spacing2xs = 2.0;
  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 12.0;
  static const double spacing = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;
  static const double spacing2xl = 48.0;
  static const double spacing3xl = 64.0;

  // Border Radius
  static const double radiusSm = 4.0;
  static const double radius = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 20.0;
  static const double radiusFull = 9999.0;

  // Elevation (Material 3 style - subtle)
  static const double elevationNone = 0.0;
  static const double elevationXs = 1.0;
  static const double elevationSm = 1.0;
  static const double elevation = 2.0;
  static const double elevationMd = 3.0;
  static const double elevationLg = 4.0;
  static const double elevationXl = 6.0;

  // Icon Sizes
  static const double iconSizeXs = 16.0;
  static const double iconSizeSm = 20.0;
  static const double iconSize = 24.0;
  static const double iconSizeLg = 32.0;
  static const double iconSizeXl = 48.0;

  // Touch Targets
  static const double minTouchTarget = 48.0;
  static const double touchTargetSm = 40.0;

  // Typography Sizes
  static const double fontSizeXs = 10.0;
  static const double fontSizeSm = 12.0;
  static const double fontSize = 14.0;
  static const double fontSizeMd = 16.0;
  static const double fontSizeLg = 18.0;
  static const double fontSizeXl = 20.0;
  static const double fontSize2xl = 22.0;
  static const double fontSize3xl = 24.0;
  static const double fontSize4xl = 28.0;
  static const double fontSize5xl = 32.0;

  // Font Weights
  static const FontWeight fontWeightLight = FontWeight.w300;
  static const FontWeight fontWeightNormal = FontWeight.w400;
  static const FontWeight fontWeightMedium = FontWeight.w500;
  static const FontWeight fontWeightSemiBold = FontWeight.w600;
  static const FontWeight fontWeightBold = FontWeight.w700;
  static const FontWeight fontWeightExtraBold = FontWeight.w800;

  // Animation Durations
  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration duration = Duration(milliseconds: 200);
  static const Duration durationSlow = Duration(milliseconds: 300);
  static const Duration durationSlower = Duration(milliseconds: 400);

  // Semantic Colors (Material 3 compatible)
  static const Color primaryBlue = Color(0xFF1976D2);
  static const Color successGreen = Color(0xFF4CAF50);
  static const Color warningOrange = Color(0xFFFF9800);
  static const Color errorRed = Color(0xFFF44336);
  static const Color infoBlue = Color(0xFF2196F3);

  // Status Colors
  static const Color statusActive = Color(0xFF2196F3);
  static const Color statusCompleted = Color(0xFF4CAF50);
  static const Color statusCancelled = Color(0xFF9E9E9E);
  static const Color statusOverdue = Color(0xFFF44336);
  static const Color statusPending = Color(0xFFFF9800);

  // Sync Status Colors
  static const Color syncSynced = Color(0xFF4CAF50);
  static const Color syncSyncing = Color(0xFF2196F3);
  static const Color syncFailed = Color(0xFFF44336);
  static const Color syncPending = Color(0xFFFF9800);

  // Payment Status Colors
  static const Color paymentPaid = Color(0xFF4CAF50);
  static const Color paymentPending = Color(0xFFF44336);
  static const Color paymentPartial = Color(0xFFFF9800);

  // Opacity
  static const double opacityDisabled = 0.38;
  static const double opacityMedium = 0.60;
  static const double opacityHigh = 0.87;
  static const double opacityFull = 1.0;

  // Constraints
  static const double maxContentWidth = 800.0;
  static const double maxDialogWidth = 600.0;
  static const double cardMinHeight = 72.0;

  // Border Widths
  static const double borderWidthThin = 0.5;
  static const double borderWidth = 1.0;
  static const double borderWidthThick = 2.0;
  static const double borderWidthBold = 3.0;

  // Padding Presets
  static const EdgeInsets paddingZero = EdgeInsets.zero;
  static const EdgeInsets paddingXs = EdgeInsets.all(spacingXs);
  static const EdgeInsets paddingSm = EdgeInsets.all(spacingSm);
  static const EdgeInsets paddingMd = EdgeInsets.all(spacingMd);
  static const EdgeInsets padding = EdgeInsets.all(spacing);
  static const EdgeInsets paddingLg = EdgeInsets.all(spacingLg);
  static const EdgeInsets paddingXl = EdgeInsets.all(spacingXl);

  static const EdgeInsets paddingHorizontal = EdgeInsets.symmetric(
    horizontal: spacing,
  );
  static const EdgeInsets paddingVertical = EdgeInsets.symmetric(
    vertical: spacing,
  );

  static const EdgeInsets paddingHorizontalSm = EdgeInsets.symmetric(
    horizontal: spacingSm,
  );
  static const EdgeInsets paddingVerticalSm = EdgeInsets.symmetric(
    vertical: spacingSm,
  );

  static const EdgeInsets paddingHorizontalLg = EdgeInsets.symmetric(
    horizontal: spacingLg,
  );
  static const EdgeInsets paddingVerticalLg = EdgeInsets.symmetric(
    vertical: spacingLg,
  );

  // Card Styling
  static BorderRadius cardBorderRadius = BorderRadius.circular(radiusMd);
  static BorderRadius fieldBorderRadius = BorderRadius.circular(radius);
  static BorderRadius chipBorderRadius = BorderRadius.circular(radiusFull);

  // Shadows (Material 3 style - very subtle)
  static List<BoxShadow> shadowSm(BuildContext context) => [
    BoxShadow(
      color: Theme.of(context).shadowColor.withOpacity(0.04),
      blurRadius: 2,
      offset: const Offset(0, 1),
    ),
  ];

  static List<BoxShadow> shadow(BuildContext context) => [
    BoxShadow(
      color: Theme.of(context).shadowColor.withOpacity(0.05),
      blurRadius: 4,
      offset: const Offset(0, 2),
    ),
  ];

  static List<BoxShadow> shadowMd(BuildContext context) => [
    BoxShadow(
      color: Theme.of(context).shadowColor.withOpacity(0.06),
      blurRadius: 6,
      offset: const Offset(0, 3),
    ),
  ];

  static List<BoxShadow> shadowLg(BuildContext context) => [
    BoxShadow(
      color: Theme.of(context).shadowColor.withOpacity(0.08),
      blurRadius: 8,
      offset: const Offset(0, 4),
    ),
  ];
}

class UITextStyles {
  static TextStyle heading1(BuildContext context) =>
      Theme.of(context).textTheme.displayLarge?.copyWith(
        fontSize: UIConstants.fontSize5xl,
        fontWeight: UIConstants.fontWeightBold,
      ) ??
      const TextStyle();

  static TextStyle heading2(BuildContext context) =>
      Theme.of(context).textTheme.displayMedium?.copyWith(
        fontSize: UIConstants.fontSize4xl,
        fontWeight: UIConstants.fontWeightBold,
      ) ??
      const TextStyle();

  static TextStyle heading3(BuildContext context) =>
      Theme.of(context).textTheme.displaySmall?.copyWith(
        fontSize: UIConstants.fontSize3xl,
        fontWeight: UIConstants.fontWeightSemiBold,
      ) ??
      const TextStyle();

  static TextStyle title(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: UIConstants.fontSize2xl,
        fontWeight: UIConstants.fontWeightBold,
      ) ??
      const TextStyle();

  static TextStyle subtitle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(
        fontSize: UIConstants.fontSizeLg,
        fontWeight: UIConstants.fontWeightSemiBold,
      ) ??
      const TextStyle();

  static TextStyle body(BuildContext context) =>
      Theme.of(
        context,
      ).textTheme.bodyLarge?.copyWith(fontSize: UIConstants.fontSizeMd) ??
      const TextStyle();

  static TextStyle bodyMedium(BuildContext context) =>
      Theme.of(
        context,
      ).textTheme.bodyMedium?.copyWith(fontSize: UIConstants.fontSize) ??
      const TextStyle();

  static TextStyle bodySmall(BuildContext context) =>
      Theme.of(
        context,
      ).textTheme.bodySmall?.copyWith(fontSize: UIConstants.fontSizeSm) ??
      const TextStyle();

  static TextStyle caption(BuildContext context) =>
      Theme.of(context).textTheme.bodySmall?.copyWith(
        fontSize: UIConstants.fontSizeXs,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ) ??
      const TextStyle();

  static TextStyle sectionHeader(BuildContext context) =>
      Theme.of(context).textTheme.titleLarge?.copyWith(
        fontSize: UIConstants.fontSizeLg,
        fontWeight: UIConstants.fontWeightBold,
        color: Theme.of(context).colorScheme.primary,
      ) ??
      const TextStyle();
}
