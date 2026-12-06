// WhatsApp staged flow for a new order.
//
// The four stages, in order:
//   1. initial, nothing sent yet, button reads "Send Welcome Message".
//   2. welcome, the welcome message was sent, button reads "Send Update".
//   3. update, an update was sent, button reads "Ask a Question".
//   4. question, a question was sent, button reads "Send Update" again
//      so the shop can keep sending updates after the question.
//
// How sent is detected, exactly:
//   Launching WhatsApp does NOT prove a message was sent. Android and
//   iOS give the app no callback for that, and url_launcher only reports
//   whether the other app opened. So the stage advances only when the
//   user confirms. After the launch returns to this app, a confirmation
//   dialog asks "Was the WhatsApp message sent?" with Yes and No.
//   Yes advances the stage and persists it. No leaves the stage
//   unchanged. If the user never returns to the app, nothing is
//   recorded and the stage stays where it was. That is deliberate:
//   an unconfirmed send is never recorded as sent.
//
// The stage is persisted per order id in SharedPreferences, so it
// survives an app restart. Tapping the button sends the current stage
// message in WhatsApp. Long pressing the button shows a menu with the
// other messages, so updates and options stay reachable at every
// stage. Tapping the plain WhatsApp icon elsewhere shows the menu and
// never goes straight to WhatsApp.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../shared/services/core/app_language.dart';
import '../../../../shared/widgets/whatsapp_icon.dart';

enum WhatsAppStage { initial, welcome, update, question }

extension WhatsAppStageLabel on WhatsAppStage {
  /// Label for the main action button at this stage.
  String buttonLabel(AppLanguage language) {
    switch (this) {
      case WhatsAppStage.initial:
        return AppStrings.text('send_welcome_message', language);
      case WhatsAppStage.welcome:
        return AppStrings.text('send_update', language);
      case WhatsAppStage.update:
        return AppStrings.text('ask_a_question', language);
      case WhatsAppStage.question:
        return AppStrings.text('send_update', language);
    }
  }

  String get storageValue => name;

  static WhatsAppStage fromStorage(String? value) =>
      WhatsAppStage.values.firstWhere(
        (stage) => stage.storageValue == value,
        orElse: () => WhatsAppStage.initial,
      );

  /// The stage the flow moves to after a confirmed send at this stage.
  WhatsAppStage get next {
    switch (this) {
      case WhatsAppStage.initial:
        return WhatsAppStage.welcome;
      case WhatsAppStage.welcome:
        return WhatsAppStage.update;
      case WhatsAppStage.update:
        return WhatsAppStage.question;
      case WhatsAppStage.question:
        return WhatsAppStage.update;
    }
  }
}

/// Default extensive messages. [shopName], [customerName], [orderNumber],
/// and [deliveryDate] are filled in from the order. The welcome message
/// is the long default the shop sends first, the update message reports
/// progress, and the question message asks for anything still missing.
class WhatsAppMessages {
  WhatsAppMessages._();

  static String welcome({
    required String shopName,
    required String customerName,
    required String orderNumber,
    required String deliveryDate,
  }) =>
      'Assalam-o-Alaikum $customerName, this is $shopName. '
      'Thank you for placing your order with us. Your order number is '
      '$orderNumber and your delivery date is $deliveryDate. '
      'We have started working on your order and we will keep you updated '
      'at every step. If you have any measurements, design details, or '
      'changes to share, please reply to this message and we will note '
      'them right away. Thank you for choosing $shopName.';

  static String update({
    required String shopName,
    required String customerName,
    required String orderNumber,
    required String deliveryDate,
  }) =>
      'Assalam-o-Alaikum $customerName, this is $shopName with an update '
      'on your order $orderNumber. Your order is in progress and is on '
      'schedule for delivery on $deliveryDate. We will message you again '
      'as soon as it is ready for collection or delivery. If you need any '
      'change, please reply to this message. Thank you.';

  static String question({
    required String shopName,
    required String customerName,
    required String orderNumber,
  }) =>
      'Assalam-o-Alaikum $customerName, this is $shopName regarding your '
      'order $orderNumber. Could you please confirm one detail for us so '
      'we can finish your order without delay? Please reply to this '
      'message with your answer, and thank you for your time.';

  static String forStage(
    WhatsAppStage stage, {
    required String shopName,
    required String customerName,
    required String orderNumber,
    required String deliveryDate,
  }) {
    switch (stage) {
      case WhatsAppStage.initial:
        return welcome(
          shopName: shopName,
          customerName: customerName,
          orderNumber: orderNumber,
          deliveryDate: deliveryDate,
        );
      case WhatsAppStage.welcome:
      case WhatsAppStage.question:
        return update(
          shopName: shopName,
          customerName: customerName,
          orderNumber: orderNumber,
          deliveryDate: deliveryDate,
        );
      case WhatsAppStage.update:
        return question(
          shopName: shopName,
          customerName: customerName,
          orderNumber: orderNumber,
        );
    }
  }
}

/// Persists one [WhatsAppStage] per order id. Pure storage, no UI, so it
/// is unit testable without a widget tree.
class WhatsAppStageStore {
  WhatsAppStageStore._(this._prefs);

  factory WhatsAppStageStore.withPrefs(SharedPreferences prefs) =>
      WhatsAppStageStore._(prefs);

  static const String _key = 'whatsapp_stages_v1';

