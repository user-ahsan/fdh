import 'package:flutter/material.dart';

bool localLogoFileExists(String logoPath) => false;

Widget buildLocalLogoImage({
  required String logoPath,
  required bool isSvg,
  required double width,
  required double height,
  required BoxFit fit,
  required Widget Function(BuildContext) placeholderBuilder,
}) {
  return Builder(builder: placeholderBuilder);
}
