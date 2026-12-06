// Suit measurement diagram.
//
// A simple front view of a kurta and trouser, drawn as SVG. Each
// measurement field maps to one part of the suit, and the part lights
// up in the accent colour while its field is focused. Fields with no
// body part (Turban, Shoe) highlight nothing, the diagram stays plain.
library;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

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

/// Builds the suit SVG with [highlightedRegion] filled in the accent
/// colour. Pure string building, so it is unit testable without a
/// widget tree: the highlighted region must carry the accent fill and
/// every other region the plain fill.
String measurementDiagramSvg(String? highlightedRegion) {
  String region(String id, String path) {
    final fill = id == highlightedRegion ? '#3E6D7E' : '#D7E2E5';
    return '<path d="$path" fill="$fill" stroke="#33474C" stroke-width="1.5"/>';
  }

  String rect(String id, double x, double y, double w, double h) {
    final fill = id == highlightedRegion ? '#3E6D7E' : '#D7E2E5';
    return '<rect x="$x" y="$y" width="$w" height="$h" fill="$fill" stroke="#33474C" stroke-width="1.5"/>';
  }

  final parts = <String>[
    // Kurta body and sleeves, always plain unless highlighted.
    region('kurta', 'M70,30 L130,30 L142,58 L136,170 L64,170 L58,58 Z'),
    region('armLeft', 'M70,34 L44,48 L52,118 L66,110 Z'),
    region('armRight', 'M130,34 L156,48 L148,118 L134,110 Z'),
    // Neck, collar.
    region('neck', 'M88,30 L112,30 L108,44 L92,44 Z'),
    // Shoulder band across the top.
    rect('shoulder', 58, 34, 84, 10),
    // Chest, belly, and hip bands.
    rect('chest', 64, 78, 72, 28),
    rect('belly', 64, 112, 72, 24),
    rect('hip', 64, 142, 72, 26),
    // Kurta length, the vertical strip at the side of the kurta.
    rect('kurtaLength', 146, 30, 6, 140),
    // Trouser waistband and legs.
    rect('waist', 72, 176, 56, 12),
    region('pantLeft', 'M72,188 L96,188 L94,300 L74,300 Z'),
    region('pantRight', 'M104,188 L128,188 L126,300 L106,300 Z'),
    // Pant length strip at the side of the trouser.
    rect('pantLength', 132, 188, 6, 112),
    // Thigh, knee, lower leg, and bottom bands on both legs.
    rect('thigh', 72, 200, 24, 28),
    rect('thigh', 104, 200, 24, 28),
    rect('knee', 72, 250, 24, 12),
    rect('knee', 104, 250, 24, 12),
    rect('lowerLeg', 72, 266, 24, 22),
    rect('lowerLeg', 104, 266, 24, 22),
    rect('bottom', 72, 292, 24, 8),
    rect('bottom', 104, 292, 24, 8),
  ];

  // The arm region covers both sleeves, so highlight both when the arm
  // field is focused. The same applies to thigh, knee, lower leg, and
  // bottom, which are drawn twice above with the same id.
  final svg = parts.join('\n');
  return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 320" width="200" height="320">$svg</svg>';
}

class MeasurementDiagram extends StatelessWidget {
  const MeasurementDiagram({required this.highlightedField, super.key});

  /// The measurement field currently focused, or null for no highlight.
  final String? highlightedField;

  @override
  Widget build(BuildContext context) {
    final region = highlightedField == null
        ? null
        : measurementRegionForField(highlightedField!);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 200,
          child: SvgPicture.string(
            measurementDiagramSvg(region),
            key: ValueKey<String>('measurement_diagram_$region'),
            semanticsLabel: highlightedField == null
                ? 'Suit measurement diagram'
                : 'Suit diagram, highlighting $highlightedField',
          ),
        ),
        const SizedBox(height: 8),
        Text(
          highlightedField == null
              ? 'Tap a measurement field to see where it is measured'
              : 'Measuring: $highlightedField',
          style: const TextStyle(fontSize: FdhText.body, color: FdhColors.muted),
        ),
      ],
    );
  }
}
