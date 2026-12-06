// Tests for reminder settings, notes limits, image limits, language,
// measurement diagrams, the theme tokens, and Add to Contacts.
import 'dart:io';

import 'package:fdh/shared/constants/app_theme.dart';
import 'package:fdh/shared/constants/notes_limits.dart';
import 'package:fdh/shared/services/core/app_language.dart';
import 'package:fdh/shared/services/notifications/reminder_settings.dart';
import 'package:fdh/shared/services/platform/add_to_contacts_service.dart';
import 'package:fdh/shared/services/media/image_limits.dart';
import 'package:fdh/shared/widgets/measurement_diagram.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ReminderSettings', () {
    test('defaults are enabled with 1, 5, and 7 day reminders at 2 PM', () {
      const settings = ReminderSettings();
      expect(settings.enabled, isTrue);
      expect(settings.daysBeforeDelivery, <int>{1, 5, 7});
      expect(settings.timeOfDay.hour, 14);
      expect(settings.dayLabels, ['1d', '5d', '7d']);
    });

    test('JSON round trip keeps days, time, and enabled', () {
      const settings = ReminderSettings(
        enabled: true,
        daysBeforeDelivery: <int>{1, 3},
        timeOfDay: TimeOfDay(hour: 10, minute: 30),
      );
      final restored = ReminderSettings.fromJson(settings.toJson());
      expect(restored, settings);
    });

    test('invalid days fall back to the defaults', () {
      final settings = ReminderSettings.fromJson({
        'enabled': true,
        'daysBeforeDelivery': [99, -1, 'x'],
        'hour': 25,
        'minute': 70,
      });
      expect(settings.daysBeforeDelivery, <int>{1, 5, 7});
      expect(settings.timeOfDay.hour, 23);
      expect(settings.timeOfDay.minute, 59);
    });

    test('settings are stored per account, not shared', () async {
      final store = ReminderSettingsStore.test();
      const a = ReminderSettings(daysBeforeDelivery: <int>{1});
      const b = ReminderSettings(daysBeforeDelivery: <int>{7});
      await store.save('account-a', a);
      await store.save('account-b', b);
      expect(store.settingsFor('account-a'), a);
      expect(store.settingsFor('account-b'), b);
      expect(store.settingsFor('account-c'), const ReminderSettings());
    });
  });

  group('NotesLimits', () {
    test('500 characters is allowed, 501 is not', () {
      expect(NotesLimits.validate('a' * 500), isNull);
      expect(NotesLimits.validate('a' * 501), isNotNull);
      expect(NotesLimits.isTooLong('a' * 501), isTrue);
      expect(NotesLimits.isTooLong('hello'), isFalse);
    });

    test('counter and message name the limit', () {
      expect(NotesLimits.counterText(12), '12/500');
      expect(NotesLimits.limitMessage, contains('500'));
    });
  });

  group('ImageLimits', () {
    test('accepts JPG, PNG, and WebP under 10 MB', () {
      final file = File('/tmp/photo.jpg');
      expect(ImageLimits.validateFile(file, 1024), isNull);
      expect(ImageLimits.validateFile(File('/tmp/a.png'), 9 * 1024 * 1024), isNull);
      expect(ImageLimits.validateFile(File('/tmp/a.webp'), 100), isNull);
    });

    test('rejects other formats, empty files, and files over 10 MB', () {
      expect(
        ImageLimits.validateFile(File('/tmp/a.gif'), 100),
        contains('JPG, PNG, or WebP'),
      );
      expect(
        ImageLimits.validateFile(File('/tmp/a.heic'), 100),
        contains('JPG, PNG, or WebP'),
      );
      expect(
        ImageLimits.validateFile(File('/tmp/a.jpg'), 0),
        contains('empty'),
      );
      expect(
        ImageLimits.validateFile(File('/tmp/a.jpg'), 11 * 1024 * 1024),
        contains('10 MB'),
      );
    });
  });

  group('AppLanguage', () {
    test('every key has an English and an Urdu string', () {
      const keys = <String>[
        'create_order',
        'edit_order',
        'view_order',
        'order_details',
        'customer_name',
        'phone',
        'delivery_date',
        'measurements',
        'notes',
        'dashboard',
        'settings',
        'reminders',
        'language',
        'add_to_contacts',
        'send_welcome_message',
        'send_update',
        'ask_a_question',
        'notes_limit',
        'image_too_large',
        'whatsapp_not_installed',
      ];
      for (final key in keys) {
        expect(AppStrings.hasKey(key), isTrue, reason: key);
        final en = AppStrings.text(key, AppLanguage.english);
        final ur = AppStrings.text(key, AppLanguage.urdu);
        expect(en, isNotEmpty);
        expect(ur, isNotEmpty);
        expect(ur, isNot(en), reason: key);
      }
    });

    test('language service toggles and keeps its value', () async {
      final service = LanguageService.test();
      expect(service.language, AppLanguage.english);
      await service.setLanguage(AppLanguage.urdu);
      expect(service.language, AppLanguage.urdu);
      expect(service.text('create_order'), isNot('Create Order'));
    });
  });

  group('MeasurementDiagram', () {
    test('every measurement field maps to a region, except Turban and Shoe', () {
      expect(measurementRegionForField('Chest'), 'chest');
      expect(measurementRegionForField('Shoulder'), 'shoulder');
      expect(measurementRegionForField('Kurta Length'), 'kurtaLength');
      expect(measurementRegionForField('Length'), 'pantLength');
      expect(measurementRegionForField('Waist'), 'waist');
      expect(measurementRegionForField('Knee'), 'knee');
      expect(measurementRegionForField('Bottom'), 'bottom');
      expect(measurementRegionForField('Turban'), isNull);
      expect(measurementRegionForField('Shoe'), isNull);
    });

    test('the highlighted region gets the accent fill', () {
      final highlighted = measurementDiagramSvg('chest');
      final plain = measurementDiagramSvg(null);
      expect(highlighted, contains('#3E6D7E'));
      expect(plain, isNot(contains('#3E6D7E')));
      expect(plain, contains('#D7E2E5'));
    });
  });

  group('FdhTheme tokens', () {
    test('one background, one card, one inner container, all different', () {
      expect(FdhColors.background, isNot(FdhColors.card));
      expect(FdhColors.card, isNot(FdhColors.innerContainer));
      expect(FdhColors.background, isNot(FdhColors.innerContainer));
    });

    test('chart uses one hue family, never a rainbow', () {
      expect(FdhColors.chartShades.length, 5);
      expect(FdhColors.chartShades.first, FdhColors.primary);
      // All chart shades share the primary hue: low saturation blues.
      for (final shade in FdhColors.chartShades) {
        final hsl = HSLColor.fromColor(shade);
        expect(hsl.hue, inInclusiveRange(185, 205));
        expect(hsl.saturation, lessThan(0.45));
      }
    });

    test('font scale grows with hierarchy and hints stay light', () {
      expect(FdhText.display, greaterThan(FdhText.headline));
      expect(FdhText.headline, greaterThan(FdhText.title));
      expect(FdhText.title, greaterThan(FdhText.body));
      expect(FdhText.body, greaterThan(FdhText.caption));
      expect(FdhText.dashboardNumber, greaterThan(FdhText.bodyLarge));
      expect(FdhText.hintOpacity, 0.45);
    });

    test('light and dark themes build from the same tokens', () {
      expect(FdhTheme.light.scaffoldBackgroundColor, FdhColors.background);
      expect(FdhTheme.dark.scaffoldBackgroundColor, FdhColors.backgroundDark);
      expect(FdhTheme.light.cardColor, FdhColors.card);
      expect(FdhTheme.light.appBarTheme.elevation, 0);
    });
  });

  group('AddToContactsService', () {
    test('builds a contact with Shop as the surname', () {
      final contact = AddToContactsService.buildContact(
        customerName: 'Ahmed Raza',
        phone: '03001234567',
      );
      expect(contact.name.first, 'Ahmed Raza');
      expect(contact.name.last, 'Shop');
      expect(contact.displayName, 'Ahmed Raza Shop');
      expect(contact.phones.first.number, '03001234567');
    });

    test('empty name or phone fails with a visible error', () async {
      final noName = await AddToContactsService.addToContacts(
        customerName: '  ',
        phone: '03001234567',
      );
      expect(noName.saved, isFalse);
      expect(noName.error, contains('customer name'));
      final noPhone = await AddToContactsService.addToContacts(
        customerName: 'Ahmed',
        phone: '  ',
      );
      expect(noPhone.saved, isFalse);
      expect(noPhone.error, contains('phone number'));
    });
  });
}
