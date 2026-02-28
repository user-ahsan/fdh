import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../features/orders/data/db/orders_dao.dart';

/// Service for validating ownership of resources to prevent unauthorized access
class OwnershipValidator {

  OwnershipValidator(this._ordersDao, this._supabase);
  final OrdersDao _ordersDao;
  final SupabaseClient _supabase;

  /// Verify that the current user owns the specified order
  /// Throws UnauthorizedException if validation fails
  Future<void> assertOrderOwnership(String orderId) async {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      throw const UnauthorizedException('User not authenticated');
    }

    final userId = session.user.id;

    final localOrder = await _ordersDao.getOrderById(orderId);
    if (localOrder == null) {
      throw const UnauthorizedException('Order not found');
    }

    try {
      final remoteOrder = await _supabase
          .from('orders')
          .select('owner, id')
          .eq('id', orderId)
          .eq('owner', userId)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));

      if (remoteOrder == null) {
        throw const UnauthorizedException(
          'Order not found or you do not have permission to access it',
        );
      }
    } catch (e) {
      if (e is UnauthorizedException) rethrow;
      throw UnauthorizedException('Failed to verify order ownership: $e');
    }
  }

  /// Verify that the current user owns the order associated with an attachment
  Future<void> assertAttachmentOwnership(String attachmentId) async {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      throw const UnauthorizedException('User not authenticated');
    }

    final attachment = await _ordersDao.getAttachmentById(attachmentId);
    if (attachment == null) {
      throw const UnauthorizedException('Attachment not found');
    }

    await assertOrderOwnership(attachment.orderId);
  }

  /// Check if current user owns an order (returns bool instead of throwing)
  Future<bool> ownsOrder(String orderId) async {
    try {
      await assertOrderOwnership(orderId);
      return true;
    } catch (e) {
      return false;
    }
  }

  /// Get current user ID, or throw if not authenticated
  String requireAuthenticatedUser() {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      throw const UnauthorizedException('User not authenticated');
    }
    return session.user.id;
  }

  /// Validate that all provided order IDs belong to the current user
  Future<void> assertMultipleOrdersOwnership(List<String> orderIds) async {
    if (orderIds.isEmpty) return;

    final session = _supabase.auth.currentSession;
    if (session == null) {
      throw const UnauthorizedException('User not authenticated');
    }

    final userId = session.user.id;

    try {
      final orders = await _supabase
          .from('orders')
          .select('id, owner')
          .inFilter('id', orderIds)
          .eq('owner', userId)
          .timeout(const Duration(seconds: 10));

      if (orders.length != orderIds.length) {
        throw const UnauthorizedException(
          'One or more orders not found or unauthorized',
        );
      }
    } catch (e) {
      if (e is UnauthorizedException) rethrow;
      throw UnauthorizedException('Failed to verify orders ownership: $e');
    }
  }
}

/// Exception thrown when ownership validation fails
class UnauthorizedException implements Exception {
  const UnauthorizedException(this.message);
  final String message;

  @override
  String toString() => 'UnauthorizedException: $message';
}
