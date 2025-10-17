import 'package:uuid/uuid.dart';
import 'garment_type.dart';

class Order {
  final String id;
  final String orderNumber;
  final String customerName;
  final String phone;
  final String? address;
  final DateTime orderReceivedAt;
  final DateTime deliveryDate;
  final String status;
  final String? notes;
  final String? measurements;
  final double total;
  final double paid;
  final double remaining;
  final List<Garment> garments;
  final List<Attachment> attachments;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus;
  final String? remoteId;
  final bool deleted;
  final bool reminderEnabled;
  final int reminderDaysBeforeDelivery;
  final String reminderTime;
  final int? notificationId;

  const Order({
    required this.id,
    required this.orderNumber,
    required this.customerName,
    required this.phone,
    this.address,
    required this.orderReceivedAt,
    required this.deliveryDate,
    this.status = 'active',
    this.notes,
    this.measurements,
    this.total = 0.0,
    this.paid = 0.0,
    this.remaining = 0.0,
    this.garments = const [],
    this.attachments = const [],
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = 'pending',
    this.remoteId,
    this.deleted = false,
    this.reminderEnabled = false,
    this.reminderDaysBeforeDelivery = 1,
    this.reminderTime = '12:00',
    this.notificationId,
  });

  factory Order.create({
    required String customerName,
    required String phone,
    String? address,
    required DateTime deliveryDate,
    String? notes,
    double total = 0.0,
    double paid = 0.0,
    List<Garment> garments = const [],
  }) {
    final now = DateTime.now().toUtc();
    return Order(
      id: const Uuid().v4(),
      orderNumber: '', // Will be set by OrderNumberGenerator
      customerName: customerName,
      phone: phone,
      address: address,
      orderReceivedAt: now,
      deliveryDate: deliveryDate,
      notes: notes,
      total: total,
      paid: paid,
      remaining: total - paid,
      garments: garments,
      createdAt: now,
      updatedAt: now,
    );
  }

