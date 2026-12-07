// Suit measurement diagram.
//
// A 3D-shaded tailored dress-form and suit front view, drawn as SVG. Each
// measurement field maps to one part of the suit, and that part lights up
// in the accent colour with a 3D measuring-tape overlay while its field is
// focused. Fields with no body part (Turban, Shoe) highlight nothing.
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

/// Builds the 3D-shaded suit SVG with [highlightedRegion] lit in the
/// accent colour and marked with a measuring-tape overlay. Pure string
/// building so it is unit testable without a widget tree: the highlighted
/// region carries `#3E6D7E` and the plain body carries `#D7E2E5`.
String measurementDiagramSvg(String? highlightedRegion) {
  final hasHighlight = highlightedRegion != null;

  String regionFill(String id) =>
      id == highlightedRegion ? 'url(#activeGrad)' : 'url(#bodyGrad)';

  String regionStroke(String id) =>
      id == highlightedRegion ? '#80DEEA' : '#33474C';

  double regionStrokeWidth(String id) => id == highlightedRegion ? 1.8 : 1.1;

  String regionPath(String id, String d, {bool plainOnly = false}) {
    final active = !plainOnly && id == highlightedRegion;
    final fill = active ? 'url(#activeGrad)' : 'url(#bodyGrad)';
    final stroke = active ? '#80DEEA' : '#33474C';
    final sw = active ? '1.8' : '1.1';
    return '<path d="$d" fill="$fill" stroke="$stroke" stroke-width="$sw" stroke-linejoin="round"/>';
  }

  // Only emit #3E6D7E inside activeGrad when a region is actually highlighted,
  // so plain SVGs (highlightedRegion == null) never contain #3E6D7E.
  final activeDefs = hasHighlight
      ? '''
    <linearGradient id="activeGrad" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#294D5A"/>
      <stop offset="35%" stop-color="#3E6D7E"/>
      <stop offset="65%" stop-color="#5B8FA3"/>
      <stop offset="100%" stop-color="#294D5A"/>
    </linearGradient>'''
      : '';

  final defs = '''
  <defs>
    <linearGradient id="bodyGrad" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#9FB1B8"/>
      <stop offset="28%" stop-color="#D7E2E5"/>
      <stop offset="52%" stop-color="#EDF3F5"/>
      <stop offset="78%" stop-color="#C8D6DA"/>
      <stop offset="100%" stop-color="#8FA3AB"/>
    </linearGradient>
    <linearGradient id="sleeveLeftGrad" x1="0%" y1="0%" x2="100%" y2="15%">
      <stop offset="0%" stop-color="#8FA3AB"/>
      <stop offset="45%" stop-color="#D7E2E5"/>
      <stop offset="100%" stop-color="#A8B9BF"/>
    </linearGradient>
    <linearGradient id="sleeveRightGrad" x1="0%" y1="15%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#A8B9BF"/>
      <stop offset="55%" stop-color="#D7E2E5"/>
      <stop offset="100%" stop-color="#8FA3AB"/>
    </linearGradient>
    <linearGradient id="standGrad" x1="0%" y1="0%" x2="100%" y2="0%">
      <stop offset="0%" stop-color="#43565C"/>
      <stop offset="50%" stop-color="#768D94"/>
      <stop offset="100%" stop-color="#33474C"/>
    </linearGradient>
    <radialGradient id="floorShadow" cx="50%" cy="50%" r="50%">
      <stop offset="0%" stop-color="#0B1315" stop-opacity="0.55"/>
      <stop offset="100%" stop-color="#0B1315" stop-opacity="0"/>
    </radialGradient>$activeDefs
  </defs>''';

  // 3D floor shadow + dress-form neck finial
  const baseAndForm = '''
  <ellipse cx="120" cy="326" rx="52" ry="8" fill="url(#floorShadow)"/>
  <rect x="115" y="6" width="10" height="8" rx="3" fill="url(#standGrad)" stroke="#243338" stroke-width="0.9"/>
  <ellipse cx="120" cy="6" rx="7" ry="2.5" fill="#768D94" stroke="#243338" stroke-width="0.8"/>
  <path d="M108,14 C108,14 109,28 103,32 L137,32 C131,28 132,14 132,14 Z" fill="url(#standGrad)" stroke="#243338" stroke-width="1"/>''';

  // Sleeves (both highlight on 'arm')
  final armActive = highlightedRegion == 'arm';
  final leftArmFill = armActive ? 'url(#activeGrad)' : 'url(#sleeveLeftGrad)';
  final rightArmFill = armActive ? 'url(#activeGrad)' : 'url(#sleeveRightGrad)';
  final armStroke = regionStroke('arm');
  final armSw = regionStrokeWidth('arm');

  final sleeves = '''
  <path d="M84,40 C72,44 64,54 58,76 L46,136 C45,141 49,144 55,144 L64,142 C68,141 70,136 73,118 L80,82 Z"
        fill="$leftArmFill" stroke="$armStroke" stroke-width="$armSw" stroke-linejoin="round"/>
  <path d="M156,40 C168,44 176,54 182,76 L194,136 C195,141 191,144 185,144 L176,142 C172,141 170,136 167,118 L160,82 Z"
        fill="$rightArmFill" stroke="$armStroke" stroke-width="$armSw" stroke-linejoin="round"/>
  <path d="M47,134 Q55,137 64,134" fill="none" stroke="#33474C" stroke-width="1" opacity="0.55"/>
  <path d="M193,134 Q185,137 176,134" fill="none" stroke="#33474C" stroke-width="1" opacity="0.55"/>''';

  // Kurta / Sherwani main 3D body
  final kurtaBody = '''
  ${regionPath('kurta', 'M84,40 Q120,34 156,40 L160,82 C156,104 154,120 156,142 L162,186 Q120,192 78,186 L84,142 C86,120 84,104 80,82 Z', plainOnly: true)}
  <!-- Subtle 3D chest contours, placket & buttons -->
  <path d="M120,44 L120,188" stroke="#4A6067" stroke-width="1.2" opacity="0.5"/>
  <path d="M116,44 L116,118 Q120,122 124,118 L124,44" fill="#FFFFFF" fill-opacity="0.18" stroke="#4A6067" stroke-width="0.9" opacity="0.7"/>
  <circle cx="120" cy="58" r="1.8" fill="#4A6067"/>
  <circle cx="120" cy="76" r="1.8" fill="#4A6067"/>
  <circle cx="120" cy="94" r="1.8" fill="#4A6067"/>
  <circle cx="120" cy="112" r="1.8" fill="#4A6067"/>
  <!-- 3D vertical torso shading crease -->
  <path d="M96,62 Q99,118 93,182" fill="none" stroke="#FFFFFF" stroke-width="1.2" opacity="0.28"/>
  <path d="M144,62 Q141,118 147,182" fill="none" stroke="#243338" stroke-width="1.1" opacity="0.18"/>''';

  // Highlightable torso regions (curved 3D bands)
  final torsoRegions = '''
  <!-- Mandarin collar / Neck -->
  ${regionPath('neck', 'M102,30 Q120,36 138,30 L141,42 Q120,49 99,42 Z')}
  <!-- Shoulder yoke -->
  ${regionPath('shoulder', 'M84,40 Q120,35 156,40 L158,51 Q120,46 82,51 Z')}
  <!-- Chest band -->
  ${regionPath('chest', 'M81,74 Q120,82 159,74 L157,100 Q120,108 83,100 Z')}
  <!-- Belly band -->
  ${regionPath('belly', 'M84,106 Q120,113 156,106 L156,132 Q120,139 84,132 Z')}
  <!-- Hip band -->
  ${regionPath('hip', 'M83,140 Q120,147 157,140 L161,176 Q120,183 79,176 Z')}''';

  // Trouser / Pant 3D legs & regions
  final trouser = '''
  <!-- Waistband -->
  ${regionPath('waist', 'M86,192 Q120,198 154,192 L153,205 Q120,211 87,205 Z')}
  <!-- Left & Right Trouser Legs -->
  ${regionPath('pantLeft', 'M87,205 Q103,209 117,206 L114,316 Q101,319 88,316 Z', plainOnly: true)}
  ${regionPath('pantRight', 'M123,206 Q137,209 153,205 L152,316 Q139,319 126,316 Z', plainOnly: true)}
  <!-- Highlightable leg bands: Thigh, Knee, Lower Leg, Bottom -->
  ${regionPath('thigh', 'M87,210 Q103,214 117,211 L116,240 Q102,243 87,240 Z')}
  ${regionPath('thigh', 'M123,211 Q137,214 153,210 L153,240 Q138,243 124,240 Z')}
  ${regionPath('knee', 'M88,252 Q102,255 116,252 L115,268 Q102,271 88,268 Z')}
  ${regionPath('knee', 'M124,252 Q138,255 152,252 L152,268 Q138,271 125,268 Z')}
  ${regionPath('lowerLeg', 'M88,274 Q102,277 115,274 L114,302 Q101,305 88,302 Z')}
  ${regionPath('lowerLeg', 'M125,274 Q138,277 152,274 L152,302 Q139,305 126,302 Z')}
  ${regionPath('bottom', 'M88,306 Q101,309 114,306 L114,317 Q101,320 88,317 Z')}
  ${regionPath('bottom', 'M126,306 Q139,309 152,306 L152,317 Q139,320 126,317 Z')}
  <!-- Crisp 3D trouser center creases -->
  <path d="M101,208 L101,315" stroke="#FFFFFF" stroke-width="1" opacity="0.35"/>
  <path d="M139,208 L139,315" stroke="#FFFFFF" stroke-width="1" opacity="0.35"/>''';

  // Side length bars (always subtle when inactive, glowing accent when active)
  final kurtaLenActive = highlightedRegion == 'kurtaLength';
  final pantLenActive = highlightedRegion == 'pantLength';

  final lengthGuides = '''
  <rect x="172" y="38" width="5" height="148" rx="2.5"
        fill="${regionFill('kurtaLength')}"
        stroke="${regionStroke('kurtaLength')}"
        stroke-width="${kurtaLenActive ? 1.5 : 0.8}"
        opacity="${kurtaLenActive ? 1.0 : 0.35}"/>
  <rect x="164" y="192" width="5" height="125" rx="2.5"
        fill="${regionFill('pantLength')}"
        stroke="${regionStroke('pantLength')}"
        stroke-width="${pantLenActive ? 1.5 : 0.8}"
        opacity="${pantLenActive ? 1.0 : 0.35}"/>''';

  // Active 3D measuring-tape / dimension overlay for the focused field
  final tapeOverlay = _buildTapeOverlay(highlightedRegion);

  return '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 340" width="240" height="340">
  $defs
  $baseAndForm
  $sleeves
  $kurtaBody
  $torsoRegions
  $trouser
  $lengthGuides
  $tapeOverlay
</svg>''';
}

String _buildTapeOverlay(String? region) {
  if (region == null) return '';

  const tapeColor = '#80DEEA';
  const nodeColor = '#FFFFFF';

  String hTape(double x1, double x2, double y, double dip) {
    final midX = (x1 + x2) / 2;
    return '''
    <g>
      <path d="M$x1,$y Q$midX,${y + dip} $x2,$y" fill="none" stroke="$tapeColor" stroke-width="5.5" stroke-opacity="0.28" stroke-linecap="round"/>
      <path d="M$x1,$y Q$midX,${y + dip} $x2,$y" fill="none" stroke="$tapeColor" stroke-width="2.2" stroke-dasharray="4 2.5" stroke-linecap="round"/>
      <circle cx="$x1" cy="$y" r="3" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
      <circle cx="$x2" cy="$y" r="3" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
    </g>''';
  }

  String vTape(double x, double y1, double y2) => '''
    <g>
      <line x1="$x" y1="$y1" x2="$x" y2="$y2" stroke="$tapeColor" stroke-width="5.5" stroke-opacity="0.28" stroke-linecap="round"/>
      <line x1="$x" y1="$y1" x2="$x" y2="$y2" stroke="$tapeColor" stroke-width="2.2" stroke-linecap="round"/>
      <line x1="${x - 5}" y1="$y1" x2="${x + 5}" y2="$y1" stroke="$tapeColor" stroke-width="2"/>
      <line x1="${x - 5}" y1="$y2" x2="${x + 5}" y2="$y2" stroke="$tapeColor" stroke-width="2"/>
      <circle cx="$x" cy="$y1" r="2.8" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
      <circle cx="$x" cy="$y2" r="2.8" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
    </g>''';

  switch (region) {
    case 'neck':
      return hTape(99, 141, 37, 8);
    case 'shoulder':
      return hTape(80, 160, 42, -5);
    case 'arm':
      return '''
      <g>
        <path d="M164,42 Q178,76 189,140" fill="none" stroke="$tapeColor" stroke-width="5.5" stroke-opacity="0.28" stroke-linecap="round"/>
        <path d="M164,42 Q178,76 189,140" fill="none" stroke="$tapeColor" stroke-width="2.2" stroke-dasharray="4 2.5" stroke-linecap="round"/>
        <circle cx="164" cy="42" r="3" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
        <circle cx="189" cy="140" r="3" fill="$nodeColor" stroke="#3E6D7E" stroke-width="1.2"/>
      </g>''';
    case 'chest':
      return hTape(81, 159, 87, 9);
    case 'belly':
      return hTape(84, 156, 119, 8);
    case 'hip':
      return hTape(79, 161, 158, 9);
    case 'kurtaLength':
      return vTape(174.5, 38, 186);
    case 'waist':
      return hTape(86, 154, 198, 7);
    case 'pantLength':
      return vTape(166.5, 192, 317);
    case 'thigh':
      return hTape(87, 117, 225, 5) + hTape(123, 153, 225, 5);
    case 'knee':
      return hTape(88, 116, 260, 4) + hTape(124, 152, 260, 4);
    case 'lowerLeg':
      return hTape(88, 115, 288, 4) + hTape(125, 152, 288, 4);
    case 'bottom':
      return hTape(88, 114, 312, 4) + hTape(126, 152, 312, 4);
    default:
      return '';
  }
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
          height: 230,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: SvgPicture.string(
              measurementDiagramSvg(region),
              key: ValueKey<String>('measurement_diagram_$region'),
              semanticsLabel: highlightedField == null
                  ? 'Suit measurement diagram'
                  : 'Suit diagram, highlighting $highlightedField',
            ),
          ),
        ),
        const SizedBox(height: 10),
        AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: highlightedField != null
                ? const Color(0xFF3E6D7E).withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: highlightedField != null
                  ? const Color(0xFF80DEEA).withValues(alpha: 0.5)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (highlightedField != null) ...[
                const Icon(
                  Icons.straighten,
                  size: 16,
                  color: Color(0xFF80DEEA),
                ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  highlightedField == null
                      ? 'Tap a measurement field to see where it is measured'
                      : 'Measuring: $highlightedField',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: FdhText.body,
                    fontWeight: highlightedField != null
                        ? FontWeight.w600
                        : FontWeight.normal,
                    color: highlightedField != null
                        ? const Color(0xFFE0F7FA)
                        : FdhColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
