/// Deep link parsing for the FDH Android home widget.
///
/// The widget opens the app with the custom scheme `fdh://quick-add`.
/// This file is pure Dart with no Flutter dependency so the parsing rules
/// can be unit tested without a widget binding.
///
/// A link that cannot be understood is never a silent failure. The caller
/// gets [QuickAddDeepLinkResult.isUnknown] plus a human readable
/// [QuickAddDeepLinkResult.fallbackMessage] to show in the app.
library;

/// The deep link scheme owned by this app for widget launches.
const String quickAddDeepLinkScheme = 'fdh';

/// The host that opens the Quick Add measurement screen.
const String quickAddDeepLinkHost = 'quick-add';

/// The full deep link the home widget fires when tapped.
const String quickAddDeepLinkUri = 'fdh://quick-add';

/// Where a parsed deep link should take the user.
enum QuickAddDeepLinkTarget {
  /// Open the Quick Add measurement screen.
  quickAdd,

  /// Stay on the home screen.
  home,

  /// The link was not recognised. Show the fallback message, do not crash.
  unknown,
}

/// The result of parsing a deep link URI.
class QuickAddDeepLinkResult {
  const QuickAddDeepLinkResult({
    required this.target,
    this.prefilledCustomerName,
    this.fallbackMessage,
  });

  /// The target the app should navigate to.
  final QuickAddDeepLinkTarget target;

  /// Optional customer name carried on the link, already trimmed.
  final String? prefilledCustomerName;

  /// Human readable message to show when [target] is
  /// [QuickAddDeepLinkTarget.unknown]. Null otherwise.
  final String? fallbackMessage;

  /// True when the link should open the Quick Add screen.
  bool get isQuickAdd => target == QuickAddDeepLinkTarget.quickAdd;

  /// True when the link was not recognised and a visible fallback is needed.
  bool get isUnknown => target == QuickAddDeepLinkTarget.unknown;
}

/// Parses widget and external deep links into navigation decisions.
class QuickAddDeepLink {
  const QuickAddDeepLink._();

  /// Parses [uri].
  ///
  /// - `fdh://quick-add` opens Quick Add.
  /// - `fdh://quick-add?customer=Name` opens Quick Add with the name filled in.
  /// - A null URI means the app was opened normally, so the target is home.
  /// - Anything else is unknown and carries a fallback message.
  static QuickAddDeepLinkResult parse(Uri? uri) {
    if (uri == null) {
      return const QuickAddDeepLinkResult(target: QuickAddDeepLinkTarget.home);
    }

    if (uri.scheme != quickAddDeepLinkScheme) {
      return QuickAddDeepLinkResult(
        target: QuickAddDeepLinkTarget.unknown,
        fallbackMessage:
            'That link could not be opened (unknown scheme "${uri.scheme}"), showing your orders instead.',
      );
    }

    if (uri.host != quickAddDeepLinkHost) {
      return QuickAddDeepLinkResult(
        target: QuickAddDeepLinkTarget.unknown,
        fallbackMessage:
            'That link could not be opened (unknown destination "${uri.host}"), showing your orders instead.',
      );
    }

    final rawCustomer = uri.queryParameters['customer'];
    final customer =
        rawCustomer == null ? null : rawCustomer.trim().isEmpty ? null : rawCustomer.trim();

    return QuickAddDeepLinkResult(
      target: QuickAddDeepLinkTarget.quickAdd,
      prefilledCustomerName: customer,
    );
  }

  /// Parses a raw link string. A string that is not a valid URI is unknown,
  /// never a throw, so a broken widget tap still shows a visible fallback.
  static QuickAddDeepLinkResult parseString(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return const QuickAddDeepLinkResult(target: QuickAddDeepLinkTarget.home);
    }
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) {
      return const QuickAddDeepLinkResult(
        target: QuickAddDeepLinkTarget.unknown,
        fallbackMessage:
            'That link could not be opened, showing your orders instead.',
      );
    }
    return parse(uri);
  }
}