  Order copyWith({
    String? id,
    String? orderNumber,
    String? customerName,
    String? phone,
    String? address,
    DateTime? orderReceivedAt,
    DateTime? deliveryDate,
    String? status,
    String? notes,
    String? measurements,
    double? total,
    double? paid,
    double? remaining,
    List<Garment>? garments,
    List<Attachment>? attachments,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? syncStatus,
    String? remoteId,
    bool? deleted,
    bool? reminderEnabled,
    int? reminderDaysBeforeDelivery,
    String? reminderTime,
    int? notificationId,
  }) {
    return Order(
      id: id ?? this.id,
      orderNumber: orderNumber ?? this.orderNumber,
      customerName: customerName ?? this.customerName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      orderReceivedAt: orderReceivedAt ?? this.orderReceivedAt,
      deliveryDate: deliveryDate ?? this.deliveryDate,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      measurements: measurements ?? this.measurements,
      total: total ?? this.total,
      paid: paid ?? this.paid,
      remaining: remaining ?? this.remaining,
      garments: garments ?? this.garments,
      attachments: attachments ?? this.attachments,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      remoteId: remoteId ?? this.remoteId,
      deleted: deleted ?? this.deleted,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderDaysBeforeDelivery:
          reminderDaysBeforeDelivery ?? this.reminderDaysBeforeDelivery,
      reminderTime: reminderTime ?? this.reminderTime,
      notificationId: notificationId ?? this.notificationId,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_number': orderNumber,
      'customer_name': customerName,
      'phone': phone,
      'address': address,
      'order_received_at': orderReceivedAt.toIso8601String(),
      'delivery_date': deliveryDate.toIso8601String().split('T')[0],
      'status': status,
      'notes': notes,
      'measurements': measurements,
      'total': total,
      'paid': paid,
      'remaining': remaining,
      'garments': garments.map((g) => g.toJson()).toList(),
      'attachments': attachments.map((a) => a.toJson()).toList(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'sync_status': syncStatus,
      'remote_id': remoteId,
      'deleted': deleted,
      'reminder_enabled': reminderEnabled,
      'reminder_days_before_delivery': reminderDaysBeforeDelivery,
      'reminder_time': reminderTime,
      'notification_id': notificationId,
    };
  }

  factory Order.fromJson(Map<String, dynamic> json) {
    return Order(
      id: json['id'] as String,
      orderNumber: json['order_number'] as String,
      customerName: json['customer_name'] as String,
      phone: json['phone'] as String,
      address: json['address'] as String?,
      orderReceivedAt: DateTime.parse(json['order_received_at'] as String),
      deliveryDate: DateTime.parse(json['delivery_date'] as String),
      status: json['status'] as String? ?? 'active',
      notes: json['notes'] as String?,
      measurements: json['measurements'] as String?,
      total: (json['total'] as num?)?.toDouble() ?? 0.0,
      paid: (json['paid'] as num?)?.toDouble() ?? 0.0,
      remaining: (json['remaining'] as num?)?.toDouble() ?? 0.0,
      garments:
          (json['garments'] as List<dynamic>?)
              ?.map((g) => Garment.fromJson(g as Map<String, dynamic>))
              .toList() ??
          [],
      attachments:
          (json['attachments'] as List<dynamic>?)
              ?.map((a) => Attachment.fromJson(a as Map<String, dynamic>))
              .toList() ??
          [],
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      syncStatus: json['sync_status'] as String? ?? 'pending',
      remoteId: json['remote_id'] as String?,
      deleted: json['deleted'] as bool? ?? false,
      reminderEnabled: json['reminder_enabled'] as bool? ?? false,
      reminderDaysBeforeDelivery:
          json['reminder_days_before_delivery'] as int? ?? 1,
      reminderTime: json['reminder_time'] as String? ?? '12:00',
      notificationId: json['notification_id'] as int?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Order && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Order(id: $id, orderNumber: $orderNumber, customerName: $customerName, status: $status)';
  }
}

class Garment {
  final String id;
  final String orderId;
  final String typeId;  // Changed from GarmentType type to String typeId
  final int quantity;
  final double rate;
  final String? notes;

  const Garment({
    required this.id,
    required this.orderId,
    required this.typeId,
    this.quantity = 1,
    this.rate = 0.0,
    this.notes,
  });

  // Helper method to get the GarmentType object from the type ID with error handling
  GarmentType get type {
    try {
      return GarmentType.fromId(typeId);
    } catch (e) {
      // If any error occurs, return 'other' as safe fallback
      return GarmentType.other;
    }
  }

  factory Garment.create({
    required String orderId,
    required GarmentType type,
    int quantity = 1,
    double rate = 0.0,
    String? notes,
  }) {
    return Garment(
      id: const Uuid().v4(),
      orderId: orderId,
      typeId: type.id,
      quantity: quantity,
      rate: rate,
      notes: notes,
    );
  }

  Garment copyWith({
    String? id,
    String? orderId,
    String? typeId,
    GarmentType? type,  // Keep for backward compatibility
    int? quantity,
    double? rate,
    String? notes,
  }) {
    return Garment(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      typeId: typeId ?? (type?.id) ?? this.typeId,
      quantity: quantity ?? this.quantity,
      rate: rate ?? this.rate,
      notes: notes ?? this.notes,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'type_id': typeId,  // Store only the type ID
      'quantity': quantity,
      'rate': rate,
      'notes': notes,
    };
  }

  factory Garment.fromJson(Map<String, dynamic> json) {
    // Handle both old format (full type object) and new format (type_id)
    String typeId = GarmentType.other.id; // Default fallback
    
    try {
      if (json.containsKey('type_id')) {
        // New format: use type_id directly
        final rawTypeId = json['type_id'];
        typeId = rawTypeId is String && rawTypeId.isNotEmpty ? rawTypeId : GarmentType.other.id;
      } else if (json['type'] is String) {
        // Legacy format: type as string name
        final typeName = json['type'] as String;
        if (typeName.isNotEmpty) {
          final garmentType = GarmentType.fromString(typeName);
          typeId = garmentType.id;
        }
      } else if (json['type'] is Map<String, dynamic>) {
        // Old format: full type object
        try {
          final garmentType = GarmentType.fromJson(json['type'] as Map<String, dynamic>);
          typeId = garmentType.id;
        } catch (e) {
          // If garment type parsing fails, use fallback
          typeId = GarmentType.other.id;
        }
      }
    } catch (e) {
      // If any error occurs during type parsing, use 'other' as fallback
      typeId = GarmentType.other.id;
    }

    return Garment(
      id: json['id'] as String? ?? const Uuid().v4(),
      orderId: json['order_id'] as String? ?? '',
      typeId: typeId,
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      rate: (json['rate'] as num?)?.toDouble() ?? 0.0,
      notes: json['notes'] as String?,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Garment && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Garment(id: $id, typeId: $typeId, quantity: $quantity)';
  }
}

class Attachment {
  final String id;
  final String orderId;
  final String fileName;
  final String filePath;
  final String? thumbnailPath;
  final String mimeType;
  final int fileSize;
  final int? thumbnailSize;
  final DateTime createdAt;
  final bool uploaded;
  final bool thumbnailUploaded;
  final String? remoteUrl;
  final String? thumbnailRemoteUrl;
  final String syncStatus;
  final String? errorMessage;
  final int retryCount;

  const Attachment({
    required this.id,
    required this.orderId,
    required this.fileName,
    required this.filePath,
    this.thumbnailPath,
    required this.mimeType,
    required this.fileSize,
    this.thumbnailSize,
    required this.createdAt,
    this.uploaded = false,
    this.thumbnailUploaded = false,
    this.remoteUrl,
    this.thumbnailRemoteUrl,
    this.syncStatus = 'pending',
    this.errorMessage,
    this.retryCount = 0,
  });

  factory Attachment.create({
    required String orderId,
    required String fileName,
    required String filePath,
    String? thumbnailPath,
    required String mimeType,
    required int fileSize,
    int? thumbnailSize,
  }) {
    return Attachment(
      id: const Uuid().v4(),
      orderId: orderId,
      fileName: fileName,
      filePath: filePath,
      thumbnailPath: thumbnailPath,
      mimeType: mimeType,
      fileSize: fileSize,
      thumbnailSize: thumbnailSize,
      createdAt: DateTime.now().toUtc(),
    );
  }

  Attachment copyWith({
    String? id,
    String? orderId,
    String? fileName,
    String? filePath,
    String? thumbnailPath,
    String? mimeType,
    int? fileSize,
    int? thumbnailSize,
    DateTime? createdAt,
    bool? uploaded,
    bool? thumbnailUploaded,
    String? remoteUrl,
    String? thumbnailRemoteUrl,
    String? syncStatus,
    String? errorMessage,
    int? retryCount,
  }) {
    return Attachment(
      id: id ?? this.id,
      orderId: orderId ?? this.orderId,
      fileName: fileName ?? this.fileName,
      filePath: filePath ?? this.filePath,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      mimeType: mimeType ?? this.mimeType,
      fileSize: fileSize ?? this.fileSize,
      thumbnailSize: thumbnailSize ?? this.thumbnailSize,
      createdAt: createdAt ?? this.createdAt,
      uploaded: uploaded ?? this.uploaded,
      thumbnailUploaded: thumbnailUploaded ?? this.thumbnailUploaded,
      remoteUrl: remoteUrl ?? this.remoteUrl,
      thumbnailRemoteUrl: thumbnailRemoteUrl ?? this.thumbnailRemoteUrl,
      syncStatus: syncStatus ?? this.syncStatus,
      errorMessage: errorMessage ?? this.errorMessage,
      retryCount: retryCount ?? this.retryCount,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'order_id': orderId,
      'file_name': fileName,
      'file_path': filePath,
      'thumbnail_path': thumbnailPath,
      'mime_type': mimeType,
      'file_size': fileSize,
      'thumbnail_size': thumbnailSize,
      'created_at': createdAt.toIso8601String(),
      'uploaded': uploaded,
      'thumbnail_uploaded': thumbnailUploaded,
      'remote_url': remoteUrl,
      'thumbnail_remote_url': thumbnailRemoteUrl,
      'sync_status': syncStatus,
      'error_message': errorMessage,
      'retry_count': retryCount,
    };
  }

  factory Attachment.fromJson(Map<String, dynamic> json) {
    return Attachment(
      id: json['id'] as String,
      orderId: json['order_id'] as String,
      fileName: json['file_name'] as String,
      filePath: json['file_path'] as String,
      thumbnailPath: json['thumbnail_path'] as String?,
      mimeType: json['mime_type'] as String,
      fileSize: json['file_size'] as int,
      thumbnailSize: json['thumbnail_size'] as int?,
      createdAt: DateTime.parse(json['created_at'] as String),
      uploaded: json['uploaded'] as bool? ?? false,
      thumbnailUploaded: json['thumbnail_uploaded'] as bool? ?? false,
      remoteUrl: json['remote_url'] as String?,
      thumbnailRemoteUrl: json['thumbnail_remote_url'] as String?,
      syncStatus: json['sync_status'] as String? ?? 'pending',
      errorMessage: json['error_message'] as String?,
      retryCount: json['retry_count'] as int? ?? 0,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Attachment && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() {
    return 'Attachment(id: $id, fileName: $fileName, uploaded: $uploaded, syncStatus: $syncStatus)';
  }
}
