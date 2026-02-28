import 'dart:typed_data';
import 'garment_type.dart';
import 'order.dart';

/// Detailed order information for PDF generation
class OrderDetail {

  const OrderDetail({
    required this.id,
    required this.orderNumber,
    required this.customerName,
    required this.phone,
    required this.deliveryDate, required this.createdAt, required this.updatedAt, required this.status, required this.garments, this.address,
    this.notes,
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
  }) => OrderDetail(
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
}

/// Garment information for PDF generation
class GarmentDetail {

  const GarmentDetail({
    required this.id,
    required this.type,
    required this.displayName,
    required this.quantity,
    this.rate = 0.0,
    this.notes,
    this.attachments,
  });

  /// Create GarmentDetail from database Garment
  factory GarmentDetail.fromDatabaseGarment(dynamic garment) => GarmentDetail(
      id: garment.id,
      type: garment.type,
      displayName: GarmentType.fromString(garment.type).displayName,
      quantity: garment.quantity,
      rate: garment.rate ?? 0.0,
      notes: garment.notes,
    );

  /// Create GarmentDetail from models.Garment
  factory GarmentDetail.fromModelGarment(Garment garment) => GarmentDetail(
      id: garment.id,
      type: garment.typeId,  // Use stable type ID
      displayName: garment.type.displayName,
      quantity: garment.quantity,
      rate: garment.rate,
      notes: garment.notes,
    );
  final String id;
  final String type;
  final String displayName;
  final int quantity;
  final double rate;
  final String? notes;
  final List<Uint8List>? attachments;
}

/// Measurement information
class Measurement {

  const Measurement({
    required this.name,
    required this.value,
    this.unit = 'inches',
  });
  final String name;
  final String value;
  final String unit;
}
