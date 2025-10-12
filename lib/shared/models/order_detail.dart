import 'dart:typed_data';
import 'dart:convert';
import 'garment_type.dart';
import 'order.dart';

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
  final double total;
  final double paid;
  final Map<String, String> orderMeasurements;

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
    this.total = 0.0,
    this.paid = 0.0,
    this.orderMeasurements = const {},
  });

  /// Create OrderDetail from database Order
  factory OrderDetail.fromDatabaseOrder(
    dynamic order, {
    List<GarmentDetail> garments = const [],
    String? shopName,
    String? shopAddress,
    String? shopPhone,
    Map<String, String>? orderMeasurements,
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
      total: order.total ?? 0.0,
      paid: order.paid ?? 0.0,
      orderMeasurements: orderMeasurements ?? {},
    );
  }
}

/// Garment information for PDF generation
class GarmentDetail {
  final String id;
  final String type;
  final String displayName;
  final int quantity;
  final double rate;
  final String? notes;
  final Map<String, String> measurements;
  final List<Uint8List>? attachments;
  // Composite fields removed

  const GarmentDetail({
    required this.id,
    required this.type,
    required this.displayName,
    required this.quantity,
    this.rate = 0.0,
    this.notes,
    required this.measurements,
    this.attachments,
  });

  /// Create GarmentDetail from database Garment
  factory GarmentDetail.fromDatabaseGarment(dynamic garment) {
    final dynamic rawMeasurements = garment.measurements;

    Map<String, String> parsedMeasurements = <String, String>{};

    if (rawMeasurements == null) {
      parsedMeasurements = <String, String>{};
    } else if (rawMeasurements is String) {
      try {
        final dynamic decoded = jsonDecode(rawMeasurements);
        if (decoded is Map) {
          parsedMeasurements = decoded.map((key, value) {
            final String k = key.toString();
            final String v = value.toString();
            return MapEntry<String, String>(k, v);
          });
        }
      } catch (_) {
        parsedMeasurements = <String, String>{};
      }
    } else if (rawMeasurements is Map) {
      parsedMeasurements = rawMeasurements.map((key, value) {
        final String k = key.toString();
        final String v = value.toString();
        return MapEntry<String, String>(k, v);
      });
    }

    return GarmentDetail(
      id: garment.id,
      type: garment.type,
      displayName: GarmentType.fromString(garment.type).displayName,
      quantity: garment.quantity,
      rate: garment.rate ?? 0.0,
      notes: garment.notes,
      measurements: parsedMeasurements,
      attachments: null, // Will be populated if needed
    );
  }

  /// Create GarmentDetail from models.Garment
  factory GarmentDetail.fromModelGarment(Garment garment) {
    return GarmentDetail(
      id: garment.id,
      type: garment.type.name,
      displayName: garment.type.displayName,
      quantity: garment.quantity,
      rate: garment.rate,
      notes: garment.notes,
      measurements: garment.measurements,
      attachments: null, // Will be populated if needed
    );
  }
}

/// Measurement information
class Measurement {
  final String name;
  final String value;
  final String unit;

  const Measurement({
    required this.name,
    required this.value,
    this.unit = 'inches',
  });
}
