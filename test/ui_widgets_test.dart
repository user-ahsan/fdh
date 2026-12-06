// Widget tests: reminder pills are visibly different from order pills,
// notes enforce their limit with a visible counter, the WhatsApp staged
// button shows its stage label and opens a menu on long press, the
// language switch toggles, the measurement diagram highlights, and the
// refresh banner appears at the top.
import 'package:fdh/features/orders/presentation/widgets/order_notes_field.dart';
import 'package:fdh/features/orders/presentation/widgets/whatsapp_stage_button.dart';
import 'package:fdh/shared/services/core/app_language.dart';
import 'package:fdh/shared/services/notifications/reminder_settings.dart';
import 'package:fdh/shared/widgets/dynamic_island_refresh.dart';
import 'package:fdh/shared/widgets/language_switch_button.dart';
import 'package:fdh/shared/widgets/measurement_diagram.dart';
import 'package:fdh/shared/widgets/order_reminder_widget.dart';
import 'package:fdh/shared/widgets/whatsapp_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('OrderReminderWidget pills', () {
    testWidgets('shows 1d, 5d, 7d pills when enabled, none when off', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const OrderReminderWidget(
            reminderEnabled: true,
            onReminderEnabledChanged: _noop,
          ),
        ),
      );
      expect(find.text('1d'), findsOneWidget);
      expect(find.text('5d'), findsOneWidget);
      expect(find.text('7d'), findsOneWidget);

      await tester.pumpWidget(
        _app(
          const OrderReminderWidget(
            reminderEnabled: false,
            onReminderEnabledChanged: _noop,
          ),
        ),
      );
      expect(find.text('1d'), findsNothing);
      expect(find.text('No reminder set'), findsOneWidget);
    });

    testWidgets('reminder pills are small outlined squares, not big filled pills', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(
          const OrderReminderWidget(
            reminderEnabled: true,
            onReminderEnabledChanged: _noop,
          ),
        ),
      );
      // The pill container is found through its key, and its border
      // radius is 6, square cornered, unlike the fully rounded
      // delivery date pills above it.
      final pill = tester.widget<InkWell>(
        find.byKey(const ValueKey<String>('reminder_pill_1d')),
      );
      expect(pill.borderRadius, BorderRadius.circular(6));
      // The pill carries a bell mark, the order pills carry none.
      expect(find.byIcon(Icons.notifications_none), findsWidgets);
    });

    testWidgets('tapping a pill reports the new day set', (tester) async {
      var reported = const ReminderSettings();
      await tester.pumpWidget(
        _app(
          OrderReminderWidget(
            reminderEnabled: true,
            onReminderEnabledChanged: _noop,
            onSettingsChanged: (next) => reported = next,
          ),
        ),
      );
      await tester.tap(find.text('3d'));
      expect(reported.daysBeforeDelivery, contains(3));
      expect(reported.daysBeforeDelivery, containsAll(<int>[1, 5, 7]));
    });
  });

  group('OrderNotesField', () {
    testWidgets('shows a 0/500 counter and the limit message', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_app(OrderNotesField(controller: controller)));
      expect(find.byKey(const ValueKey<String>('notes_counter')), findsOneWidget);
      expect(find.text('0/500'), findsOneWidget);
      expect(find.text('Notes are limited to 500 characters'), findsOneWidget);
    });

    testWidgets('typing past 500 characters is blocked, not silently dropped', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_app(OrderNotesField(controller: controller)));
      await tester.enterText(find.byType(TextFormField), 'x' * 600);
      await tester.pump();
      expect(controller.text.length, 500);
      expect(find.text('500/500'), findsOneWidget);
    });
  });

  group('WhatsApp staged button', () {
    // The url_launcher platform channel never answers in a widget test,
    // so answer canLaunch with false: WhatsApp is not installed here.
    setUp(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            (call) async => false,
          );
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/url_launcher'),
            null,
          );
    });
    testWidgets('starts as Send Welcome Message with a WhatsApp glyph', (
      tester,
    ) async {
      final store = WhatsAppStageStore.test();
      await tester.pumpWidget(
        _app(
          WhatsAppStageButton(
            orderId: 'order-1',
            customerName: 'Ahmed',
            phone: '03001234567',
            orderNumber: '42',
            deliveryDate: '10/12/2026',
            shopName: 'DulhaHouse',
            store: store,
            language: AppLanguage.english,
          ),
        ),
      );
      expect(find.text('Send Welcome Message'), findsOneWidget);
      expect(find.byType(WhatsAppIcon), findsOneWidget);
    });

    testWidgets('long press shows the menu with all three messages', (
      tester,
    ) async {
      final store = WhatsAppStageStore.test();
      await tester.pumpWidget(
        _app(
          WhatsAppStageButton(
            orderId: 'order-1',
            customerName: 'Ahmed',
            phone: '03001234567',
            orderNumber: '42',
            deliveryDate: '10/12/2026',
            shopName: 'DulhaHouse',
            store: store,
            language: AppLanguage.english,
          ),
        ),
      );
      await tester.longPress(find.text('Send Welcome Message'));
      await tester.pumpAndSettle();
      expect(find.text('Send Welcome Message'), findsWidgets);
      expect(find.text('Send Update'), findsOneWidget);
      expect(find.text('Ask a Question'), findsOneWidget);
    });

    testWidgets('tap without WhatsApp installed shows a visible error', (
      tester,
    ) async {
      final store = WhatsAppStageStore.test();
      await tester.pumpWidget(
        _app(
          WhatsAppStageButton(
            orderId: 'order-1',
            customerName: 'Ahmed',
            phone: '03001234567',
            orderNumber: '42',
            deliveryDate: '10/12/2026',
            shopName: 'DulhaHouse',
            store: store,
            language: AppLanguage.english,
          ),
        ),
      );
      await tester.tap(find.text('Send Welcome Message'));
      await tester.pumpAndSettle();
      expect(find.text('WhatsApp is not installed on this device.'), findsOneWidget);
      // The stage does not advance when nothing was sent.
      expect(store.stageFor('order-1'), WhatsAppStage.initial);
    });

    testWidgets('a welcome stage shows Send Update', (tester) async {
      final store = WhatsAppStageStore.test();
      await store.setStage('order-9', WhatsAppStage.welcome);
      await tester.pumpWidget(
        _app(
          WhatsAppStageButton(
            orderId: 'order-9',
            customerName: 'Ahmed',
            phone: '03001234567',
            orderNumber: '42',
            deliveryDate: '10/12/2026',
            shopName: 'DulhaHouse',
            store: store,
            language: AppLanguage.english,
          ),
        ),
      );
      expect(find.text('Send Update'), findsOneWidget);
    });
  });

  group('LanguageSwitchButton', () {
    testWidgets('tapping toggles English to Urdu', (tester) async {
      // The button reads the app wide singleton, which starts in
      // English in a fresh test process.
      expect(LanguageService.instance.language, AppLanguage.english);
      await tester.pumpWidget(_app(const LanguageSwitchButton()));
      await tester.tap(
        find.byKey(const ValueKey<String>('language_switch_button')),
      );
      await tester.pump();
      expect(LanguageService.instance.language, AppLanguage.urdu);
      // Put it back, so no later test sees Urdu.
      await LanguageService.instance.setLanguage(AppLanguage.english);
    });
  });

  group('MeasurementDiagram', () {
    testWidgets('names the focused field, and the plain hint otherwise', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(const MeasurementDiagram(highlightedField: 'Chest')),
      );
      expect(find.text('Measuring: Chest'), findsOneWidget);
      await tester.pumpWidget(
        _app(const MeasurementDiagram(highlightedField: null)),
      );
      expect(
        find.text('Tap a measurement field to see where it is measured'),
        findsOneWidget,
      );
    });
  });

  group('Top refresh banner', () {
    testWidgets('appears at the top and dismisses itself', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => ElevatedButton(
              onPressed: () =>
                  showTopRefreshBanner(context, 'Sync complete'),
              child: const Text('Refresh'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Refresh'));
      await tester.pump();
      expect(
        find.byKey(const ValueKey<String>('top_refresh_banner')),
        findsOneWidget,
      );
      expect(find.text('Sync complete'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(
        find.byKey(const ValueKey<String>('top_refresh_banner')),
        findsNothing,
      );
    });
  });
}

void _noop(bool enabled) {}
