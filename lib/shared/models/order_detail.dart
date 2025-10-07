import 'dart:typed_data';
import 'dart:convert';

/// Detailed order information for PDF generation
class OrderDetail {
  final String id;
  final String orderNumber;
  final String customerName;
  final String phone;
  final String? address;
  final DateTime deliveryDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String status;
  final String? notes;
  final List<GarmentDetail> garments;
  final String? shopName;
  final String? shopAddress;
  final String? shopPhone;

  const OrderDetail({
    required this.id,
    required this.orderNumber,
    required this.customerName,
    required this.phone,
    this.address,
    required this.deliveryDate,
    required this.createdAt,
    required this.updatedAt,
    required this.status,
    this.notes,
    required this.garments,
    this.shopName,
    this.shopAddress,
    this.shopPhone,
  });

  /// Create OrderDetail from database Order
  factory OrderDetail.fromDatabaseOrder(
    dynamic order, {
    List<GarmentDetail> garments = const [],
    String? shopName,
    String? shopAddress,
    String? shopPhone,
  }) {
    return OrderDetail(
      id: order.id,
      orderNumber: order.orderNumber,
      customerName: order.customerName,
      phone: order.phone,
      address: order.address,
      deliveryDate: order.deliveryDate,
      createdAt: order.createdAt,
      updatedAt: order.updatedAt,
      status: order.status,
      notes: order.notes,
      garments: garments,
      shopName: shopName,
      shopAddress: shopAddress,
      shopPhone: shopPhone,
    );
  }
}

/// Garment information for PDF generation
class GarmentDetail {
  final String id;
  final String type;
  final String displayName;
  final int quantity;
  final String? notes;
  final Map<String, double> measurements;
  final List<Uint8List>? attachments;
  // Composite fields removed

  const GarmentDetail({
    required this.id,
    required this.type,
    required this.displayName,
    required this.quantity,
    this.notes,
    required this.measurements,
    this.attachments,
  });

  /// Create GarmentDetail from database Garment
  factory GarmentDetail.fromDatabaseGarment(dynamic garment) {
    final dynamic rawMeasurements = garment.measurements;

    Map<String, double> parsedMeasurements = <String, double>{};

    if (rawMeasurements == null) {
      parsedMeasurements = <String, double>{};
    } else if (rawMeasurements is String) {
      try {
        final dynamic decoded = jsonDecode(rawMeasurements);
        if (decoded is Map) {
          parsedMeasurements = decoded.map((key, value) {
            final String k = key.toString();
            final double v = value is num
                ? value.toDouble()
                : double.tryParse(value.toString()) ?? 0.0;
            return MapEntry<String, double>(k, v);
          });
        }
      } catch (_) {
        parsedMeasurements = <String, double>{};
      }
    } else if (rawMeasurements is Map) {
      parsedMeasurements = rawMeasurements.map((key, value) {
        final String k = key.toString();
        final double v = value is num
            ? value.toDouble()
            : double.tryParse(value.toString()) ?? 0.0;
        return MapEntry<String, double>(k, v);
      });
    }

    return GarmentDetail(
      id: garment.id,
      type: garment.type,
      displayName: garment.type, // Will be converted to display name by printer
      quantity: garment.quantity,
      notes: garment.notes,
      measurements: parsedMeasurements,
      attachments: null, // Will be populated if needed
    );
  }
}

/// Measurement information
class Measurement {
  final String name;
  final double value;
  final String unit;

  const Measurement({
    required this.name,
    required this.value,
    this.unit = 'inches',
  });
}
