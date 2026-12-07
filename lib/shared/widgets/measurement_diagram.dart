// Suit measurement diagram.
//
// Interactive 3D tailored dress-form and suit model rendered with a
// perspective-projected 3D mesh CustomPainter. Drag to rotate 360 degrees.
// Each measurement field maps to one part of the suit, which lights up in
// the accent colour with a 3D measuring-tape ring or dimension bar while
// its field is focused.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../constants/app_theme.dart';

/// Maps a measurement field name to a diagram region id, or null when
/// the field has no body part on the diagram.
String? measurementRegionForField(String field) {
  switch (field) {
    case 'Neck':
      return 'neck';
    case 'Shoulder':
      return 'shoulder';
    case 'Arm':
      return 'arm';
    case 'Chest':
    case 'Crossback':
      return 'chest';
    case 'Belly':
      return 'belly';
    case 'Hip':
      return 'hip';
    case 'Sherwani Length':
    case 'Coat Length':
    case 'Waistcoat Length':
    case 'Kurta Length':
      return 'kurtaLength';
    case 'Length':
      return 'pantLength';
    case 'Waist':
      return 'waist';
    case 'Thigh':
      return 'thigh';
    case 'Knee':
      return 'knee';
    case 'Lower leg':
      return 'lowerLeg';
    case 'Bottom':
      return 'bottom';
    default:
      return null;
  }
}

