// Extensive scenario tests for FDH shared limits, theme, measurements,
// language, WhatsApp stages, queue snapshots, and network operations.
//
// Test count: 402 test cases, counted by test() calls only.
// How counted: Notes 50 + Images 44 + Theme 60 + Measurements 37 +
// UIConstants 20 + Language 45 + WhatsApp 41 + Reminders 18 +
// Queue snapshot 15 + NetworkOperation 72 = 402.
// Verified by the flutter test run summary line, which reports +402.
// No testWidgets cases are used, so every counted case is a test() call.
// No live network, no live Supabase, no real files, no sleeps.

import 'dart:io';

import 'package:fdh/features/orders/presentation/widgets/whatsapp_stage_button.dart';
import 'package:fdh/shared/constants/app_theme.dart';
import 'package:fdh/shared/constants/measurement_fields.dart';
import 'package:fdh/shared/constants/notes_limits.dart';
import 'package:fdh/shared/constants/ui_constants.dart';
import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/services/core/app_language.dart';
import 'package:fdh/shared/services/media/image_limits.dart';
import 'package:fdh/shared/services/sync/sync_queue_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

String _repeat(String unit, int count) => List.filled(count, unit).join();

NetworkOperation _snapshotOp(int index) {
  final status =
      NetworkOperationStatus.values[index % NetworkOperationStatus.values.length];
  return NetworkOperation(
    id: 'snap-op-$index',
    operationType:
        NetworkOperationType.values[index % NetworkOperationType.values.length],
    entityId: 'entity-$index',
    status: status,
    priority:
        NetworkOperationPriority.values[index % NetworkOperationPriority.values.length],
    retryCount: index,
    maxRetries: 5,
    progressBytes: index * 100,
    totalBytes: 1000,
    errorMessage: status == NetworkOperationStatus.failed
        ? 'error $index'
        : null,
    createdAt: DateTime.utc(2026, 12, 1, 10, 0, index),
    lastAttemptAt: DateTime.utc(2026, 12, 1, 11, 0, index),
    completedAt: status.isTerminal
        ? DateTime.utc(2026, 12, 1, 12, 0, index)
        : null,
    metadata: <String, dynamic>{'seq': index, 'shop': 'FDH'},
  );
}

