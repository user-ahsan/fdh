import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

bool localLogoFileExists(String logoPath) => File(logoPath).existsSync();

Widget buildLocalLogoImage({
  required String logoPath,
  required bool isSvg,
  required double width,
  required double height,
  required BoxFit fit,
  required Widget Function(BuildContext) placeholderBuilder,
}) {
  final logoFile = File(logoPath);
  if (isSvg) {
    return SvgPicture.file(
      logoFile,
      width: width,
      height: height,
      fit: fit,
      placeholderBuilder: placeholderBuilder,
    );
  }
  return Image.file(
    logoFile,
    width: width,
    height: height,
    fit: fit,
    errorBuilder: (context, _, __) => placeholderBuilder(context),
  );
}