/// Builds a 3D-shaded suit SVG with [highlightedRegion] lit in the
/// accent colour. Kept as a pure string builder for unit tests.
String measurementDiagramSvg(String? highlightedRegion) {
  final hasHighlight = highlightedRegion != null;

  String regionFill(String id) =>
      id == highlightedRegion ? 'url(#activeGrad)' : 'url(#bodyGrad)';

  String regionStroke(String id) =>
      id == highlightedRegion ? '#80DEEA' : '#33474C';

  String regionPath(String id, String d, {bool plainOnly = false}) {
    final active = !plainOnly && id == highlightedRegion;
    final fill = active ? 'url(#activeGrad)' : 'url(#bodyGrad)';
    final stroke = active ? '#80DEEA' : '#33474C';
    final sw = active ? '1.8' : '1.1';
    return '<path d="$d" fill="$fill" stroke="$stroke" stroke-width="$sw" stroke-linejoin="round"/>';
  }

  final activeDefs = hasHighlight
      ? '''
    <linearGradient id="activeGrad" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#294D5A"/>
      <stop offset="35%" stop-color="#3E6D7E"/>
      <stop offset="65%" stop-color="#5B8FA3"/>
      <stop offset="100%" stop-color="#294D5A"/>
    </linearGradient>'''
      : '';

  return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 340" width="240" height="340">
  <defs>
    <linearGradient id="bodyGrad" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#9FB1B8"/>
      <stop offset="28%" stop-color="#D7E2E5"/>
      <stop offset="52%" stop-color="#EDF3F5"/>
      <stop offset="78%" stop-color="#C8D6DA"/>
      <stop offset="100%" stop-color="#8FA3AB"/>
    </linearGradient>$activeDefs
  </defs>
  ${regionPath('kurta', 'M84,40 Q120,34 156,40 L160,82 L156,142 L162,186 Q120,192 78,186 L84,142 L80,82 Z', plainOnly: true)}
  ${regionPath('arm', 'M84,40 L58,76 L46,136 L64,142 L80,82 Z')}
  ${regionPath('arm', 'M156,40 L182,76 L194,136 L176,142 L160,82 Z')}
  ${regionPath('neck', 'M102,30 Q120,36 138,30 L141,42 Q120,49 99,42 Z')}
  ${regionPath('shoulder', 'M84,40 Q120,35 156,40 L158,51 Q120,46 82,51 Z')}
  ${regionPath('chest', 'M81,74 Q120,82 159,74 L157,100 Q120,108 83,100 Z')}
  ${regionPath('belly', 'M84,106 Q120,113 156,106 L156,132 Q120,139 84,132 Z')}
  ${regionPath('hip', 'M83,140 Q120,147 157,140 L161,176 Q120,183 79,176 Z')}
  ${regionPath('waist', 'M86,192 Q120,198 154,192 L153,205 Q120,211 87,205 Z')}
  ${regionPath('thigh', 'M87,210 L117,211 L116,240 L87,240 Z')}
  ${regionPath('thigh', 'M123,211 L153,210 L153,240 L124,240 Z')}
  ${regionPath('knee', 'M88,252 L116,252 L115,268 L88,268 Z')}
  ${regionPath('knee', 'M124,252 L152,252 L152,268 L125,268 Z')}
  ${regionPath('lowerLeg', 'M88,274 L115,274 L114,302 L88,302 Z')}
  ${regionPath('lowerLeg', 'M125,274 L152,274 L152,302 L126,302 Z')}
  ${regionPath('bottom', 'M88,306 L114,306 L114,317 L88,317 Z')}
  ${regionPath('bottom', 'M126,306 L152,306 L152,317 L126,317 Z')}
  <rect x="172" y="38" width="5" height="148" rx="2.5" fill="${regionFill('kurtaLength')}" stroke="${regionStroke('kurtaLength')}"/>
  <rect x="164" y="192" width="5" height="125" rx="2.5" fill="${regionFill('pantLength')}" stroke="${regionStroke('pantLength')}"/>
</svg>''';
}

class MeasurementDiagram extends StatefulWidget {
  const MeasurementDiagram({required this.highlightedField, super.key});

  /// The measurement field currently focused, or null for no highlight.
  final String? highlightedField;

  @override
  State<MeasurementDiagram> createState() => _MeasurementDiagramState();
}

class _MeasurementDiagramState extends State<MeasurementDiagram> {
  // Slight initial 3/4 angle so the 3D depth is immediately visible.
  static const double _defaultYaw = 0.28;
  static const double _defaultPitch = 0.10;

  double _yaw = _defaultYaw;
  double _pitch = _defaultPitch;

  bool get _isRotated =>
      (_yaw - _defaultYaw).abs() > 0.05 || (_pitch - _defaultPitch).abs() > 0.05;

  @override
  Widget build(BuildContext context) {
    final region = widget.highlightedField == null
        ? null
        : measurementRegionForField(widget.highlightedField!);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.topRight,
          children: [
            GestureDetector(
              onPanUpdate: (details) {
                setState(() {
                  _yaw += details.delta.dx * 0.012;
                  _pitch = (_pitch + details.delta.dy * 0.008).clamp(-0.55, 0.55);
                });
              },
              child: SizedBox(
                width: 240,
                height: 240,
                child: CustomPaint(
                  key: ValueKey<String>('measurement_diagram_$region'),
                  painter: _Suit3dPainter(
                    highlightedRegion: region,
                    yaw: _yaw,
                    pitch: _pitch,
                  ),
                  child: Semantics(
                    label: widget.highlightedField == null
                        ? 'Interactive 3D suit measurement model'
                        : 'Interactive 3D suit model, highlighting ${widget.highlightedField}',
                  ),
                ),
              ),
            ),
            if (_isRotated)
              IconButton(
                tooltip: 'Reset 3D view',
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                color: FdhColors.muted,
                onPressed: () {
                  setState(() {
                    _yaw = _defaultYaw;
                    _pitch = _defaultPitch;
                  });
                },
                icon: const Icon(Icons.threesixty),
              ),
          ],
        ),
        const SizedBox(height: 6),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: widget.highlightedField != null
                ? const Color(0xFF3E6D7E).withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: widget.highlightedField != null
                  ? const Color(0xFF80DEEA).withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.highlightedField != null) ...[
                const Icon(
                  Icons.straighten,
                  size: 16,
                  color: Color(0xFF80DEEA),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  widget.highlightedField == null
                      ? 'Tap a measurement field to see where it is measured'
                      : 'Measuring: ${widget.highlightedField}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: FdhText.body,
                    fontWeight: widget.highlightedField != null
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: widget.highlightedField != null
                        ? const Color(0xFFE0F7FA)
                        : FdhColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Drag model to rotate 3D',
          style: TextStyle(
            fontSize: 11,
            color: FdhColors.muted.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);
  final double x;
  final double y;
  final double z;

  _Vec3 operator -(_Vec3 other) => _Vec3(x - other.x, y - other.y, z - other.z);

  _Vec3 cross(_Vec3 other) => _Vec3(
        y * other.z - z * other.y,
        z * other.x - x * other.z,
        x * other.y - y * other.x,
      );

  double dot(_Vec3 other) => x * other.x + y * other.y + z * other.z;

  _Vec3 normalized() {
    final len = math.sqrt(x * x + y * y + z * z);
    if (len < 1e-6) return const _Vec3(0, 0, 1);
    return _Vec3(x / len, y / len, z / len);
  }
}

class _Face3d {
  _Face3d({
    required this.points,
    required this.depth,
    required this.color,
    required this.strokeColor,
    required this.strokeWidth,
  });

  final List<Offset> points;
  final double depth;
  final Color color;
  final Color strokeColor;
  final double strokeWidth;
}

class _Line3d {
  _Line3d({
    required this.a,
    required this.b,
    required this.depth,
    required this.color,
    required this.width,
  });

  final Offset a;
  final Offset b;
  final double depth;
  final Color color;
  final double width;
}

class _Suit3dPainter extends CustomPainter {
  _Suit3dPainter({
    required this.highlightedRegion,
    required this.yaw,
    required this.pitch,
  });

  final String? highlightedRegion;
  final double yaw;
  final double pitch;

  static const _lightDir = _Vec3(-0.42, -0.55, 0.72);
  static const _baseCloth = Color(0xFFD7E2E5);
  static const _standColor = Color(0xFF566B72);
  static const _activeCloth = Color(0xFF3E6D7E);
  static const _tapeColor = Color(0xFF80DEEA);

  _Vec3 _rotate(_Vec3 p) {
    final cy = math.cos(yaw);
    final sy = math.sin(yaw);
    final x1 = p.x * cy + p.z * sy;
    final z1 = -p.x * sy + p.z * cy;

    final cp = math.cos(pitch);
    final sp = math.sin(pitch);
    final y2 = p.y * cp - z1 * sp;
    final z2 = p.y * sp + z1 * cp;
    return _Vec3(x1, y2, z2);
  }

  Offset _project(_Vec3 r, Size size) {
    const focal = 4.2;
    final scale = (size.height * 0.36) * (focal / (focal - r.z));
    return Offset(size.width / 2 + r.x * scale, size.height / 2 + r.y * scale);
  }

  Color _shade(Color base, _Vec3 normal, {bool isHighlighted = false}) {
    final light = _lightDir.normalized();
    final ndotl = normal.dot(light).clamp(-1.0, 1.0);
    final intensity = (0.52 + 0.48 * ndotl.clamp(0.0, 1.0)).clamp(0.28, 1.0);
    final rim = (1.0 - normal.z.abs()).clamp(0.0, 1.0);
    final shaded = Color.lerp(
      const Color(0xFF1A262A),
      base,
      intensity,
    )!;
    if (!isHighlighted) return shaded;
    return Color.lerp(shaded, _tapeColor, rim * 0.25 + 0.08)!;
  }

  void _addFrustum({
    required List<_Face3d> faces,
    required Size size,
    required double yTop,
    required double yBot,
    required double rxTop,
    required double rzTop,
    required double rxBot,
    required double rzBot,
    required Color baseColor,
    required bool isHighlighted,
    double xOffset = 0,
    double xTiltBot = 0,
    int segments = 16,
  }) {
    for (int i = 0; i < segments; i++) {
      final a0 = (i / segments) * math.pi * 2;
      final a1 = ((i + 1) / segments) * math.pi * 2;

      final p00 = _rotate(
        _Vec3(xOffset + math.cos(a0) * rxTop, yTop, math.sin(a0) * rzTop),
      );
      final p01 = _rotate(
        _Vec3(xOffset + math.cos(a1) * rxTop, yTop, math.sin(a1) * rzTop),
      );
      final p11 = _rotate(
        _Vec3(
          xOffset + xTiltBot + math.cos(a1) * rxBot,
          yBot,
          math.sin(a1) * rzBot,
        ),
      );
      final p10 = _rotate(
        _Vec3(
          xOffset + xTiltBot + math.cos(a0) * rxBot,
          yBot,
          math.sin(a0) * rzBot,
        ),
      );

      final normal = (p01 - p00).cross(p10 - p00).normalized();
      // Back-face culling in view space (camera looks towards -Z, viewer at +Z).
      if (normal.z <= -0.15) continue;

      final depth = (p00.z + p01.z + p11.z + p10.z) / 4.0;
      faces.add(
        _Face3d(
          points: [
            _project(p00, size),
            _project(p01, size),
            _project(p11, size),
            _project(p10, size),
          ],
          depth: depth,
          color: _shade(baseColor, normal, isHighlighted: isHighlighted),
          strokeColor: isHighlighted
              ? _tapeColor.withValues(alpha: 0.45)
              : const Color(0xFF2B3C42).withValues(alpha: 0.25),
          strokeWidth: isHighlighted ? 0.9 : 0.5,
        ),
      );
    }
  }

  void _addTapeRing({
    required List<_Line3d> lines,
    required Size size,
    required double y,
    required double rx,
    required double rz,
    double xOffset = 0,
    int segments = 24,
  }) {
    for (int i = 0; i < segments; i++) {
      if (i.isOdd) continue; // dashed 3D measuring tape
      final a0 = (i / segments) * math.pi * 2;
      final a1 = ((i + 0.75) / segments) * math.pi * 2;
      final p0 = _rotate(_Vec3(xOffset + math.cos(a0) * rx, y, math.sin(a0) * rz));
      final p1 = _rotate(_Vec3(xOffset + math.cos(a1) * rx, y, math.sin(a1) * rz));
      lines.add(
        _Line3d(
          a: _project(p0, size),
          b: _project(p1, size),
          depth: (p0.z + p1.z) / 2.0,
          color: _tapeColor,
          width: 2.6,
        ),
      );
    }
  }

  void _addTapeSegment({
    required List<_Line3d> lines,
    required Size size,
    required _Vec3 start,
    required _Vec3 end,
  }) {
    final p0 = _rotate(start);
    final p1 = _rotate(end);
    lines.add(
      _Line3d(
        a: _project(p0, size),
        b: _project(p1, size),
        depth: (p0.z + p1.z) / 2.0,
        color: _tapeColor,
        width: 2.6,
      ),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Ground shadow ellipse
    final shadowPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.black.withValues(alpha: 0.35),
          Colors.black.withValues(alpha: 0.0),
        ],
      ).createShader(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height * 0.94),
          width: size.width * 0.45,
          height: 16,
        ),
      );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.94),
        width: size.width * 0.45,
        height: 16,
      ),
      shadowPaint,
    );

    final faces = <_Face3d>[];
    final lines = <_Line3d>[];

    bool active(String id) => highlightedRegion == id;
    Color colorFor(String id) => active(id) ? _activeCloth : _baseCloth;

    // 1. Dress-form finial & neck stand
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -1.16,
      yBot: -1.07,
      rxTop: 0.06,
      rzTop: 0.06,
      rxBot: 0.05,
      rzBot: 0.05,
      baseColor: _standColor,
      isHighlighted: false,
      segments: 12,
    );
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -1.07,
      yBot: -0.94,
      rxTop: 0.11,
      rzTop: 0.10,
      rxBot: 0.15,
      rzBot: 0.12,
      baseColor: _standColor,
      isHighlighted: false,
      segments: 14,
    );

    // 2. Mandarin collar / Neck
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.94,
      yBot: -0.84,
      rxTop: 0.16,
      rzTop: 0.13,
      rxBot: 0.19,
      rzBot: 0.15,
      baseColor: colorFor('neck'),
      isHighlighted: active('neck'),
    );

    // 3. Shoulder yoke
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.84,
      yBot: -0.68,
      rxTop: 0.22,
      rzTop: 0.15,
      rxBot: 0.42,
      rzBot: 0.20,
      baseColor: colorFor('shoulder'),
      isHighlighted: active('shoulder'),
    );

    // 4. Chest
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.68,
      yBot: -0.40,
      rxTop: 0.40,
      rzTop: 0.21,
      rxBot: 0.37,
      rzBot: 0.21,
      baseColor: colorFor('chest'),
      isHighlighted: active('chest'),
    );

    // 5. Belly
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.40,
      yBot: -0.14,
      rxTop: 0.37,
      rzTop: 0.21,
      rxBot: 0.35,
      rzBot: 0.20,
      baseColor: colorFor('belly'),
      isHighlighted: active('belly'),
    );

    // 6. Hip / Lower Kurta
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.14,
      yBot: 0.16,
      rxTop: 0.35,
      rzTop: 0.20,
      rxBot: 0.40,
      rzBot: 0.22,
      baseColor: colorFor('hip'),
      isHighlighted: active('hip'),
    );

    // 7. Arms / Sleeves (left & right)
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.74,
      yBot: -0.05,
      rxTop: 0.11,
      rzTop: 0.11,
      rxBot: 0.085,
      rzBot: 0.085,
      xOffset: -0.44,
      xTiltBot: -0.12,
      baseColor: colorFor('arm'),
      isHighlighted: active('arm'),
      segments: 12,
    );
    _addFrustum(
      faces: faces,
      size: size,
      yTop: -0.74,
      yBot: -0.05,
      rxTop: 0.11,
      rzTop: 0.11,
      rxBot: 0.085,
      rzBot: 0.085,
      xOffset: 0.44,
      xTiltBot: 0.12,
      baseColor: colorFor('arm'),
      isHighlighted: active('arm'),
      segments: 12,
    );

    // 8. Trouser Waistband
    _addFrustum(
      faces: faces,
      size: size,
      yTop: 0.17,
      yBot: 0.28,
      rxTop: 0.34,
      rzTop: 0.19,
      rxBot: 0.34,
      rzBot: 0.19,
      baseColor: colorFor('waist'),
      isHighlighted: active('waist'),
    );

    // 9. Trouser Legs: Thigh, Knee, Lower Leg, Bottom (left & right)
    for (final side in [-1.0, 1.0]) {
      final xOff = side * 0.175;
      _addFrustum(
        faces: faces,
        size: size,
        yTop: 0.28,
        yBot: 0.56,
        rxTop: 0.145,
        rzTop: 0.145,
        rxBot: 0.125,
        rzBot: 0.125,
        xOffset: xOff,
        baseColor: colorFor('thigh'),
        isHighlighted: active('thigh'),
        segments: 12,
      );
      _addFrustum(
        faces: faces,
        size: size,
        yTop: 0.56,
        yBot: 0.72,
        rxTop: 0.125,
        rzTop: 0.125,
        rxBot: 0.115,
        rzBot: 0.115,
        xOffset: xOff,
        baseColor: colorFor('knee'),
        isHighlighted: active('knee'),
        segments: 12,
      );
      _addFrustum(
        faces: faces,
        size: size,
        yTop: 0.72,
        yBot: 0.96,
        rxTop: 0.115,
        rzTop: 0.115,
        rxBot: 0.10,
        rzBot: 0.10,
        xOffset: xOff,
        baseColor: colorFor('lowerLeg'),
        isHighlighted: active('lowerLeg'),
        segments: 12,
      );
      _addFrustum(
        faces: faces,
        size: size,
        yTop: 0.96,
        yBot: 1.06,
        rxTop: 0.10,
        rzTop: 0.10,
        rxBot: 0.095,
        rzBot: 0.095,
        xOffset: xOff,
        baseColor: colorFor('bottom'),
        isHighlighted: active('bottom'),
        segments: 12,
      );
    }

    // 10. 3D Measuring-Tape Rings / Dimension Bars for the focused field
    switch (highlightedRegion) {
      case 'neck':
        _addTapeRing(lines: lines, size: size, y: -0.89, rx: 0.195, rz: 0.16);
      case 'shoulder':
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(-0.42, -0.76, 0.18),
          end: const _Vec3(0.42, -0.76, 0.18),
        );
      case 'arm':
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.48, -0.74, 0.08),
          end: const _Vec3(0.60, -0.05, 0.08),
        );
      case 'chest':
        _addTapeRing(lines: lines, size: size, y: -0.54, rx: 0.415, rz: 0.235);
      case 'belly':
        _addTapeRing(lines: lines, size: size, y: -0.27, rx: 0.385, rz: 0.225);
      case 'hip':
        _addTapeRing(lines: lines, size: size, y: 0.02, rx: 0.405, rz: 0.235);
      case 'kurtaLength':
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.64, -0.84, 0.0),
          end: const _Vec3(0.64, 0.16, 0.0),
        );
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.58, -0.84, 0.0),
          end: const _Vec3(0.70, -0.84, 0.0),
        );
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.58, 0.16, 0.0),
          end: const _Vec3(0.70, 0.16, 0.0),
        );
      case 'waist':
        _addTapeRing(lines: lines, size: size, y: 0.22, rx: 0.365, rz: 0.215);
      case 'pantLength':
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.46, 0.17, 0.0),
          end: const _Vec3(0.46, 1.06, 0.0),
        );
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.40, 0.17, 0.0),
          end: const _Vec3(0.52, 0.17, 0.0),
        );
        _addTapeSegment(
          lines: lines,
          size: size,
          start: const _Vec3(0.40, 1.06, 0.0),
          end: const _Vec3(0.52, 1.06, 0.0),
        );
      case 'thigh':
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.42,
          rx: 0.155,
          rz: 0.155,
          xOffset: -0.175,
        );
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.42,
          rx: 0.155,
          rz: 0.155,
          xOffset: 0.175,
        );
      case 'knee':
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.64,
          rx: 0.14,
          rz: 0.14,
          xOffset: -0.175,
        );
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.64,
          rx: 0.14,
          rz: 0.14,
          xOffset: 0.175,
        );
      case 'lowerLeg':
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.84,
          rx: 0.125,
          rz: 0.125,
          xOffset: -0.175,
        );
        _addTapeRing(
          lines: lines,
          size: size,
          y: 0.84,
          rx: 0.125,
          rz: 0.125,
          xOffset: 0.175,
        );
      case 'bottom':
        _addTapeRing(
          lines: lines,
          size: size,
          y: 1.01,
          rx: 0.115,
          rz: 0.115,
          xOffset: -0.175,
        );
        _addTapeRing(
          lines: lines,
          size: size,
          y: 1.01,
          rx: 0.115,
          rz: 0.115,
          xOffset: 0.175,
        );
      default:
        break;
    }

    // Painter's algorithm: sort faces and tape lines by depth (back-to-front).
    final drawables = <({double depth, VoidCallback draw})>[
      for (final f in faces)
        (
          depth: f.depth,
          draw: () {
            final path = Path()..addPolygon(f.points, true);
            canvas.drawPath(path, Paint()..color = f.color);
            canvas.drawPath(
              path,
              Paint()
                ..color = f.strokeColor
                ..style = PaintingStyle.stroke
                ..strokeWidth = f.strokeWidth,
            );
          },
        ),
      for (final l in lines)
        (
          depth: l.depth + 0.02,
          draw: () {
            canvas.drawLine(
              l.a,
              l.b,
              Paint()
                ..color = l.color.withValues(alpha: 0.3)
                ..strokeWidth = l.width * 2.2
                ..strokeCap = StrokeCap.round,
            );
            canvas.drawLine(
              l.a,
              l.b,
              Paint()
                ..color = l.color
                ..strokeWidth = l.width
                ..strokeCap = StrokeCap.round,
            );
          },
        ),
    ]..sort((a, b) => a.depth.compareTo(b.depth));

    for (final item in drawables) {
      item.draw();
    }
  }

  @override
  bool shouldRepaint(covariant _Suit3dPainter oldDelegate) =>
      oldDelegate.highlightedRegion != highlightedRegion ||
      oldDelegate.yaw != yaw ||
      oldDelegate.pitch != pitch;
}
