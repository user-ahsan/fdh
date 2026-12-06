// Create Order entry point.
//
// This file holds no form of its own. Create, Update, and View all live
// in shared_order_screen.dart, and this widget only forwards to it, so
// existing routes and callers keep working unchanged.
library;

import 'package:flutter/material.dart';

import 'shared_order_screen.dart';

class CreateOrderScreen extends StatelessWidget {
  const CreateOrderScreen({super.key, this.orderId});

  /// If provided, this is an edit operation.
  final String? orderId;

  @override
  Widget build(BuildContext context) => SharedOrderScreen(
    orderId: orderId,
    mode: orderId == null ? OrderScreenMode.create : OrderScreenMode.edit,
  );
}
