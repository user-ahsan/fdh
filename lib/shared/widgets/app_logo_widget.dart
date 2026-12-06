import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../assets/fdh_svg.dart';
import '../services/core/settings_service.dart';
import 'logo_file_image.dart';

/// A reusable logo widget that can display SVG or image files
/// Falls back to the default app logo SVG if no custom logo is provided
class AppLogoWidget extends StatelessWidget {

  const AppLogoWidget({
    super.key,
    this.logoPath,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.backgroundColor,
    this.borderRadius,
    this.showBorder = false,
  });
  final String? logoPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final logoWidth = width ?? 96.0;
    final logoHeight = height ?? 96.0;

    // If no custom logo path provided, use default SVG
    if (logoPath == null || logoPath!.isEmpty) {
      return _buildDefaultLogo(logoWidth, logoHeight);
    }

    final isCloudUrl = logoPath!.startsWith('http');
    final isSvg = logoPath!.toLowerCase().endsWith('.svg');

    // On web, dart:io files do not exist. Cloud URLs can still load
    // over the network, local paths fall back to the default logo.
    if (kIsWeb && isCloudUrl) {
      if (isSvg) {
        return SvgPicture.network(
          logoPath!,
          width: logoWidth,
          height: logoHeight,
          fit: fit,
          placeholderBuilder: (context) =>
              _buildDefaultLogo(logoWidth, logoHeight),
        );
      }
      return Image.network(
        logoPath!,
        width: logoWidth,
        height: logoHeight,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildDefaultLogo(logoWidth, logoHeight),
      );
    }

    // For cloud URLs, show placeholders since we can't display them directly
    if (isCloudUrl) {
      return Container(
        width: logoWidth,
        height: logoHeight,
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: borderRadius,
          border: showBorder ? Border.all(color: Colors.grey.shade300) : null,
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.cloud,
              size: logoWidth * 0.4,
              color: Colors.blue.shade400,
            ),
            const SizedBox(height: 4),
            Text(
              isSvg ? 'SVG' : 'Logo',
              style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    // For local files, check if they exist. On web there is no local
    // file system, so the default logo is used instead. The file
    // handling itself lives behind a conditional import, so this file
    // never imports dart:io and compiles for web.
    if (kIsWeb) {
      return _buildDefaultLogo(logoWidth, logoHeight);
    }
    if (!localLogoFileExists(logoPath!)) {
      return _buildDefaultLogo(logoWidth, logoHeight);
    }

    Widget logoWidget;

    try {
      logoWidget = buildLocalLogoImage(
        logoPath: logoPath!,
        isSvg: isSvg,
        width: logoWidth,
        height: logoHeight,
        fit: fit,
        placeholderBuilder: (context) =>
            _buildDefaultLogo(logoWidth, logoHeight),
      );
    } catch (e) {
      logoWidget = _buildDefaultLogo(logoWidth, logoHeight);
    }

    return Container(
      width: logoWidth,
      height: logoHeight,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: borderRadius,
        border: showBorder ? Border.all(color: Colors.grey.shade300) : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.circular(8),
        child: logoWidget,
      ),
    );
  }

  Widget _buildDefaultLogo(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: backgroundColor ?? Colors.white,
        borderRadius: borderRadius,
        border: showBorder ? Border.all(color: Colors.grey.shade300) : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius ?? BorderRadius.circular(8),
        child: SvgPicture.string(
          kDefaultAppLogoSvg,
          width: width,
          height: height,
          fit: fit,
        ),
      ),
    );
}

/// A simplified logo widget for small spaces like drawer headers
class AppLogoSmall extends StatelessWidget {

  const AppLogoSmall({
    super.key,
    this.logoPath,
    this.size = 40.0,
    this.backgroundColor,
  });
  final String? logoPath;
  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => AppLogoWidget(
      logoPath: logoPath,
      width: size,
      height: size,
      backgroundColor: backgroundColor ?? Colors.white24,
      borderRadius: BorderRadius.circular(8),
      showBorder: true,
    );
}

/// A logo widget specifically for splash screens
class AppLogoSplash extends StatelessWidget {

  const AppLogoSplash({
    super.key,
    this.logoPath,
    this.size = 96.0,
    this.backgroundColor,
  });
  final String? logoPath;
  final double size;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) => AppLogoWidget(
      logoPath: logoPath,
      width: size,
      height: size,
      backgroundColor: backgroundColor ?? Colors.white.withOpacity(0.08),
      borderRadius: BorderRadius.circular(16),
      showBorder: true,
    );
}

/// A reactive logo widget that automatically updates when business logo changes
class AppLogoReactive extends StatefulWidget {

  const AppLogoReactive({super.key, this.size = 96.0, this.backgroundColor});
  final double size;
  final Color? backgroundColor;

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
  Widget build(BuildContext context) => AppLogoWidget(
      logoPath: logoPath.isNotEmpty ? logoPath : null,
      width: widget.size,
      height: widget.size,
      backgroundColor: widget.backgroundColor,
      borderRadius: BorderRadius.circular(16),
      showBorder: true,
    );
}
