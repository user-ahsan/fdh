// Proper WhatsApp glyph, drawn from the WhatsApp brand shape, not a
// generic chat bubble and not an emoji. The glyph is drawn with a
// CustomPainter so it needs no image asset and scales cleanly. The
// handset is cut out of the bubble with a destination-out blend, so the
// glyph reads correctly on any background, light or dark.
library;

import 'package:flutter/material.dart';

import '../constants/app_theme.dart';

/// WhatsApp speech bubble with a phone handset cut out of it.
class WhatsAppIcon extends StatelessWidget {
  const WhatsAppIcon({
    super.key,
    this.size = 28,
    this.color = FdhColors.whatsApp,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size, size), painter: _WhatsAppPainter(color));
}

class _WhatsAppPainter extends CustomPainter {
  _WhatsAppPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.save();
    canvas.scale(scale, scale);

    final bubblePaint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Draw the bubble into a layer so the handset can be cut out of it.
    canvas.saveLayer(const Rect.fromLTWH(0, 0, 24, 24), Paint());
    canvas.drawCircle(const Offset(12, 11.5), 9.5, bubblePaint);
    final tail = Path()
      ..moveTo(5.5, 17.0)
      ..lineTo(3.0, 21.5)
      ..lineTo(8.5, 19.0)
      ..close();
    canvas.drawPath(tail, bubblePaint);

    final cutout = Paint()..blendMode = BlendMode.dstOut;
    canvas.drawPath(_handsetPath(), cutout);
    canvas.restore();
    canvas.restore();
  }

  // Phone handset shape, sized for the 24 by 24 box.
  Path _handsetPath() => Path()
    ..moveTo(9.2, 7.0)
    ..cubicTo(8.4, 7.0, 7.6, 7.8, 7.6, 8.7)
    ..cubicTo(7.6, 10.0, 8.6, 12.2, 10.4, 14.0)
    ..cubicTo(12.2, 15.8, 14.4, 16.8, 15.7, 16.8)
    ..cubicTo(16.6, 16.8, 17.4, 16.0, 17.4, 15.2)
    ..cubicTo(17.4, 14.7, 17.0, 14.3, 16.6, 14.1)
    ..lineTo(15.6, 13.6)
    ..cubicTo(15.2, 13.4, 14.7, 13.6, 14.5, 14.0)
    ..lineTo(14.1, 14.7)
    ..cubicTo(13.4, 14.3, 12.3, 13.6, 11.4, 12.7)
    ..cubicTo(10.5, 11.8, 9.8, 10.7, 9.4, 10.0)
    ..lineTo(10.1, 9.6)
    ..cubicTo(10.5, 9.4, 10.7, 8.9, 10.5, 8.5)
    ..lineTo(10.0, 7.5)
    ..cubicTo(9.8, 7.1, 9.5, 7.0, 9.2, 7.0)
    ..close();

  @override
  bool shouldRepaint(covariant _WhatsAppPainter oldDelegate) =>
      oldDelegate.color != color;
}
