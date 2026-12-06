// FDH visual system, single source of truth for colour and type.
//
// Section 14 rule: do NOT change any elements and do NOT change the order
// of things on any screen. This file only unifies the visual system around
// the same elements in the same order: one background, one header treatment,
// one card colour, one inner container colour, consistent heading and body
// colours, and one font scale.
//
// Before this file the app had three colours in conflict: the seed blue
// #1976D2 in the ThemeData, the bright greens and oranges in UIConstants,
// and the rainbow chart colours in the analytics dashboard, plus grey
// heading text on some screens and coloured heading text on others, and
// ad hoc font sizes everywhere. All of those now resolve to the tokens
// below. Nothing in this file moves, adds, or removes a widget.
//
// Palette: calm, low saturation blues and greens, one accent, high
// contrast text. Chosen for readability in a busy tailor shop, not for
// decoration. Light theme is the default. Dark theme uses the same tokens
// darkened, so both modes stay in one system.
library;

import 'package:flutter/material.dart';

/// Exact colour tokens. Every screen must use these, never a local hex.
class FdhColors {
  FdhColors._();

  // One background for every screen.
  static const Color background = Color(0xFFF4F6F5);
  static const Color backgroundDark = Color(0xFF141A1B);

  // One header treatment: app bars use the surface colour with no
  // elevation and a hairline divider, in both light and dark mode.
  static const Color headerBackground = Color(0xFFFFFFFF);
  static const Color headerBackgroundDark = Color(0xFF1C2426);
  static const Color headerDivider = Color(0xFFE1E8E6);

  // One card colour.
  static const Color card = Color(0xFFFFFFFF);
  static const Color cardDark = Color(0xFF232D2F);

  // One inner container colour, used for every tinted panel, chip
  // background, and icon backdrop inside a card.
  static const Color innerContainer = Color(0xFFE8EEEC);
  static const Color innerContainerDark = Color(0xFF2E3A3D);

  // One primary accent, a low saturation slate blue. This is the only
  // accent colour for buttons, links, and selected states.
  static const Color primary = Color(0xFF3E6D7E);
  static const Color primaryDark = Color(0xFF7FA8B8);
  static const Color onPrimary = Color(0xFFFFFFFF);

  // One success colour, muted green, used only for completed and paid.
  static const Color success = Color(0xFF4E7D5B);
  static const Color successBackground = Color(0xFFE3EEE6);

  // One warning colour, muted amber, used only for due soon.
  static const Color warning = Color(0xFF9A7422);
  static const Color warningBackground = Color(0xFFF5ECD4);

  // One error colour, muted brick, used only for overdue and failures.
  static const Color error = Color(0xFF9C4A44);
  static const Color errorBackground = Color(0xFFF5E3E1);

  // Text: one ink for headings, one body colour, one muted colour.
  static const Color heading = Color(0xFF1E2A2E);
  static const Color body = Color(0xFF33474C);
  static const Color muted = Color(0xFF6B7F85);
  static const Color headingDark = Color(0xFFEDF2F2);
  static const Color bodyDark = Color(0xFFC3D0D3);
  static const Color mutedDark = Color(0xFF8FA3A8);

  // Charts use shades of the primary only, never a rainbow. The darkest
  // shade is the accent, the rest are tints of the same hue.
  static const List<Color> chartShades = <Color>[
    Color(0xFF3E6D7E),
    Color(0xFF5E8A99),
    Color(0xFF82A7B4),
    Color(0xFFA7C2CC),
    Color(0xFFC9D9DE),
  ];

  // WhatsApp green is a brand colour, kept only for the WhatsApp glyph
  // and button. It is not a general accent anywhere else.
  static const Color whatsApp = Color(0xFF25D366);

  // Dividers and borders.
  static const Color divider = Color(0xFFDDE5E2);
  static const Color border = Color(0xFFCBD6D3);
}

/// One font scale. Sizes are a little larger than the old ad hoc sizes,
///
/// especially for body text, measurement entry, and dashboard numbers.
/// Weights are fixed per role, so a heading never changes weight between
/// screens. Urdu text uses Noto Nastaliq Urdu, bundled in assets/fonts.
class FdhText {
  FdhText._();

