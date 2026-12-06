// Tests for the WhatsApp staged flow: the four stages, their order,
// the button labels, the default messages, and per order persistence.
import 'package:fdh/features/orders/presentation/widgets/whatsapp_stage_button.dart';
import 'package:fdh/shared/services/core/app_language.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WhatsAppStage', () {
    test('stages advance in order: initial, welcome, update, question', () {
      expect(WhatsAppStage.initial.next, WhatsAppStage.welcome);
      expect(WhatsAppStage.welcome.next, WhatsAppStage.update);
      expect(WhatsAppStage.update.next, WhatsAppStage.question);
      // After a question the shop can keep sending updates.
      expect(WhatsAppStage.question.next, WhatsAppStage.update);
    });

    test('button labels match the stage', () {
      expect(
        WhatsAppStage.initial.buttonLabel(AppLanguage.english),
        'Send Welcome Message',
      );
      expect(
        WhatsAppStage.welcome.buttonLabel(AppLanguage.english),
        'Send Update',
      );
      expect(
        WhatsAppStage.update.buttonLabel(AppLanguage.english),
        'Ask a Question',
      );
      expect(
        WhatsAppStage.question.buttonLabel(AppLanguage.english),
        'Send Update',
      );
    });

    test('stage survives a storage round trip', () {
      for (final stage in WhatsAppStage.values) {
        expect(
          WhatsAppStageLabel.fromStorage(stage.storageValue),
          stage,
        );
      }
      expect(WhatsAppStageLabel.fromStorage('nonsense'), WhatsAppStage.initial);
      expect(WhatsAppStageLabel.fromStorage(null), WhatsAppStage.initial);
    });
  });

  group('WhatsAppMessages', () {
    const shop = 'DulhaHouse';
    const customer = 'Ahmed';
    const orderNumber = '42';
    const delivery = '10/12/2026';

    test('welcome message is extensive and names the order', () {
      final message = WhatsAppMessages.welcome(
        shopName: shop,
        customerName: customer,
        orderNumber: orderNumber,
        deliveryDate: delivery,
      );
      expect(message, contains(shop));
      expect(message, contains(customer));
      expect(message, contains(orderNumber));
      expect(message, contains(delivery));
      expect(message.length, greaterThan(200));
    });

    test('update message names the order and the delivery date', () {
      final message = WhatsAppMessages.update(
        shopName: shop,
        customerName: customer,
        orderNumber: orderNumber,
        deliveryDate: delivery,
      );
      expect(message, contains(orderNumber));
      expect(message, contains(delivery));
    });

    test('question message asks for a reply', () {
      final message = WhatsAppMessages.question(
        shopName: shop,
        customerName: customer,
        orderNumber: orderNumber,
      );
      expect(message, contains(orderNumber));
      expect(message.toLowerCase(), contains('reply'));
    });

    test('forStage picks the right message per stage', () {
      String at(WhatsAppStage stage) => WhatsAppMessages.forStage(
        stage,
        shopName: shop,
        customerName: customer,
        orderNumber: orderNumber,
        deliveryDate: delivery,
      );
      expect(at(WhatsAppStage.initial), contains('Thank you for placing'));
      expect(at(WhatsAppStage.welcome), contains('update on your order'));
      expect(at(WhatsAppStage.update), contains('confirm one detail'));
      expect(at(WhatsAppStage.question), contains('update on your order'));
    });
  });

  group('WhatsAppStageStore', () {
    test('starts at initial and persists per order', () async {
      final store = WhatsAppStageStore.test();
      expect(store.stageFor('order-1'), WhatsAppStage.initial);
      await store.setStage('order-1', WhatsAppStage.welcome);
      expect(store.stageFor('order-1'), WhatsAppStage.welcome);
      // Another order is unaffected.
      expect(store.stageFor('order-2'), WhatsAppStage.initial);
      await store.setStage('order-1', WhatsAppStage.update);
      expect(store.stageFor('order-1'), WhatsAppStage.update);
    });
  });
}
