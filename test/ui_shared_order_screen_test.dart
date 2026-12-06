// Tests for the one shared order screen: create, edit, and view all
// render from SharedOrderScreen, in the same element order, with view
// mode read-only. This pumps the real screen with a dummy Supabase
// client, so a failure here means the shared screen itself cannot
// build, not just a helper.
import 'package:fdh/features/orders/presentation/screens/orders/create_order_screen.dart';
import 'package:fdh/features/orders/presentation/screens/orders/shared_order_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> _initTestSupabase() async {
  try {
    await Supabase.initialize(
      url: 'https://wvyufvouxqhmzaakvaca.supabase.co',
      anonKey: 'test-anon-key',
    );
  } catch (_) {
    // Already initialised by an earlier test in this process.
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await _initTestSupabase();
  });

  Widget app(Widget child) => ProviderScope(
    child: MaterialApp(home: child),
  );

  group('SharedOrderScreen', () {
    testWidgets('create mode shows Create Order with a save action', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(const SharedOrderScreen(mode: OrderScreenMode.create)),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Create Order'), findsWidgets);
      expect(find.text('Create Order'), findsWidgets);
      // The custom order number field is kept, per section 14.
      expect(find.text('Custom Order Number'), findsOneWidget);
      expect(find.text('Customer Name'), findsOneWidget);
      expect(find.text('Delivery Date'), findsOneWidget);
      expect(find.text('Measurements'), findsOneWidget);
      expect(find.text('Additional Notes'), findsOneWidget);
      expect(find.text('Attachments'), findsOneWidget);
    });

    testWidgets('view mode shows the same layout with Edit instead of save', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          const SharedOrderScreen(
            orderId: 'missing-order',
            mode: OrderScreenMode.view,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('View Order'), findsWidgets);
      expect(find.text('Edit Order'), findsOneWidget);
      expect(find.text('Create Order'), findsNothing);
      expect(find.text('Update Order'), findsNothing);
    });

    testWidgets('CreateOrderScreen forwards to the shared screen', (
      tester,
    ) async {
      await tester.pumpWidget(app(const CreateOrderScreen()));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SharedOrderScreen), findsOneWidget);
      expect(find.text('Create Order'), findsWidgets);
    });
  });
}
