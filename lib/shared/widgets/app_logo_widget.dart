import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../assets/fdh_svg.dart';
import '../services/core/settings_service.dart';

/// A reusable logo widget that can display SVG or image files
/// Falls back to the default app logo SVG if no custom logo is provided
class AppLogoWidget extends StatelessWidget {
  final String? logoPath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Color? backgroundColor;
  final BorderRadius? borderRadius;
  final bool showBorder;

  const AppLogoWidget({
    Key? key,
    this.logoPath,
    this.width,
    this.height,
    this.fit = BoxFit.contain,
    this.backgroundColor,
    this.borderRadius,
    this.showBorder = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final double logoWidth = width ?? 96.0;
    final double logoHeight = height ?? 96.0;

    // If no custom logo path provided, use default SVG
    if (logoPath == null || logoPath!.isEmpty) {
      return _buildDefaultLogo(logoWidth, logoHeight);
    }

    final bool isCloudUrl = logoPath!.startsWith('http');
    final bool isSvg = logoPath!.toLowerCase().endsWith('.svg');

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

    // For local files, check if they exist
    final File logoFile = File(logoPath!);
    final bool exists = logoFile.existsSync();

    if (!exists) {
      return _buildDefaultLogo(logoWidth, logoHeight);
    }

    Widget logoWidget;

    if (isSvg) {
      try {
        logoWidget = SvgPicture.file(
          logoFile,
          width: logoWidth,
          height: logoHeight,
          fit: fit,
          placeholderBuilder: (context) =>
              _buildDefaultLogo(logoWidth, logoHeight),
        );
      } catch (e) {
        logoWidget = _buildDefaultLogo(logoWidth, logoHeight);
      }
    } else {
      logoWidget = Image.file(
        logoFile,
        width: logoWidth,
        height: logoHeight,
        fit: fit,
        errorBuilder: (_, __, ___) => _buildDefaultLogo(logoWidth, logoHeight),
      );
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

  Widget _buildDefaultLogo(double width, double height) {
    return Container(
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
}

/// A simplified logo widget for small spaces like drawer headers
class AppLogoSmall extends StatelessWidget {
  final String? logoPath;
  final double size;
  final Color? backgroundColor;

  const AppLogoSmall({
    Key? key,
    this.logoPath,
    this.size = 40.0,
    this.backgroundColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AppLogoWidget(
      logoPath: logoPath,
      width: size,
      height: size,
      backgroundColor: backgroundColor ?? Colors.white24,
      borderRadius: BorderRadius.circular(8),
      showBorder: true,
    );
  }
}

/// A logo widget specifically for splash screens
class AppLogoSplash extends StatelessWidget {
  final String? logoPath;
  final double size;
  final Color? backgroundColor;

  const AppLogoSplash({
    Key? key,
    this.logoPath,
    this.size = 96.0,
    this.backgroundColor,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AppLogoWidget(
      logoPath: logoPath,
      width: size,
      height: size,
      backgroundColor: backgroundColor ?? Colors.white.withOpacity(0.08),
      borderRadius: BorderRadius.circular(16),
      showBorder: true,
    );
  }
}

/// A reactive logo widget that automatically updates when business logo changes
class AppLogoReactive extends StatefulWidget {
  final double size;
  final Color? backgroundColor;

  const AppLogoReactive({Key? key, this.size = 96.0, this.backgroundColor})
    : super(key: key);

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
  Widget build(BuildContext context) {
    return AppLogoWidget(
      logoPath: logoPath.isNotEmpty ? logoPath : null,
      width: widget.size,
      height: widget.size,
      backgroundColor: widget.backgroundColor,
      borderRadius: BorderRadius.circular(16),
      showBorder: true,
    );
  }
}
