// English and Urdu strings for the screens the user asked to translate:
// measurement entry, dashboard, create order, settings, and errors.
// Urdu text renders in Noto Nastaliq Urdu (bundled in assets/fonts).
// The language switch only changes text, never the order of elements.
library;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLanguage { english, urdu }

extension AppLanguageInfo on AppLanguage {
  String get code => this == AppLanguage.urdu ? 'ur' : 'en';

  String get label => this == AppLanguage.urdu ? 'اردو' : 'English';

  String get fontFamily =>
      this == AppLanguage.urdu ? 'NotoNastaliqUrdu' : 'Roboto';

  bool get isUrdu => this == AppLanguage.urdu;

  Locale get locale => Locale(code);
}

/// String keys used across the app. Every new user facing string for the
/// translated screens should go through [AppStrings.text], never a raw
/// literal, so Urdu coverage stays complete.
class AppStrings {
  AppStrings._();

  static const Map<String, String> _en = <String, String>{
    'create_order': 'Create Order',
    'edit_order': 'Edit Order',
    'view_order': 'View Order',
    'order_details': 'Order Details',
    'customer_name': 'Customer Name',
    'phone': 'Phone',
    'delivery_date': 'Delivery Date',
    'measurements': 'Measurements',
    'notes': 'Notes',
    'additional_notes': 'Additional Notes',
    'attachments': 'Attachments',
    'total_amount': 'Total Amount',
    'advanced_amount': 'Advanced Amount',
    'remaining_amount': 'Remaining Amount',
    'save': 'Save',
    'cancel': 'Cancel',
    'update_order': 'Update Order',
    'dashboard': 'Dashboard',
    'settings': 'Settings',
    'reminders': 'Reminders',
    'reminder': 'Reminder',
    'no_reminder': 'No reminder set',
    'language': 'Language',
    'add_to_contacts': 'Add to Contacts',
    'send_welcome_message': 'Send Welcome Message',
    'send_update': 'Send Update',
    'ask_a_question': 'Ask a Question',
    'whatsapp_menu_title': 'WhatsApp Message',
    'select_garment': 'Please select at least one garment',
    'enter_valid_total': 'Please enter a valid total amount',
    'enter_valid_advance': 'Please enter a valid advance amount',
    'order_created': 'Order created successfully',
    'order_updated': 'Order updated successfully',
    'error_saving_order': 'Error saving order',
    'error_loading_order': 'Error loading order',
    'notes_limit': 'Notes are limited to 500 characters',
    'notes_too_long': 'Notes must be 500 characters or fewer',
    'image_too_large': 'Image is too large. Maximum size is 10 MB.',
    'image_invalid': 'That image file is not valid. Pick a JPG or PNG photo.',
    'image_pick_failed': 'Could not pick the image. Please try again.',
    'whatsapp_not_installed': 'WhatsApp is not installed on this device.',
    'contact_save_failed': 'Could not open the contacts app on this device.',
    'contact_saved': 'Contact saved',
    'message_sent_question': 'Was the WhatsApp message sent?',
    'message_sent_yes': 'Yes, sent',
    'message_sent_no': 'No, not sent',
    'sync_complete': 'Sync complete',
    'sync_failed': 'Sync failed',
  };

