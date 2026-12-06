// Add to Contacts button for the Order Details screen.
//
// It sits in the Order Details screen as ordered, next to the other
// customer actions, without moving any existing element. It opens the
// system contacts app with the customer name prefilled and "Shop" as
// the surname. A failure shows a visible error, never a silent failure.
library;

import 'package:flutter/material.dart';

import '../services/platform/add_to_contacts_service.dart';

class AddToContactsButton extends StatelessWidget {
  const AddToContactsButton({
    required this.customerName,
    required this.phone,
    super.key,
    this.onSaved,
  });

  final String customerName;
  final String phone;

  /// Called after a successful save, so the screen can confirm it.
  final VoidCallback? onSaved;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const ValueKey<String>('add_to_contacts_button'),
    onPressed: () async {
      final result = await AddToContactsService.addToContacts(
        customerName: customerName,
        phone: phone,
      );
      if (!context.mounted) return;
      if (result.saved) {
        onSaved?.call();
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Contact saved')));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.error ?? 'Could not open the contacts app.'),
            backgroundColor: Theme.of(context).colorScheme.error,
          ),
        );
      }
    },
    icon: const Icon(Icons.person_add, size: 28),
    label: const Text('Add to Contacts'),
  );
}
