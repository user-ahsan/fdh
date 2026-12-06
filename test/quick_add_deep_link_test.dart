import 'package:fdh/features/widget/quick_add_deep_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('QuickAddDeepLink.parse', () {
    test('fdh://quick-add opens Quick Add', () {
      final result = QuickAddDeepLink.parse(Uri.parse('fdh://quick-add'));
      expect(result.isQuickAdd, isTrue);
      expect(result.target, QuickAddDeepLinkTarget.quickAdd);
      expect(result.prefilledCustomerName, isNull);
      expect(result.fallbackMessage, isNull);
    });

    test('fdh://quick-add with a customer prefills the name', () {
      final result = QuickAddDeepLink.parse(
        Uri.parse('fdh://quick-add?customer=Ali%20Raza'),
      );
      expect(result.isQuickAdd, isTrue);
      expect(result.prefilledCustomerName, 'Ali Raza');
    });

    test('blank customer query param is ignored', () {
      final result = QuickAddDeepLink.parse(
        Uri.parse('fdh://quick-add?customer=%20%20'),
      );
      expect(result.isQuickAdd, isTrue);
      expect(result.prefilledCustomerName, isNull);
    });

    test('the documented widget URI constant parses to Quick Add', () {
      final result = QuickAddDeepLink.parse(Uri.parse(quickAddDeepLinkUri));
      expect(result.isQuickAdd, isTrue);
    });

    test('null URI means a normal open, target is home', () {
      final result = QuickAddDeepLink.parse(null);
      expect(result.target, QuickAddDeepLinkTarget.home);
      expect(result.isUnknown, isFalse);
    });

    test('unknown scheme is unknown with a visible fallback message', () {
      final result = QuickAddDeepLink.parse(
        Uri.parse('https://example.com/quick-add'),
      );
      expect(result.isUnknown, isTrue);
      expect(result.fallbackMessage, isNotNull);
      expect(result.fallbackMessage, contains('could not be opened'));
    });

    test('unknown host is unknown with a visible fallback message', () {
      final result = QuickAddDeepLink.parse(Uri.parse('fdh://orders'));
      expect(result.isUnknown, isTrue);
      expect(result.fallbackMessage, contains('orders'));
    });

    test('empty scheme is unknown, never a throw', () {
      final result = QuickAddDeepLink.parse(Uri.parse('quick-add'));
      expect(result.isUnknown, isTrue);
    });
  });

  group('QuickAddDeepLink.parseString', () {
    test('null and blank strings mean a normal open', () {
      expect(
        QuickAddDeepLink.parseString(null).target,
        QuickAddDeepLinkTarget.home,
      );
      expect(
        QuickAddDeepLink.parseString('   ').target,
        QuickAddDeepLinkTarget.home,
      );
    });

    test('garbage string is unknown with a fallback message, never a throw', () {
      final result = QuickAddDeepLink.parseString('::::not a uri::::');
      expect(result.isUnknown, isTrue);
      expect(result.fallbackMessage, isNotNull);
    });

    test('valid widget link string opens Quick Add', () {
      final result = QuickAddDeepLink.parseString('fdh://quick-add');
      expect(result.isQuickAdd, isTrue);
    });
  });
}
