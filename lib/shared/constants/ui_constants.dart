import 'package:flutter/material.dart';

import 'app_theme.dart';

class UIConstants {
  // Spacing Scale (based on 8dp/16dp grid)
  static const double spacing2xs = 2;
  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 12;
  static const double spacing = 16;
  static const double spacingLg = 24;
  static const double spacingXl = 32;
  static const double spacing2xl = 48;
  static const double spacing3xl = 64;

  // Border Radius
  static const double radiusSm = 4;
  static const double radius = 8;
  static const double radiusMd = 12;
  static const double radiusLg = 16;
  static const double radiusXl = 20;
  static const double radiusFull = 9999;

  // Elevation (Material 3 style - subtle)
  static const double elevationNone = 0;
  static const double elevationXs = 1;
  static const double elevationSm = 1;
  static const double elevation = 2;
  static const double elevationMd = 3;
  static const double elevationLg = 4;
  static const double elevationXl = 6;

  // Icon Sizes
  static const double iconSizeXs = 18;
  static const double iconSizeSm = 24;
  static const double iconSize = 28;
  static const double iconSizeLg = 36;
  static const double iconSizeXl = 48;

  // Touch Targets
  static const double minTouchTarget = 48;
  static const double touchTargetSm = 40;

  // Typography Sizes
  static const double fontSizeXs = 11;
  static const double fontSizeSm = 13;
  static const double fontSize = 15;
  static const double fontSizeMd = 17;
  static const double fontSizeLg = 19;
  static const double fontSizeXl = 21;
  static const double fontSize2xl = 24;
  static const double fontSize3xl = 26;
  static const double fontSize4xl = 30;
  static const double fontSize5xl = 34;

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
  static const Color primaryBlue = FdhColors.primary;
  static const Color successGreen = FdhColors.success;
  static const Color warningOrange = FdhColors.warning;
  static const Color errorRed = FdhColors.error;
  static const Color infoBlue = FdhColors.primary;

  // Status Colors
  static const Color statusActive = FdhColors.primary;
  static const Color statusCompleted = FdhColors.success;
  static const Color statusCancelled = FdhColors.muted;
  static const Color statusOverdue = FdhColors.error;
  static const Color statusPending = FdhColors.warning;

  // Sync Status Colors
  static const Color syncSynced = FdhColors.success;
  static const Color syncSyncing = FdhColors.primary;
  static const Color syncFailed = FdhColors.error;
  static const Color syncPending = FdhColors.warning;

  // Payment Status Colors
  static const Color paymentPaid = FdhColors.success;
  static const Color paymentPending = FdhColors.error;
  static const Color paymentPartial = FdhColors.warning;

  // Opacity
  // Hint and placeholder text uses this opacity, so placeholders such
  // as Advanced Amount read lighter than body text.
  static const double hintOpacity = 0.45;
  static const double opacityDisabled = 0.38;
  static const double opacityMedium = 0.60;
  static const double opacityHigh = 0.87;
  static const double opacityFull = 1;

  // Constraints
  static const double maxContentWidth = 800;
  static const double maxDialogWidth = 600;
  static const double cardMinHeight = 72;

  // Border Widths
  static const double borderWidthThin = 0.5;
  static const double borderWidth = 1;
  static const double borderWidthThick = 2;
  static const double borderWidthBold = 3;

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