  final SharedPreferences? _prefs;
  final Map<String, WhatsAppStage> _memory = <String, WhatsAppStage>{};

  factory WhatsAppStageStore.test() => WhatsAppStageStore._(null);

  static Future<WhatsAppStageStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    final store = WhatsAppStageStore._(prefs);
    store._loadFromPrefs();
    return store;
  }

  void _loadFromPrefs() {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      for (final entry in decoded.entries) {
        _memory[entry.key] = WhatsAppStageLabel.fromStorage(
          entry.value as String?,
        );
      }
    } catch (_) {
      // A corrupt stage map must never break the app, stages fall back
      // to initial and are rewritten on the next confirmed send.
    }
  }

  WhatsAppStage stageFor(String orderId) =>
      _memory[orderId] ?? WhatsAppStage.initial;

  Future<void> setStage(String orderId, WhatsAppStage stage) async {
    _memory[orderId] = stage;
    await _prefs?.setString(
      _key,
      jsonEncode(
        _memory.map((key, value) => MapEntry(key, value.storageValue)),
      ),
    );
  }
}

/// Opens WhatsApp for [phone] with [message]. Returns true only when the
/// other app was launched. It never claims the message was sent.
Future<bool> launchWhatsAppWithMessage(String phone, String message) async {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  final text = Uri.encodeComponent(message);
  final appUri = Uri.parse('whatsapp://send?phone=$digits&text=$text');
  final webUri = Uri.parse('https://wa.me/$digits?text=$text');
  try {
    // A platform launcher that never answers must never hang the UI.
    final canApp = await canLaunchUrl(
      appUri,
    ).timeout(const Duration(seconds: 5), onTimeout: () => false);
    if (canApp) {
      return await launchUrl(appUri, mode: LaunchMode.externalApplication);
    }
    final canWeb = await canLaunchUrl(
      webUri,
    ).timeout(const Duration(seconds: 5), onTimeout: () => false);
    if (canWeb) {
      return await launchUrl(webUri, mode: LaunchMode.platformDefault);
    }
  } catch (_) {
    // No launcher on this platform (for example in a test, or on a
    // desktop without a handler). Report it as not launched.
    return false;
  }
  return false;
}

/// The staged WhatsApp button. It sits to the right of the customer
/// name, as ordered. A tap sends the current stage message in WhatsApp.
/// A long press shows the menu instead, so updates and options stay
/// reachable at every stage. Tapping the plain WhatsApp icon elsewhere
/// also shows the menu and never goes straight to WhatsApp.
class WhatsAppStageButton extends StatefulWidget {
  const WhatsAppStageButton({
    required this.orderId,
    required this.customerName,
    required this.phone,
    required this.orderNumber,
    required this.deliveryDate,
    required this.shopName,
    required this.store,
    required this.language,
    super.key,
  });

  final String orderId;
  final String customerName;
  final String phone;
  final String orderNumber;
  final String deliveryDate;
  final String shopName;
  final WhatsAppStageStore store;
  final AppLanguage language;

  @override
  State<WhatsAppStageButton> createState() => _WhatsAppStageButtonState();
}

class _WhatsAppStageButtonState extends State<WhatsAppStageButton> {
  late WhatsAppStage _stage;

  @override
  void initState() {
    super.initState();
    _stage = widget.store.stageFor(widget.orderId);
  }

  String _messageFor(WhatsAppStage stage) => WhatsAppMessages.forStage(
    stage,
    shopName: widget.shopName,
    customerName: widget.customerName,
    orderNumber: widget.orderNumber,
    deliveryDate: widget.deliveryDate,
  );

  Future<void> _send(WhatsAppStage stage) async {
    final launched = await launchWhatsAppWithMessage(
      widget.phone,
      _messageFor(stage),
    );
    if (!mounted) return;
    if (!launched) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppStrings.text('whatsapp_not_installed', widget.language),
          ),
        ),
      );
      return;
    }
    // Sent detection: ask the user to confirm after returning to the
    // app. Only a Yes advances the stage. See the file header.
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppStrings.text('whatsapp_menu_title', widget.language)),
        content: Text(
          AppStrings.text('message_sent_question', widget.language),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppStrings.text('message_sent_no', widget.language)),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(AppStrings.text('message_sent_yes', widget.language)),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final next = stage.next;
      await widget.store.setStage(widget.orderId, next);
      setState(() => _stage = next);
    }
  }

  Future<void> _showMenu() async {
    final choice = await showMenu<WhatsAppStage>(
      context: context,
      position: const RelativeRect.fromLTRB(100, 100, 0, 0),
      items: [
        PopupMenuItem(
          value: WhatsAppStage.initial,
          child: Text(AppStrings.text('send_welcome_message', widget.language)),
        ),
        PopupMenuItem(
          value: WhatsAppStage.welcome,
          child: Text(AppStrings.text('send_update', widget.language)),
        ),
        PopupMenuItem(
          value: WhatsAppStage.update,
          child: Text(AppStrings.text('ask_a_question', widget.language)),
        ),
      ],
    );
    if (choice != null) {
      await _send(choice);
    }
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onLongPress: _showMenu,
    child: ElevatedButton.icon(
      key: ValueKey<String>('whatsapp_stage_${widget.orderId}_$_stage'),
      onPressed: () => _send(_stage),
      icon: const WhatsAppIcon(size: 28),
      label: Text(_stage.buttonLabel(widget.language)),
    ),
  );
}
