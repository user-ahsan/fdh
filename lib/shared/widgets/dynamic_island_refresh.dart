// Dynamic island style refresh banner.
//
// Pull to refresh used to trigger a bottom sheet and a SnackBar at the
// bottom of the screen. It now shows a small pill at the top centre of
// the screen, like a dynamic island, which appears, reports the result,
// and dismisses itself. Nothing else on the screen moves, and no bottom
// sheet is shown.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../constants/app_theme.dart';

/// Shows a top centre pill for [message] for about two seconds, then
/// dismisses itself. Call it from a pull to refresh handler instead of
/// showing a SnackBar or a bottom sheet.
void showTopRefreshBanner(
  BuildContext context,
  String message, {
  bool success = true,
}) {
  final overlay = Overlay.of(context);
  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => Positioned(
      top: MediaQuery.of(context).padding.top + 12,
      left: 0,
      right: 0,
      child: Center(
        child: Material(
          color: Colors.transparent,
          child: Container(
            key: const ValueKey<String>('top_refresh_banner'),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            decoration: BoxDecoration(
              color: FdhColors.heading,
              borderRadius: BorderRadius.circular(999),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 12,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  success ? Icons.check_circle : Icons.error,
                  size: 22,
                  color: success
                      ? const Color(0xFF8FBC9B)
                      : const Color(0xFFE8A49F),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    message,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  overlay.insert(entry);
  Timer(const Duration(seconds: 2), () {
    if (entry.mounted) entry.remove();
  });
}