  static const String latinFontFamily = 'Roboto';
  static const String urduFontFamily = 'NotoNastaliqUrdu';

  static const double display = 32;
  static const double headline = 24;
  static const double title = 20;
  static const double sectionHeading = 19;
  static const double bodyLarge = 17;
  static const double body = 15;
  static const double bodySmall = 13;
  static const double caption = 12;
  static const double dashboardNumber = 30;
  static const double dashboardLabel = 14;

  static const FontWeight headingWeight = FontWeight.w700;
  static const FontWeight sectionWeight = FontWeight.w700;
  static const FontWeight bodyWeight = FontWeight.w400;
  static const FontWeight emphasisWeight = FontWeight.w600;

  /// Hint and placeholder text is lighter than body text. Placeholders
  /// such as Advanced Amount use this opacity, never full body colour.
  static const double hintOpacity = 0.45;

  /// Line height for Urdu (Nastaliq needs more leading than Latin).
  static const double urduLineHeight = 2.0;
  static const double latinLineHeight = 1.4;
}

/// The single ThemeData for the app, built only from [FdhColors] and
/// [FdhText]. Both light and dark themes come from here, so a screen
/// cannot drift into its own colours again.
class FdhTheme {
  FdhTheme._();

  static ThemeData get light => _build(Brightness.light);

  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final background = isDark ? FdhColors.backgroundDark : FdhColors.background;
    final card = isDark ? FdhColors.cardDark : FdhColors.card;
    final header = isDark
        ? FdhColors.headerBackgroundDark
        : FdhColors.headerBackground;
    final heading = isDark ? FdhColors.headingDark : FdhColors.heading;
    final body = isDark ? FdhColors.bodyDark : FdhColors.body;
    final muted = isDark ? FdhColors.mutedDark : FdhColors.muted;
    final primary = isDark ? FdhColors.primaryDark : FdhColors.primary;
    final inner = isDark
        ? FdhColors.innerContainerDark
        : FdhColors.innerContainer;

    final colorScheme = ColorScheme.fromSeed(
      seedColor: FdhColors.primary,
      brightness: brightness,
      primary: primary,
      surface: card,
      onSurface: body,
      error: FdhColors.error,
    );

    TextStyle sized(double size, FontWeight weight, Color color) => TextStyle(
      fontSize: size,
      fontWeight: weight,
      color: color,
      height: FdhText.latinLineHeight,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      cardColor: card,
      dividerColor: FdhColors.divider,
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: header,
        foregroundColor: heading,
        titleTextStyle: sized(FdhText.title, FdhText.headingWeight, heading),
        iconTheme: IconThemeData(color: heading, size: 28),
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        color: card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: FdhColors.onPrimary,
          textStyle: TextStyle(
            fontSize: FdhText.bodyLarge,
            fontWeight: FdhText.emphasisWeight,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: primary, width: 2),
        ),
        hintStyle: TextStyle(
          fontSize: FdhText.body,
          color: muted.withOpacity(FdhText.hintOpacity),
        ),
        labelStyle: TextStyle(fontSize: FdhText.body, color: muted),
      ),
      textTheme: TextTheme(
        displayLarge: sized(FdhText.display, FdhText.headingWeight, heading),
        headlineLarge: sized(FdhText.headline, FdhText.headingWeight, heading),
        titleLarge: sized(FdhText.title, FdhText.headingWeight, heading),
        titleMedium: sized(
          FdhText.sectionHeading,
          FdhText.sectionWeight,
          heading,
        ),
        bodyLarge: sized(FdhText.bodyLarge, FdhText.bodyWeight, body),
        bodyMedium: sized(FdhText.body, FdhText.bodyWeight, body),
        bodySmall: sized(FdhText.bodySmall, FdhText.bodyWeight, muted),
        labelLarge: sized(
          FdhText.bodyLarge,
          FdhText.emphasisWeight,
          FdhColors.onPrimary,
        ),
      ),
      iconTheme: IconThemeData(color: primary, size: 28),
      chipTheme: ChipThemeData(
        backgroundColor: inner,
        selectedColor: primary,
        labelStyle: sized(FdhText.body, FdhText.emphasisWeight, body),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? FdhColors.onPrimary
              : muted,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? primary : inner,
        ),
      ),
    );
  }
}