  static const Map<String, String> _ur = <String, String>{
    'create_order': 'آرڈر بنائیں',
    'edit_order': 'آرڈر میں ترمیم کریں',
    'view_order': 'آرڈر دیکھیں',
    'order_details': 'آرڈر کی تفصیل',
    'customer_name': 'گاہک کا نام',
    'phone': 'فون',
    'delivery_date': 'ڈیلیوری کی تاریخ',
    'measurements': 'پیمائش',
    'notes': 'نوٹس',
    'additional_notes': 'اضافی نوٹس',
    'attachments': 'منسلکات',
    'total_amount': 'کل رقم',
    'advanced_amount': 'ایڈوانس رقم',
    'remaining_amount': 'باقی رقم',
    'save': 'محفوظ کریں',
    'cancel': 'منسوخ کریں',
    'update_order': 'آرڈر اپ ڈیٹ کریں',
    'dashboard': 'ڈیش بورڈ',
    'settings': 'ترتیبات',
    'reminders': 'یاد دہانیاں',
    'reminder': 'یاد دہانی',
    'no_reminder': 'کوئی یاد دہانی نہیں',
    'language': 'زبان',
    'add_to_contacts': 'رابطوں میں شامل کریں',
    'send_welcome_message': 'خوش آمدید پیغام بھیجیں',
    'send_update': 'اپ ڈیٹ بھیجیں',
    'ask_a_question': 'سوال پوچھیں',
    'whatsapp_menu_title': 'واٹس ایپ پیغام',
    'select_garment': 'براہ کرم کم از کم ایک لباس منتخب کریں',
    'enter_valid_total': 'براہ کرم درست کل رقم درج کریں',
    'enter_valid_advance': 'براہ کرم درست ایڈوانس رقم درج کریں',
    'order_created': 'آرڈر کامیابی سے بن گیا',
    'order_updated': 'آرڈر کامیابی سے اپ ڈیٹ ہو گیا',
    'error_saving_order': 'آرڈر محفوظ کرنے میں خرابی',
    'error_loading_order': 'آرڈر لوڈ کرنے میں خرابی',
    'notes_limit': 'نوٹس 500 حروف تک محدود ہیں',
    'notes_too_long': 'نوٹس 500 حروف یا اس سے کم ہونے چاہئیں',
    'image_too_large': 'تصویر بہت بڑی ہے۔ زیادہ سے زیادہ سائز 10 MB ہے۔',
    'image_invalid': 'یہ تصویر درست نہیں ہے۔ JPG یا PNG تصویر منتخب کریں۔',
    'image_pick_failed': 'تصویر منتخب نہیں ہو سکی۔ دوبارہ کوشش کریں۔',
    'whatsapp_not_installed': 'اس ڈیوائس پر واٹس ایپ انسٹال نہیں ہے۔',
    'contact_save_failed': 'اس ڈیوائس پر رابطوں کی ایپ نہیں کھل سکی۔',
    'contact_saved': 'رابطہ محفوظ ہو گیا',
    'message_sent_question': 'کیا واٹس ایپ پیغام بھیج دیا گیا؟',
    'message_sent_yes': 'جی ہاں، بھیج دیا',
    'message_sent_no': 'نہیں، نہیں بھیجا',
    'sync_complete': 'ہم آہنگی مکمل',
    'sync_failed': 'ہم آہنگی ناکام',
  };

  static String text(String key, AppLanguage language) {
    final map = language == AppLanguage.urdu ? _ur : _en;
    return map[key] ?? _en[key] ?? key;
  }

  static bool hasKey(String key) => _en.containsKey(key);
}

/// Persists the language choice per device and notifies listeners.
/// The app rebuilds its MaterialApp locale from [languageNotifier].
class LanguageService {
  LanguageService._(this._prefs);

  factory LanguageService.withPrefs(SharedPreferences prefs) =>
      LanguageService._(prefs);

  static const String _key = 'app_language';

  /// App wide instance, loaded once at startup from [load]. Screens
  /// read [LanguageService.instance] so they never need a provider.
  static LanguageService? _instance;

  static LanguageService get instance => _instance ??= LanguageService._(null);

  static Future<LanguageService> load() async {
    final prefs = await SharedPreferences.getInstance();
    final service = LanguageService._(prefs);
    final code = prefs.getString(_key);
    service.languageNotifier.value = code == 'ur'
        ? AppLanguage.urdu
        : AppLanguage.english;
    _instance = service;
    return service;
  }

  final SharedPreferences? _prefs;
  final ValueNotifier<AppLanguage> languageNotifier =
      ValueNotifier<AppLanguage>(AppLanguage.english);

  /// Test only constructor, no platform storage.
  factory LanguageService.test([AppLanguage initial = AppLanguage.english]) {
    final service = LanguageService._(null);
    service.languageNotifier.value = initial;
    return service;
  }

  AppLanguage get language => languageNotifier.value;

  Future<void> setLanguage(AppLanguage language) async {
    languageNotifier.value = language;
    await _prefs?.setString(_key, language.code);
  }

  String text(String key) => AppStrings.text(key, language);
}