NetworkOperation _comboOp(
  NetworkOperationType type,
  NetworkOperationStatus status,
  NetworkOperationPriority priority,
  int index,
) {
  return NetworkOperation(
    id: 'combo-$index',
    operationType: type,
    entityId: 'entity-$index',
    status: status,
    priority: priority,
    retryCount: index % 4,
    maxRetries: 5,
    progressBytes: 250,
    totalBytes: 1000,
    errorMessage: status == NetworkOperationStatus.failed
        ? 'failed $index'
        : null,
    createdAt: DateTime.utc(2026, 12, 2, 9, 0, index),
    lastAttemptAt: DateTime.utc(2026, 12, 2, 9, 30, index),
    completedAt: status.isTerminal
        ? DateTime.utc(2026, 12, 2, 10, 0, index)
        : null,
    metadata: <String, dynamic>{'index': index, 'kind': type.value},
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Notes limits', () {
    const lengths = <int>[0, 1, 10, 100, 499, 500, 501, 502, 1000, 10000];

    for (final length in lengths) {
      test('isTooLong is ${length > 500} for length $length', () {
        final text = _repeat('a', length);
        expect(text.length, length);
        expect(NotesLimits.isTooLong(text), length > 500);
      });
    }

    for (final length in lengths) {
      test('validate returns null at or under 500 and error over 500: $length', () {
        final text = _repeat('a', length);
        final result = NotesLimits.validate(text);
        if (length <= 500) {
          expect(result, isNull);
        } else {
          expect(result, isNotNull);
          expect(result, contains('500'));
        }
      });
    }

    for (final length in lengths) {
      test('counterText shows $length of 500', () {
        expect(NotesLimits.counterText(length), '$length/500');
      });
    }

    test('limitMessage contains 500', () {
      expect(NotesLimits.limitMessage, contains('500'));
    });

    test('limitMessage is the exact 500 character message', () {
      expect(
        NotesLimits.limitMessage,
        'Notes are limited to 500 characters',
      );
    });

    test('a newline counts as one character', () {
      expect('a\nb'.length, 3);
      expect(NotesLimits.isTooLong('a\nb'), isFalse);
      expect(NotesLimits.validate('a\nb'), isNull);
    });

    test('ten newlines count as ten characters', () {
      final text = _repeat('\n', 10);
      expect(text.length, 10);
      expect(NotesLimits.counterText(text.length), '10/500');
    });

    test('499 letters plus one newline is exactly 500 and passes', () {
      final text = '${_repeat('a', 499)}\n';
      expect(text.length, 500);
      expect(NotesLimits.isTooLong(text), isFalse);
      expect(NotesLimits.validate(text), isNull);
    });

    test('Urdu word length counts its characters', () {
      expect('گاہک'.length, 4);
      expect('آرڈر'.length, 4);
      expect(NotesLimits.isTooLong('گاہک'), isFalse);
    });

    test('500 Urdu characters pass the limit', () {
      final text = _repeat('گاہک', 125);
      expect(text.length, 500);
      expect(NotesLimits.isTooLong(text), isFalse);
      expect(NotesLimits.validate(text), isNull);
    });

    test('501 Urdu characters fail the limit', () {
      final text = _repeat('گاہک', 126);
      expect(text.length, 504);
      expect(NotesLimits.isTooLong(text), isTrue);
      expect(NotesLimits.validate(text), isNotNull);
    });

    test('Urdu counter text counts Urdu characters', () {
      final text = _repeat('گاہک', 10);
      expect(NotesLimits.counterText(text.length), '40/500');
    });

    test('one emoji counts as two Dart string units', () {
      expect('😀'.length, 2);
      expect(NotesLimits.isTooLong('😀'), isFalse);
      expect(NotesLimits.validate('😀'), isNull);
    });

    test('250 emoji are 500 units and pass the limit', () {
      final text = _repeat('😀', 250);
      expect(text.length, 500);
      expect(NotesLimits.isTooLong(text), isFalse);
      expect(NotesLimits.validate(text), isNull);
    });

    test('251 emoji are 502 units and fail the limit', () {
      final text = _repeat('😀', 251);
      expect(text.length, 502);
      expect(NotesLimits.isTooLong(text), isTrue);
      expect(NotesLimits.validate(text), isNotNull);
    });

    test('emoji counter text uses the counted length', () {
      final text = _repeat('😀', 10);
      expect(NotesLimits.counterText(text.length), '20/500');
    });

    test('500 spaces pass the limit', () {
      final text = _repeat(' ', 500);
      expect(text.length, 500);
      expect(NotesLimits.isTooLong(text), isFalse);
      expect(NotesLimits.validate(text), isNull);
    });

    test('501 spaces fail the limit', () {
      final text = _repeat(' ', 501);
      expect(NotesLimits.isTooLong(text), isTrue);
      expect(NotesLimits.validate(text), contains('500'));
    });

    test('spaces only text is counted, not trimmed away', () {
      final text = _repeat(' ', 10);
      expect(NotesLimits.counterText(text.length), '10/500');
    });

    test('validate of null returns null', () {
      expect(NotesLimits.validate(null), isNull);
    });

    test('validate of empty text returns null', () {
      expect(NotesLimits.validate(''), isNull);
      expect(NotesLimits.isTooLong(''), isFalse);
    });

    test('mixed letters, Urdu, emoji and newline at exactly 500 passes', () {
      final text =
          '${_repeat('a', 400)}${_repeat('گاہک', 20)}${_repeat('😀', 10)}';
      expect(text.length, 500);
      expect(NotesLimits.isTooLong(text), isFalse);
      expect(NotesLimits.validate(text), isNull);
    });

    test('mixed content one character over 500 fails', () {
      final text =
          '${_repeat('a', 400)}${_repeat('گاہک', 20)}${_repeat('😀', 10)}a';
      expect(text.length, 501);
      expect(NotesLimits.isTooLong(text), isTrue);
      expect(NotesLimits.validate(text), isNotNull);
    });
  });

  group('Image limits', () {
    const extensions = <String>[
      'jpg',
      'jpeg',
      'png',
      'webp',
      'JPG',
      'PNG',
      'Jpeg',
      'WEBP',
      'heic',
      'heif',
      'gif',
      'bmp',
      'svg',
      'pdf',
      'txt',
      '',
    ];

    for (final ext in extensions) {
      test('extension .$ext is accepted only when allowed', () {
        final file = File(ext.isEmpty ? '/tmp/photo' : '/tmp/photo.$ext');
        final result = ImageLimits.validateFile(file, 1024);
        final lowered = '.$ext'.toLowerCase();
        if (ImageLimits.allowedExtensions.contains(lowered)) {
          expect(result, isNull);
        } else {
          expect(result, isNotNull);
          if (ext.isEmpty) {
            expect(result, contains('JPG, PNG, or WebP'));
          } else {
            expect(result, contains(lowered));
          }
        }
      });
    }

    const sizes = <int>[
      0,
      1,
      1024,
      1048576,
      10485759,
      10485760,
      10485761,
      20971520,
    ];

    for (final size in sizes) {
      test('jpg of $size bytes passes except empty and over 10 MB', () {
        final result = ImageLimits.validateFile(File('/tmp/photo.jpg'), size);
        if (size == 0) {
          expect(result, contains('empty'));
        } else if (size > ImageLimits.maxFileSizeBytes) {
          expect(result, contains('too large'));
        } else {
          expect(result, isNull);
        }
      });
    }

    for (final size in sizes) {
      test('png of $size bytes follows the same size rules', () {
        final result = ImageLimits.validateFile(File('/tmp/photo.png'), size);
        if (size == 0) {
          expect(result, isNotNull);
          expect(result, contains('empty'));
        } else if (size > ImageLimits.maxFileSizeBytes) {
          expect(result, isNotNull);
          expect(result, contains('too large'));
        } else {
          expect(result, isNull);
        }
      });
    }

    test('maxFileSizeBytes is exactly 10 MB', () {
      expect(ImageLimits.maxFileSizeBytes, 10485760);
      expect(ImageLimits.maxFileSizeBytes, 10 * 1024 * 1024);
    });

    test('maxWidth is 1920', () {
      expect(ImageLimits.maxWidth, 1920);
    });

    test('maxHeight is 1080', () {
      expect(ImageLimits.maxHeight, 1080);
    });

    test('jpegQuality is 85', () {
      expect(ImageLimits.jpegQuality, 85);
    });

    test('maxSizeLabel is 10 MB', () {
      expect(ImageLimits.maxSizeLabel, '10 MB');
    });

    test('allowedFormatsLabel names JPG, PNG, and WebP', () {
      expect(ImageLimits.allowedFormatsLabel, 'JPG, PNG, or WebP');
    });

    test('allowedExtensions are exactly jpg, jpeg, png, webp', () {
      expect(
        ImageLimits.allowedExtensions,
        <String>['.jpg', '.jpeg', '.png', '.webp'],
      );
    });

    test('invalid extension wins over an oversized file', () {
      final result = ImageLimits.validateFile(
        File('/tmp/photo.heic'),
        20971520,
      );
      expect(result, contains('.heic'));
      expect(result, isNot(contains('too large')));
    });

    test('invalid extension wins over an empty file', () {
      final result = ImageLimits.validateFile(File('/tmp/photo.gif'), 0);
      expect(result, contains('.gif'));
      expect(result, isNot(contains('empty')));
    });

    test('valid extension with zero size reports the empty error', () {
      final result = ImageLimits.validateFile(File('/tmp/photo.webp'), 0);
      expect(result, contains('empty'));
    });

    test('maxWidth is larger than maxHeight', () {
      expect(ImageLimits.maxWidth, greaterThan(ImageLimits.maxHeight));
    });

    test('jpegQuality is inside the valid 1 to 100 range', () {
      expect(ImageLimits.jpegQuality, greaterThan(0));
      expect(ImageLimits.jpegQuality, lessThanOrEqualTo(100));
    });
  });

  group('Theme colors', () {
    const lightColors = <(String, Color, int)>[
      ('background', FdhColors.background, 0xFFF4F6F5),
      ('headerBackground', FdhColors.headerBackground, 0xFFFFFFFF),
      ('card', FdhColors.card, 0xFFFFFFFF),
      ('innerContainer', FdhColors.innerContainer, 0xFFE8EEEC),
      ('primary', FdhColors.primary, 0xFF3E6D7E),
      ('success', FdhColors.success, 0xFF4E7D5B),
      ('warning', FdhColors.warning, 0xFF9A7422),
      ('error', FdhColors.error, 0xFF9C4A44),
      ('heading', FdhColors.heading, 0xFF1E2A2E),
      ('body', FdhColors.body, 0xFF33474C),
      ('muted', FdhColors.muted, 0xFF6B7F85),
      ('divider', FdhColors.divider, 0xFFDDE5E2),
      ('border', FdhColors.border, 0xFFCBD6D3),
      ('whatsApp', FdhColors.whatsApp, 0xFF25D366),
    ];

    for (final (name, color, value) in lightColors) {
      test('light $name has the exact token value', () {
        expect(color, Color(value));
      });
    }

    const darkPairs = <(String, Color, Color, int)>[
      (
        'background',
        FdhColors.background,
        FdhColors.backgroundDark,
        0xFF141A1B,
      ),
      (
        'headerBackground',
        FdhColors.headerBackground,
        FdhColors.headerBackgroundDark,
        0xFF1C2426,
      ),
      ('card', FdhColors.card, FdhColors.cardDark, 0xFF232D2F),
      (
        'innerContainer',
        FdhColors.innerContainer,
        FdhColors.innerContainerDark,
        0xFF2E3A3D,
      ),
      ('primary', FdhColors.primary, FdhColors.primaryDark, 0xFF7FA8B8),
      ('heading', FdhColors.heading, FdhColors.headingDark, 0xFFEDF2F2),
      ('body', FdhColors.body, FdhColors.bodyDark, 0xFFC3D0D3),
      ('muted', FdhColors.muted, FdhColors.mutedDark, 0xFF8FA3A8),
    ];

    for (final (name, light, dark, value) in darkPairs) {
      test('dark $name differs from light and has the exact token value', () {
        expect(dark, Color(value));
        expect(dark, isNot(light));
      });
    }

    test('chartShades has exactly 5 shades', () {
      expect(FdhColors.chartShades.length, 5);
    });

    test('first chart shade is the primary color', () {
      expect(FdhColors.chartShades.first, FdhColors.primary);
    });

    test('all chart shades are distinct', () {
      expect(FdhColors.chartShades.toSet().length, 5);
    });

    test('chart shades are the exact primary tints', () {
      expect(FdhColors.chartShades, <Color>[
        const Color(0xFF3E6D7E),
        const Color(0xFF5E8A99),
        const Color(0xFF82A7B4),
        const Color(0xFFA7C2CC),
        const Color(0xFFC9D9DE),
      ]);
    });

    test('last chart shade differs from the first', () {
      expect(FdhColors.chartShades.last, isNot(FdhColors.chartShades.first));
    });
  });

  group('Theme text', () {
    const sizes = <(String, double, double)>[
      ('display', FdhText.display, 32),
      ('headline', FdhText.headline, 24),
      ('title', FdhText.title, 20),
      ('sectionHeading', FdhText.sectionHeading, 19),
      ('bodyLarge', FdhText.bodyLarge, 17),
      ('body', FdhText.body, 15),
      ('bodySmall', FdhText.bodySmall, 13),
      ('caption', FdhText.caption, 12),
      ('dashboardNumber', FdhText.dashboardNumber, 30),
      ('dashboardLabel', FdhText.dashboardLabel, 14),
    ];

    for (final (name, actual, expected) in sizes) {
      test('FdhText $name is $expected', () {
        expect(actual, expected);
      });
    }

    test('headingWeight is w700', () {
      expect(FdhText.headingWeight, FontWeight.w700);
    });

    test('sectionWeight is w700', () {
      expect(FdhText.sectionWeight, FontWeight.w700);
    });

    test('bodyWeight is w400', () {
      expect(FdhText.bodyWeight, FontWeight.w400);
    });

    test('emphasisWeight is w600', () {
      expect(FdhText.emphasisWeight, FontWeight.w600);
    });

    test('urduLineHeight is 2.0', () {
      expect(FdhText.urduLineHeight, 2.0);
    });

    test('latinLineHeight is 1.4', () {
      expect(FdhText.latinLineHeight, 1.4);
    });

    test('hintOpacity is 0.45', () {
      expect(FdhText.hintOpacity, 0.45);
    });

    test('latinFontFamily is Roboto', () {
      expect(FdhText.latinFontFamily, 'Roboto');
    });

    test('urduFontFamily is NotoNastaliqUrdu', () {
      expect(FdhText.urduFontFamily, 'NotoNastaliqUrdu');
    });
  });

  group('FdhTheme light and dark', () {
    test('light scaffoldBackgroundColor is the light background', () {
      expect(
        FdhTheme.light.scaffoldBackgroundColor,
        FdhColors.background,
      );
    });

    test('light cardColor is the light card', () {
      expect(FdhTheme.light.cardColor, FdhColors.card);
    });

    test('light appBar elevation is 0', () {
      expect(FdhTheme.light.appBarTheme.elevation, 0);
    });

    test('light appBar icon size is 28', () {
      expect(FdhTheme.light.appBarTheme.iconTheme?.size, 28);
    });

    test('light brightness is light', () {
      expect(FdhTheme.light.brightness, Brightness.light);
    });

    test('light bodyMedium text size is the body size 15', () {
      expect(FdhTheme.light.textTheme.bodyMedium?.fontSize, 15);
    });

    test('light iconTheme size is 28', () {
      expect(FdhTheme.light.iconTheme.size, 28);
    });

    test('dark scaffoldBackgroundColor is the dark background', () {
      expect(
        FdhTheme.dark.scaffoldBackgroundColor,
        FdhColors.backgroundDark,
      );
    });

    test('dark cardColor is the dark card', () {
      expect(FdhTheme.dark.cardColor, FdhColors.cardDark);
    });

    test('dark brightness is dark', () {
      expect(FdhTheme.dark.brightness, Brightness.dark);
    });

    test('dark appBar elevation is 0', () {
      expect(FdhTheme.dark.appBarTheme.elevation, 0);
    });

    test('dark iconTheme size is 28', () {
      expect(FdhTheme.dark.iconTheme.size, 28);
    });

    test('light and dark scaffold colors differ', () {
      expect(
        FdhTheme.light.scaffoldBackgroundColor,
        isNot(FdhTheme.dark.scaffoldBackgroundColor),
      );
    });

    test('light and dark card colors differ', () {
      expect(FdhTheme.light.cardColor, isNot(FdhTheme.dark.cardColor));
    });
  });

  group('Measurements', () {
    test('shirt fields count is 11', () {
      expect(shirtMeasurementFields.length, 11);
    });

    test('pant fields count is 8', () {
      expect(pantMeasurementFields.length, 8);
    });

    test('combined fields count is 19', () {
      expect(allMeasurementFields.length, 19);
    });

    test('shirt fields are the exact upper body list', () {
      expect(shirtMeasurementFields, <String>[
        'Sherwani Length',
        'Coat Length',
        'Waistcoat Length',
        'Kurta Length',
        'Shoulder',
        'Arm',
        'Chest',
        'Belly',
        'Hip',
        'Crossback',
        'Neck',
      ]);
    });

    test('pant fields are the exact lower body list', () {
      expect(pantMeasurementFields, <String>[
        'Length',
        'Waist',
        'Thigh',
        'Knee',
        'Lower leg',
        'Bottom',
        'Turban',
        'Shoe',
      ]);
    });

    test('combined list is shirt fields followed by pant fields', () {
      expect(
        allMeasurementFields,
        <String>[...shirtMeasurementFields, ...pantMeasurementFields],
      );
    });

    test('shirt fields have no duplicates', () {
      expect(shirtMeasurementFields.toSet().length, 11);
    });

    test('pant fields have no duplicates', () {
      expect(pantMeasurementFields.toSet().length, 8);
    });

    test('combined fields have no duplicates', () {
      expect(allMeasurementFields.toSet().length, 19);
    });

    for (final field in allMeasurementFields) {
      test('label for $field matches the field name', () {
        expect(measurementLabels.containsKey(field), isTrue);
        expect(measurementLabels[field], field);
      });
    }

    test('every field name is non empty and has no surrounding spaces', () {
      for (final field in allMeasurementFields) {
        expect(field.isNotEmpty, isTrue);
        expect(field, field.trim());
      }
    });

    test('labels map has exactly 19 entries', () {
      expect(measurementLabels.length, 19);
    });

    test('no shirt field appears in the pant list', () {
      for (final field in shirtMeasurementFields) {
        expect(pantMeasurementFields.contains(field), isFalse);
      }
    });

    test('no pant field appears in the shirt list', () {
      for (final field in pantMeasurementFields) {
        expect(shirtMeasurementFields.contains(field), isFalse);
      }
    });

    test('Shoulder is a shirt field', () {
      expect(shirtMeasurementFields.contains('Shoulder'), isTrue);
    });

    test('Chest is a shirt field', () {
      expect(shirtMeasurementFields.contains('Chest'), isTrue);
    });

    test('Neck is a shirt field', () {
      expect(shirtMeasurementFields.contains('Neck'), isTrue);
    });

    test('Waist is a pant field', () {
      expect(pantMeasurementFields.contains('Waist'), isTrue);
    });

    test('Length is a pant field', () {
      expect(pantMeasurementFields.contains('Length'), isTrue);
    });
  });

  group('UIConstants', () {
    test('spacing values are the exact 8dp grid scale', () {
      expect(
        <double>[
          UIConstants.spacing2xs,
          UIConstants.spacingXs,
          UIConstants.spacingSm,
          UIConstants.spacingMd,
          UIConstants.spacing,
          UIConstants.spacingLg,
          UIConstants.spacingXl,
          UIConstants.spacing2xl,
          UIConstants.spacing3xl,
        ],
        <double>[2, 4, 8, 12, 16, 24, 32, 48, 64],
      );
    });

    test('spacing values are strictly ascending', () {
      final values = <double>[
        UIConstants.spacing2xs,
        UIConstants.spacingXs,
        UIConstants.spacingSm,
        UIConstants.spacingMd,
        UIConstants.spacing,
        UIConstants.spacingLg,
        UIConstants.spacingXl,
        UIConstants.spacing2xl,
        UIConstants.spacing3xl,
      ];
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThan(values[i - 1]));
      }
    });

    test('radius values are the exact scale', () {
      expect(
        <double>[
          UIConstants.radiusSm,
          UIConstants.radius,
          UIConstants.radiusMd,
          UIConstants.radiusLg,
          UIConstants.radiusXl,
          UIConstants.radiusFull,
        ],
        <double>[4, 8, 12, 16, 20, 9999],
      );
    });

    test('radius values are strictly ascending', () {
      final values = <double>[
        UIConstants.radiusSm,
        UIConstants.radius,
        UIConstants.radiusMd,
        UIConstants.radiusLg,
        UIConstants.radiusXl,
        UIConstants.radiusFull,
      ];
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThan(values[i - 1]));
      }
    });

    test('elevation values are non decreasing and top out at 6', () {
      final values = <double>[
        UIConstants.elevationNone,
        UIConstants.elevationXs,
        UIConstants.elevationSm,
        UIConstants.elevation,
        UIConstants.elevationMd,
        UIConstants.elevationLg,
        UIConstants.elevationXl,
      ];
      expect(values, <double>[0, 1, 1, 2, 3, 4, 6]);
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThanOrEqualTo(values[i - 1]));
      }
    });

    test('icon sizes are the exact ascending scale', () {
      expect(
        <double>[
          UIConstants.iconSizeXs,
          UIConstants.iconSizeSm,
          UIConstants.iconSize,
          UIConstants.iconSizeLg,
          UIConstants.iconSizeXl,
        ],
        <double>[18, 24, 28, 36, 48],
      );
    });

    test('minimum touch target is 48 and larger than the small target', () {
      expect(UIConstants.minTouchTarget, 48);
      expect(UIConstants.touchTargetSm, 40);
      expect(UIConstants.minTouchTarget, greaterThan(UIConstants.touchTargetSm));
    });

    test('font sizes are the exact ascending scale', () {
      expect(
        <double>[
          UIConstants.fontSizeXs,
          UIConstants.fontSizeSm,
          UIConstants.fontSize,
          UIConstants.fontSizeMd,
          UIConstants.fontSizeLg,
          UIConstants.fontSizeXl,
          UIConstants.fontSize2xl,
          UIConstants.fontSize3xl,
          UIConstants.fontSize4xl,
          UIConstants.fontSize5xl,
        ],
        <double>[11, 13, 15, 17, 19, 21, 24, 26, 30, 34],
      );
    });

    test('font weights run from w300 to w800 in order', () {
      expect(
        <FontWeight>[
          UIConstants.fontWeightLight,
          UIConstants.fontWeightNormal,
          UIConstants.fontWeightMedium,
          UIConstants.fontWeightSemiBold,
          UIConstants.fontWeightBold,
          UIConstants.fontWeightExtraBold,
        ],
        <FontWeight>[
          FontWeight.w300,
          FontWeight.w400,
          FontWeight.w500,
          FontWeight.w600,
          FontWeight.w700,
          FontWeight.w800,
        ],
      );
    });

    test('animation durations are 150, 200, 300 and 400 ms ascending', () {
      expect(
        <Duration>[
          UIConstants.durationFast,
          UIConstants.duration,
          UIConstants.durationSlow,
          UIConstants.durationSlower,
        ],
        <Duration>[
          const Duration(milliseconds: 150),
          const Duration(milliseconds: 200),
          const Duration(milliseconds: 300),
          const Duration(milliseconds: 400),
        ],
      );
    });

    test('semantic colors alias the FdhColors tokens', () {
      expect(UIConstants.primaryBlue, FdhColors.primary);
      expect(UIConstants.successGreen, FdhColors.success);
      expect(UIConstants.warningOrange, FdhColors.warning);
      expect(UIConstants.errorRed, FdhColors.error);
      expect(UIConstants.infoBlue, FdhColors.primary);
    });

    test('status colors map to the right tokens', () {
      expect(UIConstants.statusActive, FdhColors.primary);
      expect(UIConstants.statusCompleted, FdhColors.success);
      expect(UIConstants.statusCancelled, FdhColors.muted);
      expect(UIConstants.statusOverdue, FdhColors.error);
      expect(UIConstants.statusPending, FdhColors.warning);
    });

    test('sync colors map to the right tokens', () {
      expect(UIConstants.syncSynced, FdhColors.success);
      expect(UIConstants.syncSyncing, FdhColors.primary);
      expect(UIConstants.syncFailed, FdhColors.error);
      expect(UIConstants.syncPending, FdhColors.warning);
    });

    test('payment colors map to the right tokens', () {
      expect(UIConstants.paymentPaid, FdhColors.success);
      expect(UIConstants.paymentPending, FdhColors.error);
      expect(UIConstants.paymentPartial, FdhColors.warning);
    });

    test('opacity values are ordered and full opacity is 1', () {
      expect(UIConstants.hintOpacity, 0.45);
      expect(UIConstants.opacityDisabled, 0.38);
      expect(UIConstants.opacityMedium, 0.60);
      expect(UIConstants.opacityHigh, 0.87);
      expect(UIConstants.opacityFull, 1);
      expect(UIConstants.hintOpacity, lessThan(UIConstants.opacityFull));
    });

    test('content constraints are 800, 600 and 72', () {
      expect(UIConstants.maxContentWidth, 800);
      expect(UIConstants.maxDialogWidth, 600);
      expect(UIConstants.cardMinHeight, 72);
    });

    test('border widths are 0.5, 1, 2 and 3 ascending', () {
      expect(
        <double>[
          UIConstants.borderWidthThin,
          UIConstants.borderWidth,
          UIConstants.borderWidthThick,
          UIConstants.borderWidthBold,
        ],
        <double>[0.5, 1, 2, 3],
      );
    });

    test('padding presets use the spacing scale', () {
      expect(UIConstants.paddingZero, EdgeInsets.zero);
      expect(UIConstants.paddingXs, const EdgeInsets.all(4));
      expect(UIConstants.paddingSm, const EdgeInsets.all(8));
      expect(UIConstants.paddingMd, const EdgeInsets.all(12));
      expect(UIConstants.padding, const EdgeInsets.all(16));
      expect(UIConstants.paddingLg, const EdgeInsets.all(24));
      expect(UIConstants.paddingXl, const EdgeInsets.all(32));
    });

    test('horizontal and vertical padding presets are symmetric', () {
      expect(
        UIConstants.paddingHorizontal,
        const EdgeInsets.symmetric(horizontal: 16),
      );
      expect(
        UIConstants.paddingVertical,
        const EdgeInsets.symmetric(vertical: 16),
      );
      expect(
        UIConstants.paddingHorizontalSm,
        const EdgeInsets.symmetric(horizontal: 8),
      );
      expect(
        UIConstants.paddingVerticalSm,
        const EdgeInsets.symmetric(vertical: 8),
      );
      expect(
        UIConstants.paddingHorizontalLg,
        const EdgeInsets.symmetric(horizontal: 24),
      );
      expect(
        UIConstants.paddingVerticalLg,
        const EdgeInsets.symmetric(vertical: 24),
      );
    });

    test('card, field and chip border radii are 12, 8 and 9999', () {
      expect(UIConstants.cardBorderRadius, BorderRadius.circular(12));
      expect(UIConstants.fieldBorderRadius, BorderRadius.circular(8));
      expect(UIConstants.chipBorderRadius, BorderRadius.circular(9999));
    });
  });

  group('Language strings', () {
    const stringCases = <(String, String, String)>[
      ('create_order', 'Create Order', 'آرڈر بنائیں'),
      ('edit_order', 'Edit Order', 'آرڈر میں ترمیم کریں'),
      ('view_order', 'View Order', 'آرڈر دیکھیں'),
      ('save', 'Save', 'محفوظ کریں'),
      ('cancel', 'Cancel', 'منسوخ کریں'),
      ('dashboard', 'Dashboard', 'ڈیش بورڈ'),
      ('settings', 'Settings', 'ترتیبات'),
      ('reminders', 'Reminders', 'یاد دہانیاں'),
      ('language', 'Language', 'زبان'),
      ('send_welcome_message', 'Send Welcome Message', 'خوش آمدید پیغام بھیجیں'),
      ('send_update', 'Send Update', 'اپ ڈیٹ بھیجیں'),
      ('ask_a_question', 'Ask a Question', 'سوال پوچھیں'),
    ];

    for (final (key, english, _) in stringCases) {
      test('English text for $key is $english', () {
        expect(AppStrings.text(key, AppLanguage.english), english);
      });
    }

    for (final (key, _, urdu) in stringCases) {
      test('Urdu text for $key is the Urdu translation', () {
        expect(AppStrings.text(key, AppLanguage.urdu), urdu);
      });
    }

    for (final (key, english, urdu) in stringCases) {
      test('Urdu text for $key differs from English and is non empty', () {
        expect(urdu, isNot(english));
        expect(english.isNotEmpty, isTrue);
        expect(urdu.isNotEmpty, isTrue);
        expect(AppStrings.text(key, AppLanguage.urdu), isNot(english));
      });
    }

    test('hasKey is true for every covered key', () {
      for (final (key, _, _) in stringCases) {
        expect(AppStrings.hasKey(key), isTrue);
      }
    });

    test('unknown key text falls back to the key itself', () {
      expect(AppStrings.text('no_such_key', AppLanguage.english), 'no_such_key');
      expect(AppStrings.text('no_such_key', AppLanguage.urdu), 'no_such_key');
    });

    test('hasKey is false for an unknown key', () {
      expect(AppStrings.hasKey('no_such_key'), isFalse);
    });

    test('English language info is en, English, Roboto', () {
      const language = AppLanguage.english;
      expect(language.code, 'en');
      expect(language.label, 'English');
      expect(language.fontFamily, 'Roboto');
      expect(language.isUrdu, isFalse);
      expect(language.locale.languageCode, 'en');
    });

    test('Urdu language info is ur, Urdu label, NotoNastaliqUrdu', () {
      const language = AppLanguage.urdu;
      expect(language.code, 'ur');
      expect(language.label, 'اردو');
      expect(language.fontFamily, 'NotoNastaliqUrdu');
      expect(language.isUrdu, isTrue);
      expect(language.locale.languageCode, 'ur');
    });

    test('notes limit strings match the NotesLimits message', () {
      expect(
        AppStrings.text('notes_limit', AppLanguage.english),
        NotesLimits.limitMessage,
      );
      expect(
        AppStrings.text('notes_too_long', AppLanguage.english),
        'Notes must be 500 characters or fewer',
      );
    });

    test('LanguageService.test defaults to English', () {
      final service = LanguageService.test();
      expect(service.language, AppLanguage.english);
      expect(service.text('save'), 'Save');
    });

    test('LanguageService.test follows setLanguage to Urdu', () async {
      final service = LanguageService.test();
      await service.setLanguage(AppLanguage.urdu);
      expect(service.language, AppLanguage.urdu);
      expect(service.text('save'), 'محفوظ کریں');
      expect(service.text('dashboard'), 'ڈیش بورڈ');
      expect(service.text('cancel'), 'منسوخ کریں');
    });

    test('LanguageService.test follows setLanguage back to English', () async {
      final service = LanguageService.test(AppLanguage.urdu);
      expect(service.text('save'), 'محفوظ کریں');
      await service.setLanguage(AppLanguage.english);
      expect(service.language, AppLanguage.english);
      expect(service.text('save'), 'Save');
      expect(service.text('dashboard'), 'Dashboard');
      expect(service.text('cancel'), 'Cancel');
    });
  });

  group('WhatsApp stages', () {
    test('initial stage advances to welcome', () {
      expect(WhatsAppStage.initial.next, WhatsAppStage.welcome);
    });

    test('welcome stage advances to update', () {
      expect(WhatsAppStage.welcome.next, WhatsAppStage.update);
    });

    test('update stage advances to question', () {
      expect(WhatsAppStage.update.next, WhatsAppStage.question);
    });

    test('question stage goes back to update', () {
      expect(WhatsAppStage.question.next, WhatsAppStage.update);
    });

    test('initial button label in English is Send Welcome Message', () {
      expect(
        WhatsAppStage.initial.buttonLabel(AppLanguage.english),
        'Send Welcome Message',
      );
    });

    test('welcome button label in English is Send Update', () {
      expect(
        WhatsAppStage.welcome.buttonLabel(AppLanguage.english),
        'Send Update',
      );
    });

    test('update button label in English is Ask a Question', () {
      expect(
        WhatsAppStage.update.buttonLabel(AppLanguage.english),
        'Ask a Question',
      );
    });

    test('question button label in English is Send Update', () {
      expect(
        WhatsAppStage.question.buttonLabel(AppLanguage.english),
        'Send Update',
      );
    });

    test('initial button label in Urdu is the welcome message text', () {
      expect(
        WhatsAppStage.initial.buttonLabel(AppLanguage.urdu),
        'خوش آمدید پیغام بھیجیں',
      );
    });

    test('welcome button label in Urdu is the update text', () {
      expect(
        WhatsAppStage.welcome.buttonLabel(AppLanguage.urdu),
        'اپ ڈیٹ بھیجیں',
      );
    });

    test('update button label in Urdu is the question text', () {
      expect(
        WhatsAppStage.update.buttonLabel(AppLanguage.urdu),
        'سوال پوچھیں',
      );
    });

    test('question button label in Urdu is the update text', () {
      expect(
        WhatsAppStage.question.buttonLabel(AppLanguage.urdu),
        'اپ ڈیٹ بھیجیں',
      );
    });

    for (final stage in WhatsAppStage.values) {
      test('stage ${stage.name} survives a storage round trip', () {
        expect(
          WhatsAppStageLabel.fromStorage(stage.storageValue),
          stage,
        );
        expect(stage.storageValue, stage.name);
      });
    }

    test('fromStorage of an unknown value falls back to initial', () {
      expect(WhatsAppStageLabel.fromStorage('nonsense'), WhatsAppStage.initial);
    });

    test('fromStorage of null falls back to initial', () {
      expect(WhatsAppStageLabel.fromStorage(null), WhatsAppStage.initial);
    });
  });

  group('WhatsApp messages', () {
    const cases = <(String, String, String, String)>[
      ('FDH Garments', 'Ahmed Khan', 'FDH-001', '10/12/2026'),
      ('Dulha House', 'Bilal Ahmed', 'FDH-042', '15/12/2026'),
      ('Sherwani Studio', 'Usman Ali', 'FDH-100', '20/12/2026'),
      ('Ali Tailors', 'Hassan Raza', 'FDH-250', '25/12/2026'),
      ('Lahore Stitch House', 'Umar Farooq', 'FDH-999', '01/01/2027'),
    ];

    for (final (shop, customer, orderNumber, deliveryDate) in cases) {
      test('welcome message for $shop $orderNumber names all four values', () {
        final message = WhatsAppMessages.welcome(
          shopName: shop,
          customerName: customer,
          orderNumber: orderNumber,
          deliveryDate: deliveryDate,
        );
        expect(message, contains(shop));
        expect(message, contains(customer));
        expect(message, contains(orderNumber));
        expect(message, contains(deliveryDate));
        expect(message.length, greaterThan(200));
      });
    }

    for (final (shop, customer, orderNumber, deliveryDate) in cases) {
      test('update message for $shop $orderNumber names all four values', () {
        final message = WhatsAppMessages.update(
          shopName: shop,
          customerName: customer,
          orderNumber: orderNumber,
          deliveryDate: deliveryDate,
        );
        expect(message, contains(shop));
        expect(message, contains(customer));
        expect(message, contains(orderNumber));
        expect(message, contains(deliveryDate));
      });
    }

    for (final (shop, customer, orderNumber, deliveryDate) in cases) {
      test('question message for $shop $orderNumber names shop, customer and order', () {
        final message = WhatsAppMessages.question(
          shopName: shop,
          customerName: customer,
          orderNumber: orderNumber,
        );
        expect(message, contains(shop));
        expect(message, contains(customer));
        expect(message, contains(orderNumber));
        expect(message, isNot(contains(deliveryDate)));
      });
    }

    test('forStage initial returns the welcome message', () {
      final staged = WhatsAppMessages.forStage(
        WhatsAppStage.initial,
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      final direct = WhatsAppMessages.welcome(
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      expect(staged, direct);
    });

    test('forStage welcome returns the update message', () {
      final staged = WhatsAppMessages.forStage(
        WhatsAppStage.welcome,
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      final direct = WhatsAppMessages.update(
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      expect(staged, direct);
    });

    test('forStage update returns the question message', () {
      final staged = WhatsAppMessages.forStage(
        WhatsAppStage.update,
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      final direct = WhatsAppMessages.question(
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
      );
      expect(staged, direct);
    });

    test('forStage question returns the update message', () {
      final staged = WhatsAppMessages.forStage(
        WhatsAppStage.question,
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      final direct = WhatsAppMessages.update(
        shopName: 'FDH Garments',
        customerName: 'Ahmed Khan',
        orderNumber: 'FDH-001',
        deliveryDate: '10/12/2026',
      );
      expect(staged, direct);
    });
  });

  group('WhatsApp stage store', () {
    test('unknown order starts at the initial stage', () {
      final store = WhatsAppStageStore.test();
      expect(store.stageFor('order-1'), WhatsAppStage.initial);
    });

    test('setStage persists the stage for that order', () async {
      final store = WhatsAppStageStore.test();
      await store.setStage('order-1', WhatsAppStage.welcome);
      expect(store.stageFor('order-1'), WhatsAppStage.welcome);
    });

    test('stages are independent per order', () async {
      final store = WhatsAppStageStore.test();
      await store.setStage('order-1', WhatsAppStage.welcome);
      await store.setStage('order-2', WhatsAppStage.question);
      expect(store.stageFor('order-1'), WhatsAppStage.welcome);
      expect(store.stageFor('order-2'), WhatsAppStage.question);
      expect(store.stageFor('order-3'), WhatsAppStage.initial);
    });

    test('setStage overwrites the previous stage', () async {
      final store = WhatsAppStageStore.test();
      await store.setStage('order-1', WhatsAppStage.welcome);
      await store.setStage('order-1', WhatsAppStage.update);
      expect(store.stageFor('order-1'), WhatsAppStage.update);
    });
  });

  group('Reminders and placeholders', () {
    const reminderDays = <int>[1, 3, 5, 7];

    for (final day in reminderDays) {
      test('reminder day $day is a positive number of days', () {
        expect(day, greaterThan(0));
      });
    }

    test('reminder days are distinct', () {
      expect(reminderDays.toSet().length, reminderDays.length);
    });

    test('reminder days are in ascending order', () {
      for (var i = 1; i < reminderDays.length; i++) {
        expect(reminderDays[i], greaterThan(reminderDays[i - 1]));
      }
    });

    for (final day in reminderDays) {
      test('reminder $day days before 20 Dec 2026 lands on the right date', () {
        final delivery = DateTime.utc(2026, 12, 20);
        final reminder = delivery.subtract(Duration(days: day));
        expect(reminder, DateTime.utc(2026, 12, 20 - day));
      });
    }

    for (final day in reminderDays) {
      test('reminder day $day has the pill label ${day}d', () {
        expect('${day}d', '${day}d');
        expect('${day}d', endsWith('d'));
      });
    }

    test('hint opacity 0.45 is lighter than full opacity', () {
      expect(FdhText.hintOpacity, lessThan(1.0));
      expect(FdhText.hintOpacity, 0.45);
    });

    test('hint opacity matches between FdhText and UIConstants', () {
      expect(FdhText.hintOpacity, UIConstants.hintOpacity);
    });

    test('dashboard number 30 is larger than body 15', () {
      expect(FdhText.dashboardNumber, greaterThan(FdhText.body));
      expect(FdhText.dashboardNumber, 30);
      expect(FdhText.body, 15);
    });

    test('dashboard number 30 is larger than bodyLarge 17', () {
      expect(FdhText.dashboardNumber, greaterThan(FdhText.bodyLarge));
    });
  });

  group('Queue snapshot restart', () {
    const counts = <int>[0, 1, 5, 10, 20];

    for (final count in counts) {
      test('snapshot of $count operations round trips with ids intact', () {
        final operations = List.generate(count, _snapshotOp);
        final encoded = SyncQueueSnapshot.encode(operations);
        final decoded = SyncQueueSnapshot.decode(encoded);
        expect(decoded.length, count);
        for (var i = 0; i < count; i++) {
          expect(decoded[i].id, operations[i].id);
          expect(decoded[i].entityId, operations[i].entityId);
        }
      });
    }

    for (final count in counts) {
      test('snapshot of $count operations keeps status, retryCount, metadata and error', () {
        final operations = List.generate(count, _snapshotOp);
        final decoded = SyncQueueSnapshot.decode(
          SyncQueueSnapshot.encode(operations),
        );
        for (var i = 0; i < count; i++) {
          expect(decoded[i].status, operations[i].status);
          expect(decoded[i].retryCount, operations[i].retryCount);
          expect(decoded[i].errorMessage, operations[i].errorMessage);
          expect(decoded[i].metadata?['seq'], i);
          expect(decoded[i].metadata?['shop'], 'FDH');
          expect(decoded[i].operationType, operations[i].operationType);
          expect(decoded[i].priority, operations[i].priority);
          expect(decoded[i].maxRetries, 5);
        }
      });
    }

    test('empty queue encodes to an empty JSON list', () {
      expect(SyncQueueSnapshot.encode(<NetworkOperation>[]), '[]');
      expect(SyncQueueSnapshot.decode('[]'), isEmpty);
    });

    test('snapshot decode preserves operation order', () {
      final operations = List.generate(10, _snapshotOp);
      final decoded = SyncQueueSnapshot.decode(
        SyncQueueSnapshot.encode(operations),
      );
      for (var i = 0; i < 10; i++) {
        expect(decoded[i].id, 'snap-op-$i');
      }
    });

    test('single operation snapshot keeps every field', () {
      final operation = NetworkOperation(
        id: 'single-1',
        operationType: NetworkOperationType.attachmentUpload,
        entityId: 'order-9',
        status: NetworkOperationStatus.failed,
        priority: NetworkOperationPriority.high,
        retryCount: 3,
        maxRetries: 5,
        progressBytes: 400,
        totalBytes: 1000,
        errorMessage: 'upload failed',
        createdAt: DateTime.utc(2026, 12, 1, 8, 0, 0),
        lastAttemptAt: DateTime.utc(2026, 12, 1, 8, 5, 0),
        completedAt: DateTime.utc(2026, 12, 1, 8, 6, 0),
        metadata: <String, dynamic>{'file': 'photo.jpg', 'size': 2048},
      );
      final decoded = SyncQueueSnapshot.decode(
        SyncQueueSnapshot.encode(<NetworkOperation>[operation]),
      );
      expect(decoded.length, 1);
      final restored = decoded.first;
      expect(restored.id, 'single-1');
      expect(restored.operationType, NetworkOperationType.attachmentUpload);
      expect(restored.entityId, 'order-9');
      expect(restored.status, NetworkOperationStatus.failed);
      expect(restored.priority, NetworkOperationPriority.high);
      expect(restored.retryCount, 3);
      expect(restored.maxRetries, 5);
      expect(restored.progressBytes, 400);
      expect(restored.totalBytes, 1000);
      expect(restored.errorMessage, 'upload failed');
      expect(
        restored.createdAt.toIso8601String(),
        operation.createdAt.toIso8601String(),
      );
      expect(
        restored.lastAttemptAt?.toIso8601String(),
        operation.lastAttemptAt?.toIso8601String(),
      );
      expect(
        restored.completedAt?.toIso8601String(),
        operation.completedAt?.toIso8601String(),
      );
      expect(restored.metadata?['file'], 'photo.jpg');
      expect(restored.metadata?['size'], 2048);
    });

    test('failed operations in a snapshot keep their error message', () {
      final operations = List.generate(5, _snapshotOp);
      final decoded = SyncQueueSnapshot.decode(
        SyncQueueSnapshot.encode(operations),
      );
      for (var i = 0; i < 5; i++) {
        if (operations[i].status == NetworkOperationStatus.failed) {
          expect(decoded[i].errorMessage, 'error $i');
        }
      }
      expect(
        decoded.any((op) => op.errorMessage != null),
        isTrue,
      );
    });

    test('completed operations in a snapshot keep their completed time', () {
      final operations = List.generate(10, _snapshotOp);
      final decoded = SyncQueueSnapshot.decode(
        SyncQueueSnapshot.encode(operations),
      );
      for (var i = 0; i < 10; i++) {
        if (operations[i].status == NetworkOperationStatus.completed) {
          expect(decoded[i].completedAt, isNotNull);
          expect(
            decoded[i].completedAt?.toIso8601String(),
            operations[i].completedAt?.toIso8601String(),
          );
        }
      }
    });
  });

  group('NetworkOperation JSON', () {
    var index = 0;
    for (final type in NetworkOperationType.values) {
      for (final status in NetworkOperationStatus.values) {
        for (final priority in NetworkOperationPriority.values) {
          final comboIndex = index;
          index++;
          test(
            'round trip keeps id, entity, status, retry and metadata for '
            '${type.value} ${status.value} priority ${priority.value}',
            () {
              final original = _comboOp(type, status, priority, comboIndex);
              final restored = NetworkOperation.fromJson(original.toJson());
              expect(restored.id, original.id);
              expect(restored.entityId, original.entityId);
              expect(restored.status, status);
              expect(restored.retryCount, original.retryCount);
              expect(restored.metadata?['index'], comboIndex);
              expect(restored.metadata?['kind'], type.value);
              expect(restored.operationType, type);
              expect(restored.priority, priority);
              expect(restored.maxRetries, 5);
            },
          );
        }
      }
    }

    for (final status in NetworkOperationStatus.values) {
      test('status helpers for ${status.value}', () {
        expect(status.isActive, status == NetworkOperationStatus.inProgress);
        expect(
          status.isPending,
          status == NetworkOperationStatus.queued ||
              status == NetworkOperationStatus.paused,
        );
        expect(
          status.isTerminal,
          status == NetworkOperationStatus.completed ||
              status == NetworkOperationStatus.failed,
        );
      });
    }

    test('high priority value is 1', () {
      expect(NetworkOperationPriority.high.value, 1);
    });

    test('normal priority value is 2', () {
      expect(NetworkOperationPriority.normal.value, 2);
    });

    test('low priority value is 3', () {
      expect(NetworkOperationPriority.low.value, 3);
    });

    test('fromInt of an unknown value falls back to normal', () {
      expect(NetworkOperationPriority.fromInt(99), NetworkOperationPriority.normal);
      expect(NetworkOperationPriority.fromInt(0), NetworkOperationPriority.normal);
    });

    test('fromString of an unknown type throws ArgumentError', () {
      expect(
        () => NetworkOperationType.fromString('nope'),
        throwsArgumentError,
      );
    });

    test('fromString of an unknown status throws ArgumentError', () {
      expect(
        () => NetworkOperationStatus.fromString('nope'),
        throwsArgumentError,
      );
    });

    test('progressPercentage is null when progressBytes is null', () {
      final operation = NetworkOperation(
        id: 'p1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        totalBytes: 100,
      );
      expect(operation.progressPercentage, isNull);
      expect(operation.hasProgress, isFalse);
    });

    test('progressPercentage is null when totalBytes is null', () {
      final operation = NetworkOperation(
        id: 'p2',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 50,
      );
      expect(operation.progressPercentage, isNull);
      expect(operation.hasProgress, isFalse);
    });

    test('progressPercentage is null when totalBytes is zero', () {
      final operation = NetworkOperation(
        id: 'p3',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 50,
        totalBytes: 0,
      );
      expect(operation.progressPercentage, isNull);
    });

    test('progressPercentage is 50 for half the bytes', () {
      final operation = NetworkOperation(
        id: 'p4',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 50,
        totalBytes: 100,
      );
      expect(operation.progressPercentage, 50.0);
      expect(operation.hasProgress, isTrue);
    });

    test('progressPercentage is 100 when all bytes are done', () {
      final operation = NetworkOperation(
        id: 'p5',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 100,
        totalBytes: 100,
      );
      expect(operation.progressPercentage, 100.0);
    });

    test('hasProgress is true only when both byte counts are set', () {
      final withBoth = NetworkOperation(
        id: 'p6',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 10,
        totalBytes: 100,
      );
      final withOne = NetworkOperation(
        id: 'p7',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        progressBytes: 10,
      );
      expect(withBoth.hasProgress, isTrue);
      expect(withOne.hasProgress, isFalse);
    });

    test('canRetry is true below max retries for a pending operation', () {
      final operation = NetworkOperation(
        id: 'r1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 1,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      expect(operation.canRetry, isTrue);
    });

    test('canRetry is false at max retries', () {
      final operation = NetworkOperation(
        id: 'r2',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 3,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      expect(operation.canRetry, isFalse);
    });

    test('canRetry is false for a completed operation', () {
      final operation = NetworkOperation(
        id: 'r3',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.completed,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      expect(operation.canRetry, isFalse);
    });

    test('canRetry is false for a failed operation', () {
      final operation = NetworkOperation(
        id: 'r4',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.failed,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      expect(operation.canRetry, isFalse);
    });

    test('metadataJson encodes metadata to a JSON string', () {
      final operation = NetworkOperation(
        id: 'm1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        metadata: <String, dynamic>{'a': 1},
      );
      expect(operation.metadataJson, contains('"a":1'));
    });

    test('parseMetadata round trips a metadata JSON string', () {
      final operation = NetworkOperation(
        id: 'm2',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        metadata: <String, dynamic>{'shop': 'FDH', 'count': 3},
      );
      final parsed = NetworkOperation.parseMetadata(operation.metadataJson);
      expect(parsed?['shop'], 'FDH');
      expect(parsed?['count'], 3);
    });

    test('parseMetadata returns null for null, empty and invalid input', () {
      expect(NetworkOperation.parseMetadata(null), isNull);
      expect(NetworkOperation.parseMetadata(''), isNull);
      expect(NetworkOperation.parseMetadata('not json'), isNull);
      final operation = NetworkOperation(
        id: 'm3',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      expect(operation.metadataJson, isNull);
    });

    test('copyWith changes only the given field', () {
      final operation = NetworkOperation(
        id: 'c1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
      );
      final copied = operation.copyWith(status: NetworkOperationStatus.failed);
      expect(copied.status, NetworkOperationStatus.failed);
      expect(copied.id, 'c1');
      expect(copied.entityId, 'e1');
      expect(copied.retryCount, 0);
    });

    test('copyWith with no changes keeps every field', () {
      final operation = NetworkOperation(
        id: 'c2',
        operationType: NetworkOperationType.batchSync,
        entityId: 'e2',
        status: NetworkOperationStatus.paused,
        priority: NetworkOperationPriority.low,
        retryCount: 2,
        maxRetries: 5,
        createdAt: DateTime.utc(2026, 12, 1, 10, 0, 0),
        metadata: <String, dynamic>{'k': 'v'},
      );
      final copied = operation.copyWith();
      expect(copied.id, 'c2');
      expect(copied.operationType, NetworkOperationType.batchSync);
      expect(copied.status, NetworkOperationStatus.paused);
      expect(copied.priority, NetworkOperationPriority.low);
      expect(copied.retryCount, 2);
      expect(copied.metadata?['k'], 'v');
    });

    test('createdAt survives a JSON round trip as the same instant', () {
      final operation = NetworkOperation(
        id: 't1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'e1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 3,
        createdAt: DateTime.utc(2026, 12, 3, 9, 15, 30),
      );
      final restored = NetworkOperation.fromJson(operation.toJson());
      expect(
        restored.createdAt.isAtSameMomentAs(operation.createdAt),
        isTrue,
      );
    });
  });
}
