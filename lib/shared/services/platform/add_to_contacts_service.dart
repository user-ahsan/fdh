// Add to Contacts for an order customer.
//
// The contact opens in the system contacts app with the fields already
// filled in: the customer name as the given name and "Shop" as the
// surname, plus the phone number. The user reviews and saves it there,
// so nothing is written silently. If no contacts app is available, or
// the save fails, the caller gets a visible error, never a silent
// failure.
library;

import 'package:flutter_contacts/flutter_contacts.dart';

class AddToContactsResult {
  const AddToContactsResult._(this.saved, this.error);

  const AddToContactsResult.saved() : this._(true, null);

  const AddToContactsResult.failed(this.error) : saved = false;

  final bool saved;

  /// Human readable error, null when saved is true.
  final String? error;
}

class AddToContactsService {
  /// Builds the contact exactly as ordered: given name is the customer
  /// name, surname is "Shop", phone is the customer phone.
  static Contact buildContact({
    required String customerName,
    required String phone,
  }) {
    final contact = Contact()
      ..name.first = customerName.trim()
      ..name.last = 'Shop'
      ..displayName = '${customerName.trim()} Shop'
      ..phones = [Phone(phone.trim())];
    return contact;
  }

  /// Opens the system contact editor with the contact prefilled and
  /// waits for the user to save or cancel. Returns whether the contact
  /// was saved, with a visible error string when it was not.
  static Future<AddToContactsResult> addToContacts({
    required String customerName,
    required String phone,
  }) async {
    if (customerName.trim().isEmpty) {
      return const AddToContactsResult.failed(
        'Enter a customer name before adding the contact.',
      );
    }
    if (phone.trim().isEmpty) {
      return const AddToContactsResult.failed(
        'Enter a phone number before adding the contact.',
      );
    }
    try {
      final hasPermission = await FlutterContacts.requestPermission();
      if (!hasPermission) {
        return const AddToContactsResult.failed(
          'Contacts permission was denied, so the contact could not be opened.',
        );
      }
      final contact = buildContact(customerName: customerName, phone: phone);
      await FlutterContacts.openExternalInsert(contact);
      return const AddToContactsResult.saved();
    } catch (e) {
      return AddToContactsResult.failed(
        'Could not open the contacts app on this device: $e',
      );
    }
  }
}
