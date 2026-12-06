import 'package:fdh/features/widget/quick_add_input.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanMeasurements', () {
    test('drops empty values and trims keys and values', () {
      final cleaned = cleanMeasurements({
        'Chest': ' 38 ',
        'Arm': '',
        '  Neck  ': ' 15 ',
        '': '12',
      });
      expect(cleaned, {'Chest': '38', 'Neck': '15'});
    });

    test('keeps unknown keys so future fields round trip', () {
      final cleaned = cleanMeasurements({'Future Field': '10'});
      expect(cleaned, {'Future Field': '10'});
    });
  });

  group('validateQuickAddInput', () {
    test('valid input has no errors', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '03001234567',
        measurements: {'Chest': '38', 'Arm': '24'},
      );
      expect(errors, isEmpty);
    });

    test('empty customer name is an error', () {
      final errors = validateQuickAddInput(
        customerName: '   ',
        phone: '',
        measurements: {'Chest': '38'},
      );
      expect(errors, contains('Customer name is required.'));
    });

    test('no measurements at all is an error', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '',
        measurements: {'Chest': '', 'Arm': '  '},
      );
      expect(errors, contains('Add at least one measurement.'));
    });

    test('a too short phone number is an error', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '123',
        measurements: {'Chest': '38'},
      );
      expect(errors, contains('Phone number looks too short, check it and try again.'));
    });

    test('an empty phone number is fine, phone is optional', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '',
        measurements: {'Chest': '38'},
      );
      expect(errors, isEmpty);
    });

    test('a non numeric known measurement is an error', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '',
        measurements: {'Chest': 'wide'},
      );
      expect(errors, contains('"Chest" must be a number.'));
    });

    test('Shoulder and Turban accept alphanumeric values', () {
      final errors = validateQuickAddInput(
        customerName: 'Ali Raza',
        phone: '',
        measurements: {'Shoulder': '17A', 'Turban': 'XL'},
      );
      expect(errors, isEmpty);
    });

    test('several problems are all reported at once', () {
      final errors = validateQuickAddInput(
        customerName: '',
        phone: '12',
        measurements: {},
      );
      expect(errors.length, 3);
    });
  });

  group('buildQuickAddInput', () {
    test('builds a cleaned input with trimmed fields', () {
      final errors = <String>[];
      final input = buildQuickAddInput(
        customerName: '  Ali Raza ',
        phone: ' 03001234567 ',
        deliveryDate: DateTime.utc(2026, 12, 20),
        measurements: {'Chest': ' 38 ', 'Arm': ''},
        notes: '  Urgent  ',
        errors: errors,
      );
      expect(errors, isEmpty);
      expect(input, isNotNull);
      expect(input!.customerName, 'Ali Raza');
      expect(input.phone, '03001234567');
      expect(input.measurements, {'Chest': '38'});
      expect(input.notes, 'Urgent');
      expect(input.total, 0.0);
      expect(input.paid, 0.0);
    });

    test('returns null and fills errors when invalid', () {
      final errors = <String>[];
      final input = buildQuickAddInput(
        customerName: '',
        phone: '',
        deliveryDate: DateTime.utc(2026, 12, 20),
        measurements: {},
        errors: errors,
      );
      expect(input, isNull);
      expect(errors, isNotEmpty);
    });

    test('blank notes become null', () {
      final input = buildQuickAddInput(
        customerName: 'Ali',
        phone: '',
        deliveryDate: DateTime.utc(2026, 12, 20),
        measurements: {'Chest': '38'},
        notes: '   ',
      );
      expect(input!.notes, isNull);
    });
  });

  group('defaultQuickAddDeliveryDate', () {
    test('defaults to seven days from now', () {
      final now = DateTime(2026, 12, 6, 10);
      expect(
        defaultQuickAddDeliveryDate(now),
        DateTime(2026, 12, 13, 10),
      );
    });
  });
}
