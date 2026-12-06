import 'package:fdh/features/widget/presentation/screens/quick_add_screen.dart';
import 'package:fdh/features/widget/quick_add_input.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Opens the Quick Add screen from a host page so a successful save can
/// pop back to it, the way it pops back to the home screen in the app.
Future<void> _openQuickAdd(
  WidgetTester tester, {
  QuickAddSaveOrder? onSave,
  String? prefilledCustomerName,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => QuickAddScreen(
                    onSave: onSave,
                    prefilledCustomerName: prefilledCustomerName,
                  ),
                ),
              ),
              child: const Text('open quick add'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open quick add'));
  await tester.pumpAndSettle();
}

Future<void> _enterMeasurement(WidgetTester tester, String field, String value) async {
  final labelRow = find.ancestor(
    of: find.text(field),
    matching: find.byType(Row),
  ).first;
  final textField = find.descendant(
    of: labelRow,
    matching: find.byType(TextFormField),
  );
  await tester.enterText(textField, value);
}

void main() {
  group('QuickAddScreen', () {
    testWidgets('saving calls the offline save with cleaned input',
        (tester) async {
      final saved = <QuickAddInput>[];
      await _openQuickAdd(
        tester,
        onSave: (input) async {
          saved.add(input);
          return '2026-42';
        },
      );

      await tester.enterText(
        find.byKey(const Key('quick_add_customer_name')),
        '  Ali Raza ',
      );
      await tester.enterText(
        find.byKey(const Key('quick_add_phone')),
        '03001234567',
      );
      await _enterMeasurement(tester, 'Chest', ' 38 ');
      await tester.ensureVisible(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();

      expect(saved, hasLength(1));
      expect(saved.single.customerName, 'Ali Raza');
      expect(saved.single.phone, '03001234567');
      expect(saved.single.measurements, {'Chest': '38'});
      expect(saved.single.total, 0.0);
      expect(saved.single.paid, 0.0);
      expect(find.textContaining('2026-42'), findsOneWidget);
      expect(find.textContaining('saved offline'), findsOneWidget);
      expect(find.byType(QuickAddScreen), findsNothing);
    });

    testWidgets('validation errors are shown and nothing is saved',
        (tester) async {
      var saveCalls = 0;
      await _openQuickAdd(
        tester,
        onSave: (input) async {
          saveCalls++;
          return '2026-42';
        },
      );

      await tester.ensureVisible(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();

      expect(saveCalls, 0);
      expect(find.textContaining('Customer name is required.'), findsOneWidget);
      expect(find.textContaining('Add at least one measurement.'), findsOneWidget);
      expect(find.byType(QuickAddScreen), findsOneWidget);
    });

    testWidgets('a failed save shows a visible error and keeps the data',
        (tester) async {
      await _openQuickAdd(
        tester,
        onSave: (input) async => throw Exception('disk full'),
      );

      await tester.enterText(
        find.byKey(const Key('quick_add_customer_name')),
        'Ali Raza',
      );
      await _enterMeasurement(tester, 'Chest', '38');
      await tester.ensureVisible(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick_add_save')));
      await tester.pumpAndSettle();

      expect(find.textContaining('Could not save the order'), findsOneWidget);
      expect(find.byType(QuickAddScreen), findsOneWidget);
      final nameField = tester.widget<TextField>(
        find.byKey(const Key('quick_add_customer_name')),
      );
      expect(nameField.controller!.text, 'Ali Raza');
    });

    testWidgets('a deep link customer name is prefilled', (tester) async {
      await _openQuickAdd(
        tester,
        prefilledCustomerName: 'Hassan',
        onSave: (input) async => '2026-42',
      );

      final nameField = tester.widget<TextField>(
        find.byKey(const Key('quick_add_customer_name')),
      );
      expect(nameField.controller!.text, 'Hassan');
    });
  });
}
