import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../../shared/models/order.dart' as models;
import '../../../../shared/services/core/detailed_logger.dart';
import '../../../../shared/services/core/performance_logger.dart';
import '../../../../shared/services/validation/input_validation_service.dart';
import 'app_database.dart';
import 'drift_tables.dart';

part 'orders_dao.g.dart';

// Data corruption detection and handling classes
enum CorruptionType {
  jsonParseError,
  invalidJsonType,
  invalidValueType,
  dataTruncated,
  encodingError,
}

enum CorruptionSeverity {
  low, // Minor issues, data mostly intact
  medium, // Some data loss, but recoverable
  high, // Significant data loss
  critical, // Complete data loss or system instability
}

class CorruptionInfo {

  CorruptionInfo({
    required this.orderId,
    required this.corruptionType,
    required this.originalData,
    required this.parsedDataType,
    required this.severity,
    this.exception,
    DateTime? detectedAt,
  }) : detectedAt = detectedAt ?? DateTime.now().toUtc();
  final String orderId;
  final CorruptionType corruptionType;
  final String originalData;
  final String parsedDataType;
  final CorruptionSeverity severity;
  final Object? exception;
  final DateTime detectedAt;

  Map<String, dynamic> toJson() => {
      'orderId': orderId,
      'corruptionType': corruptionType.toString(),
      'originalDataLength': originalData.length,
      'parsedDataType': parsedDataType,
      'severity': severity.toString(),
      'exception': exception?.toString(),
      'detectedAt': detectedAt.toIso8601String(),
    };

  @override
  String toString() => 'CorruptionInfo(orderId: $orderId, type: $corruptionType, severity: $severity, dataLength: ${originalData.length})';
}

class CorruptionResult<T> {

  CorruptionResult._({
    required this.data,
    required this.isCorrupted,
    this.corruptionInfo,
  });

  factory CorruptionResult.success(T data) => CorruptionResult._(data: data, isCorrupted: false);

  factory CorruptionResult.corrupted({
    required T fallbackData,
    required CorruptionInfo corruptionInfo,
  }) => CorruptionResult._(
      data: fallbackData,
      isCorrupted: true,
      corruptionInfo: corruptionInfo,
    );
  final T data;
  final bool isCorrupted;
  final CorruptionInfo? corruptionInfo;

  bool get hasCorruption => isCorrupted && corruptionInfo != null;

  /// Get the data, using fallback if corrupted
  T getData() => data;

  /// Get corruption details if present
  CorruptionInfo? getCorruptionDetails() => corruptionInfo;

  /// Check if corruption is recoverable
  bool isRecoverable() {
    if (!isCorrupted || corruptionInfo == null) return true;

    // Critical corruption is generally not recoverable
    return corruptionInfo!.severity != CorruptionSeverity.critical;
  }
}

@DriftAccessor(
  tables: [Orders, Attachments, SyncLogs, NetworkOperationsQueue, AuditLogs],
)
class OrdersDao extends DatabaseAccessor<AppDatabase> with _$OrdersDaoMixin {
  OrdersDao(super.db);

  // Helper method to serialize order data for audit logging
  String _serializeOrderForAudit(Order order) {
    try {
      return jsonEncode({
        'id': order.id,
        'orderNumber': order.orderNumber,
        'customerName': order.customerName,
        'phone': order.phone,
        'address': order.address,
        'orderReceivedAt': order.orderReceivedAt.toIso8601String(),
        'deliveryDate': order.deliveryDate.toIso8601String(),
        'status': order.status,
        'notes': order.notes,
        'measurements': order.measurements,
        'total': order.total,
        'paid': order.paid,
        'remaining': order.remaining,
        'syncStatus': order.syncStatus,
        'remoteId': order.remoteId,
        'deleted': order.deleted,
        'createdAt': order.createdAt.toIso8601String(),
        'updatedAt': order.updatedAt.toIso8601String(),
      });
    } catch (e) {
      DetailedLogger.error(
        'Failed to serialize order for audit logging',
        exception: e,
        metadata: {'orderId': order.id},
      );
      return jsonEncode({'id': order.id, 'error': 'Serialization failed'});
    }
  }

  /// Decode order measurements with robust corruption handling
  /// Returns a CorruptionResult that contains both the decoded data and corruption info
  /// Enhanced with comprehensive logging and error handling
  CorruptionResult<Map<String, String>> decodeOrderMeasurements(Order order) {
    final measurements = order.measurements;

    DetailedLogger.db(
      'decodeOrderMeasurements called',
      metadata: {
        'orderId': order.id,
        'orderNumber': order.orderNumber,
        'measurementsLength': measurements?.length ?? 0,
        'measurementsIsNull': measurements == null,
        'measurementsIsEmpty': measurements?.isEmpty ?? true,
        'measurementsPreview':
            measurements?.substring(
              0,
              measurements.length > 200 ? 200 : measurements.length,
            ) ??
            'null',
      },
    );

    if (measurements == null || measurements.isEmpty) {
      DetailedLogger.db(
        'No measurements found for order - this is OK if measurements not yet added',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'syncStatus': order.syncStatus,
        },
      );
      return CorruptionResult.success(<String, String>{});
    }

    try {
      final decoded = jsonDecode(measurements);

      if (decoded is! Map) {
        final corruptionInfo = CorruptionInfo(
          orderId: order.id,
          corruptionType: CorruptionType.invalidJsonType,
          originalData: measurements,
          parsedDataType: decoded.runtimeType.toString(),
          severity: CorruptionSeverity.high,
        );

        DetailedLogger.error(
          'MEASUREMENTS CORRUPTION: decoded value is not a Map',
          metadata: {
            'orderId': order.id,
            'orderNumber': order.orderNumber,
            'decodedType': decoded.runtimeType.toString(),
            'originalDataLength': measurements.length,
            'corruptionType': 'invalid_json_type',
            'syncStatus': order.syncStatus,
          },
        );

        _autoHealCorruptedMeasurements(order, measurements);

        return CorruptionResult.corrupted(
          fallbackData: <String, String>{},
          corruptionInfo: corruptionInfo,
        );
      }

      final result = Map<String, String>.from(decoded);

      DetailedLogger.db(
        '✅ Measurements decoded successfully',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'measurementsCount': result.length,
          'fields': result.keys.toList(),
          'syncStatus': order.syncStatus,
        },
      );

      return CorruptionResult.success(result);
    } catch (e) {
      final corruptionInfo = CorruptionInfo(
        orderId: order.id,
        corruptionType: CorruptionType.jsonParseError,
        originalData: measurements,
        parsedDataType: 'parse_error',
        severity: CorruptionSeverity.critical,
        exception: e,
      );

      DetailedLogger.error(
        'Failed to decode measurements - corruption detected',
        exception: e,
        metadata: {
          'orderId': order.id,
          'rawMeasurementsLength': measurements.length,
          'rawMeasurementsPreview': measurements.substring(
            0,
            measurements.length > 100 ? 100 : measurements.length,
          ),
          'corruptionType': 'json_parse_error',
        },
      );

      return CorruptionResult.corrupted(
        fallbackData: <String, String>{},
        corruptionInfo: corruptionInfo,
      );
    }
  }

  /// Auto-heal corrupted measurements by clearing them
  Future<void> _autoHealCorruptedMeasurements(
    Order order,
    String corruptedData,
  ) async {
    try {
      DetailedLogger.info(
        'Auto-healing corrupted measurements',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'corruptedData': corruptedData.substring(
            0,
            corruptedData.length > 50 ? 50 : corruptedData.length,
          ),
        },
      );

      await (update(orders)..where((o) => o.id.equals(order.id))).write(
        OrdersCompanion(
          measurements: const Value(null),
          updatedAt: Value(DateTime.now().toUtc()),
          syncStatus: const Value('pending'),
        ),
      );

      DetailedLogger.success(
        'Corrupted measurements cleared - order can now be edited',
        metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to auto-heal corrupted measurements',
        exception: e,
        metadata: {'orderId': order.id},
      );
    }
  }

  /// Encode order measurements with validation and corruption prevention
  /// Returns a CorruptionResult that contains both the encoded data and any validation issues
  CorruptionResult<String?> encodeOrderMeasurements(
    Map<String, String>? measurements,
  ) {
    if (measurements == null || measurements.isEmpty) {
      return CorruptionResult.success(null);
    }

    try {
      final validated = <String, String>{};
      final invalidEntries = <String>[];

      for (final entry in measurements.entries) {
        if (entry.key.isNotEmpty && entry.value.isNotEmpty) {
          // Additional validation: check for reasonable measurement values
          if (entry.value.length <= 100) {
            // Reasonable measurement length limit
            validated[entry.key] = entry.value;
          } else {
            invalidEntries.add(
              '${entry.key}: value too long (${entry.value.length} chars)',
            );
          }
        } else {
          invalidEntries.add('${entry.key}: empty key or value');
        }
      }

      if (validated.isEmpty) {
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown',
          corruptionType: CorruptionType.invalidValueType,
          originalData: 'measurements_map',
          parsedDataType: 'validation_failed',
          severity: CorruptionSeverity.medium,
        );

        DetailedLogger.warning(
          'All measurement fields were empty or invalid after validation',
          metadata: {
            'originalCount': measurements.length,
            'invalidEntries': invalidEntries,
            'corruptionType': 'validation_failed',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: null,
          corruptionInfo: corruptionInfo,
        );
      }

      final encoded = jsonEncode(validated);

      // Validate the encoded JSON is not too large (prevent database bloat)
      if (encoded.length > 10000) {
        // 10KB limit for measurements
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown',
          corruptionType: CorruptionType.dataTruncated,
          originalData: encoded,
          parsedDataType: 'too_large',
          severity: CorruptionSeverity.high,
        );

        DetailedLogger.warning(
          'Measurements data too large, truncating',
          metadata: {
            'encodedLength': encoded.length,
            'limit': 10000,
            'corruptionType': 'data_too_large',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: jsonEncode(validated), // Still return the data
          corruptionInfo: corruptionInfo,
        );
      }

      DetailedLogger.db(
        'Measurements encoded successfully',
        metadata: {
          'measurementsCount': validated.length,
          'fields': validated.keys.toList(),
          'encodedLength': encoded.length,
        },
      );

      return CorruptionResult.success(encoded);
    } catch (e) {
      final corruptionInfo = CorruptionInfo(
        orderId: 'unknown',
        corruptionType: CorruptionType.encodingError,
        originalData: 'measurements_map',
        parsedDataType: 'encoding_failed',
        severity: CorruptionSeverity.critical,
        exception: e,
      );

      DetailedLogger.error(
        'Failed to encode measurements - critical error',
        exception: e,
        metadata: {
          'measurementsCount': measurements.length,
          'corruptionType': 'encoding_error',
        },
      );

      return CorruptionResult.corrupted(
        fallbackData: null,
        corruptionInfo: corruptionInfo,
      );
    }
  }

  // Helper methods for garments JSON encoding/decoding
  CorruptionResult<String> encodeGarments(List<models.Garment> garments) {
    if (garments.isEmpty) {
      return CorruptionResult.success('[]');
    }

    try {
      final garmentsJson = <Map<String, dynamic>>[];
      final invalidGarments = <int>[];

      for (var i = 0; i < garments.length; i++) {
        try {
          final garmentJson = garments[i].toJson();
          // Validate garment JSON is reasonable size
          if (jsonEncode(garmentJson).length <= 2000) {
            // 2KB per garment limit
            garmentsJson.add(garmentJson);
          } else {
            invalidGarments.add(i);
          }
        } catch (e) {
          invalidGarments.add(i);
          DetailedLogger.warning(
            'Failed to encode garment at index $i',
            metadata: {
              'index': i,
              'garmentId': garments[i].id,
              'error': e.toString(),
            },
          );
        }
      }

      if (garmentsJson.isEmpty) {
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown',
          corruptionType: CorruptionType.invalidValueType,
          originalData: 'garments_list',
          parsedDataType: 'encoding_failed',
          severity: CorruptionSeverity.critical,
        );

        DetailedLogger.error(
          'All garments failed to encode',
          metadata: {
            'garmentsCount': garments.length,
            'invalidGarments': invalidGarments,
            'corruptionType': 'all_garments_invalid',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: '[]',
          corruptionInfo: corruptionInfo,
        );
      }

      final encoded = jsonEncode(garmentsJson);

      // Check total size
      if (encoded.length > 50000) {
        // 50KB limit for all garments
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown',
          corruptionType: CorruptionType.dataTruncated,
          originalData: encoded,
          parsedDataType: 'too_large',
          severity: CorruptionSeverity.high,
        );

        DetailedLogger.warning(
          'Garments data too large, truncating',
          metadata: {
            'encodedLength': encoded.length,
            'limit': 50000,
            'corruptionType': 'data_too_large',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: encoded, // Still return the data
          corruptionInfo: corruptionInfo,
        );
      }

      if (invalidGarments.isNotEmpty) {
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown',
          corruptionType: CorruptionType.invalidValueType,
          originalData: 'garments_list',
          parsedDataType: 'partial_encoding_failed',
          severity: CorruptionSeverity.medium,
        );

        DetailedLogger.warning(
          'Some garments failed to encode: ${invalidGarments.length}/${garments.length}',
          metadata: {
            'totalGarments': garments.length,
            'invalidGarments': invalidGarments.length,
            'invalidIndices': invalidGarments,
            'corruptionType': 'partial_garment_encoding_failed',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: encoded,
          corruptionInfo: corruptionInfo,
        );
      }

      DetailedLogger.db(
        'Garments encoded successfully',
        metadata: {
          'garmentsCount': garments.length,
          'encodedLength': encoded.length,
        },
      );

      return CorruptionResult.success(encoded);
    } catch (e) {
      final corruptionInfo = CorruptionInfo(
        orderId: 'unknown',
        corruptionType: CorruptionType.encodingError,
        originalData: 'garments_list',
        parsedDataType: 'encoding_failed',
        severity: CorruptionSeverity.critical,
        exception: e,
      );

      DetailedLogger.error(
        'Failed to encode garments - critical error',
        exception: e,
        metadata: {
          'garmentsCount': garments.length,
          'corruptionType': 'garment_encoding_error',
        },
      );

      return CorruptionResult.corrupted(
        fallbackData: '[]',
        corruptionInfo: corruptionInfo,
      );
    }
  }

  /// Decode garments with robust corruption handling
  /// Returns a CorruptionResult that contains both the decoded data and corruption info
  CorruptionResult<List<models.Garment>> decodeGarments(String? garmentsJson) {
    if (garmentsJson == null || garmentsJson.isEmpty || garmentsJson == '[]') {
      return CorruptionResult.success([]);
    }

    try {
      final decoded = jsonDecode(garmentsJson);

      if (decoded is! List) {
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown', // We don't have order context here
          corruptionType: CorruptionType.invalidJsonType,
          originalData: garmentsJson,
          parsedDataType: decoded.runtimeType.toString(),
          severity: CorruptionSeverity.high,
        );

        DetailedLogger.error(
          'Garments JSON corruption: decoded value is not a List',
          metadata: {
            'decodedType': decoded.runtimeType.toString(),
            'originalDataLength': garmentsJson.length,
            'corruptionType': 'invalid_json_type',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: [],
          corruptionInfo: corruptionInfo,
        );
      }

      final garments = <models.Garment>[];
      final corruptedGarments = <int>[];

      for (var i = 0; i < decoded.length; i++) {
        try {
          final garment = models.Garment.fromJson(
            decoded[i] as Map<String, dynamic>,
          );
          garments.add(garment);
        } catch (e) {
          corruptedGarments.add(i);
          DetailedLogger.warning(
            'Failed to decode garment at index $i',
            metadata: {
              'index': i,
              'garmentData': decoded[i].toString(),
              'error': e.toString(),
            },
          );
        }
      }

      if (corruptedGarments.isNotEmpty) {
        final corruptionInfo = CorruptionInfo(
          orderId: 'unknown', // We don't have order context here
          corruptionType: CorruptionType.invalidValueType,
          originalData: garmentsJson,
          parsedDataType: 'List_with_corrupted_items',
          severity: corruptedGarments.length == decoded.length
              ? CorruptionSeverity.critical
              : CorruptionSeverity.medium,
        );

        DetailedLogger.warning(
          'Garments corruption: ${corruptedGarments.length}/${decoded.length} garments corrupted',
          metadata: {
            'totalGarments': decoded.length,
            'corruptedGarments': corruptedGarments.length,
            'corruptedIndices': corruptedGarments,
            'corruptionType': 'partial_garment_corruption',
          },
        );

        return CorruptionResult.corrupted(
          fallbackData: garments,
          corruptionInfo: corruptionInfo,
        );
      }

      DetailedLogger.db(
        'Garments decoded successfully',
        metadata: {'garmentsCount': garments.length},
      );

      return CorruptionResult.success(garments);
    } catch (e) {
      final corruptionInfo = CorruptionInfo(
        orderId: 'unknown', // We don't have order context here
        corruptionType: CorruptionType.jsonParseError,
        originalData: garmentsJson,
        parsedDataType: 'parse_error',
        severity: CorruptionSeverity.critical,
        exception: e,
      );

      DetailedLogger.error(
        'Failed to decode garments JSON - critical corruption',
        exception: e,
        metadata: {
          'garmentsJsonLength': garmentsJson.length,
          'garmentsJsonPreview': garmentsJson.substring(
            0,
            garmentsJson.length > 100 ? 100 : garmentsJson.length,
          ),
          'corruptionType': 'json_parse_error',
        },
      );

      return CorruptionResult.corrupted(
        fallbackData: [],
        corruptionInfo: corruptionInfo,
      );
    }
  }

  // Helper method to convert Drift Order to models.Order with decoded garments
  models.Order _orderToModel(Order driftOrder) {
    final garmentsResult = decodeGarments(driftOrder.garments);
    final measurementsResult = decodeOrderMeasurements(driftOrder);

    // Log and store corruption information for analysis
    if (garmentsResult.hasCorruption && garmentsResult.corruptionInfo != null) {
      DetailedLogger.warning(
        'Garments corruption detected in order ${driftOrder.id}',
        metadata: garmentsResult.corruptionInfo!.toJson(),
      );

      // Store corruption info for later analysis and create backup (fire-and-forget)
      Future.microtask(() async {
        await logCorruptionInfo(garmentsResult.corruptionInfo!);
        if (driftOrder.garments != null && driftOrder.garments!.isNotEmpty) {
          await createCorruptionBackup(
            orderId: driftOrder.id,
            dataType: 'garments',
            corruptedData: driftOrder.garments!,
            corruptionInfo: garmentsResult.corruptionInfo!,
          );
        }
      }).catchError((e) {
        // Ignore errors in background backup creation
      });
    }

    if (measurementsResult.hasCorruption &&
        measurementsResult.corruptionInfo != null) {
      DetailedLogger.warning(
        'Measurements corruption detected in order ${driftOrder.id}',
        metadata: measurementsResult.corruptionInfo!.toJson(),
      );

      // Store corruption info for later analysis and create backup (fire-and-forget)
      Future.microtask(() async {
        await logCorruptionInfo(measurementsResult.corruptionInfo!);
        if (driftOrder.measurements != null &&
            driftOrder.measurements!.isNotEmpty) {
          await createCorruptionBackup(
            orderId: driftOrder.id,
            dataType: 'measurements',
            corruptedData: driftOrder.measurements!,
            corruptionInfo: measurementsResult.corruptionInfo!,
          );
        }
      }).catchError((e) {
        // Ignore errors in background backup creation
      });
    }

    return models.Order(
      id: driftOrder.id,
      orderNumber: driftOrder.orderNumber,
      customerName: driftOrder.customerName,
      phone: driftOrder.phone,
      address: driftOrder.address,
      orderReceivedAt: driftOrder.orderReceivedAt,
      deliveryDate: driftOrder.deliveryDate,
      status: driftOrder.status,
      notes: driftOrder.notes,
      measurements: driftOrder.measurements,
      total: driftOrder.total,
      paid: driftOrder.paid,
      remaining: driftOrder.remaining,
      garments: garmentsResult.getData(),
      attachments: [], // Will be loaded separately if needed
      createdAt: driftOrder.createdAt,
      updatedAt: driftOrder.updatedAt,
      syncStatus: driftOrder.syncStatus,
      remoteId: driftOrder.remoteId,
      deleted: driftOrder.deleted,
      reminderEnabled: driftOrder.reminderEnabled,
      reminderDaysBeforeDelivery: driftOrder.reminderDaysBeforeDelivery,
      reminderTime: driftOrder.reminderTime,
      notificationId: driftOrder.notificationId,
    );
  }

  // Updated order retrieval methods that return models.Order with garments
  Future<models.Order?> getOrderByIdWithGarments(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    return db.safeExecute(() async {
      final query = select(orders)..where((o) => o.id.equals(validatedId));
      final order = await query.getSingleOrNull();

      if (order != null) {
        DetailedLogger.db(
          'Retrieved order with garments',
          metadata: {
            'orderId': order.id,
            'total': order.total,
            'paid': order.paid,
            'remaining': order.remaining,
            'garmentsCount': decodeGarments(order.garments).getData().length,
          },
        );
        return _orderToModel(order);
      }

      return null;
    });
  }

  Future<List<models.Order>> getAllOrdersWithGarments({
    int? limit,
    int? offset,
  }) async {
    PerformanceLogger.startTiming('getAllOrdersWithGarments');
    final query = select(orders)
      ..where((o) => o.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query.limit(limit, offset: offset ?? 0);
    }

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getAllOrdersWithGarments');

    PerformanceLogger.logDatabaseOperation(
      'getAllOrdersWithGarments',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    return result.map(_orderToModel).toList();
  }

  // Order CRUD operations
  Future<void> insertOrder(
    OrdersCompanion order,
    List<models.Garment> garments,
  ) async {
    PerformanceLogger.startTiming('insertOrder');

    DetailedLogger.db(
      'Inserting order with payment amounts',
      metadata: {
        'orderId': order.id.value,
        'total': order.total.present ? order.total.value : 'absent',
        'paid': order.paid.present ? order.paid.value : 'absent',
        'remaining': order.remaining.present ? order.remaining.value : 'absent',
        'garmentsCount': garments.length,
      },
    );

    // Determine garments JSON: prefer pre-encoded garments in companion
    // (e.g., from realtime sync) over the separate garments list parameter.
    // This prevents realtime sync from erasing garments when it passes [].
    final String garmentsJsonToUse;
    if (order.garments.present &&
        order.garments.value != null &&
        order.garments.value!.isNotEmpty &&
        order.garments.value != '[]') {
      // Companion already has valid garments JSON (e.g., from realtime sync)
      garmentsJsonToUse = order.garments.value!;
      DetailedLogger.db(
        'Using pre-encoded garments from companion',
        metadata: {
          'orderId': order.id.value,
          'garmentsJsonLength': order.garments.value!.length,
        },
      );
    } else {
      // Encode from the garments list parameter
      final garmentsResult = encodeGarments(garments);
      if (garmentsResult.hasCorruption) {
        DetailedLogger.warning(
          'Garments encoding issues detected during order insert',
          metadata: garmentsResult.corruptionInfo!.toJson(),
        );
      }
      garmentsJsonToUse = garmentsResult.getData();
    }

    // Encode measurements if present
    String? encodedMeasurements;
    if (order.measurements.present && order.measurements.value != null) {
      final measurementsValue = order.measurements.value;

      // Handle both String (JSON) and Map<String, String> types
      Map<String, String>? measurementsMap;
      if (measurementsValue is String && measurementsValue.isNotEmpty) {
        // Decode JSON string to Map
        try {
          final decoded = jsonDecode(measurementsValue);
          if (decoded is Map) {
            measurementsMap = Map<String, String>.from(decoded);
          }
        } catch (e) {
          DetailedLogger.error(
            'Failed to decode measurements JSON during insert',
            exception: e,
            metadata: {'measurementsValue': measurementsValue},
          );
        }
      } else if (measurementsValue != null) {
        // measurementsValue is a Map (either Map<String, String> or generic Map)
        try {
          measurementsMap = Map<String, String>.from(measurementsValue as Map);
        } catch (e) {
          DetailedLogger.error(
            'Failed to convert measurements to Map<String, String>',
            exception: e,
            metadata: {'measurementsValueType': measurementsValue.runtimeType},
          );
        }
      }

      if (measurementsMap != null && measurementsMap.isNotEmpty) {
        final measurementsResult = encodeOrderMeasurements(measurementsMap);
        if (measurementsResult.hasCorruption) {
          DetailedLogger.warning(
            'Measurements encoding issues detected during order insert',
            metadata: measurementsResult.corruptionInfo!.toJson(),
          );
        }
        encodedMeasurements = measurementsResult.getData();
      }
    }

    // Create order companion with encoded data
    final orderWithGarments = order.copyWith(
      garments: Value(garmentsJsonToUse),
      measurements: encodedMeasurements != null
          ? Value(encodedMeasurements)
          : order.measurements,
    );

    await transaction(() async {
      // Use INSERT OR REPLACE to handle UNIQUE constraint violations
      await into(orders).insertOnConflictUpdate(orderWithGarments);
    });

    PerformanceLogger.endTiming(
      'insertOrder',
      context: '${garments.length} garments',
    );
  }

  Future<void> updateOrder(OrdersCompanion order) async {
    PerformanceLogger.startTiming('updateOrder');

    DetailedLogger.db(
      'Updating order with payment amounts',
      metadata: {
        'orderId': order.id.value,
        'total': order.total.present ? order.total.value : 'unchanged',
        'paid': order.paid.present ? order.paid.value : 'unchanged',
        'remaining': order.remaining.present
            ? order.remaining.value
            : 'unchanged',
      },
    );

    // Handle garments encoding if present
    var orderToUpdate = order;
    if (order.garments.present && order.garments.value != null) {
      final garmentsJson = order.garments.value;
      if (garmentsJson != null && garmentsJson != '[]') {
        final garmentsResult = decodeGarments(garmentsJson);
        if (garmentsResult.hasCorruption) {
          DetailedLogger.warning(
            'Garments corruption detected during order update',
            metadata: garmentsResult.corruptionInfo!.toJson(),
          );
        }
        // Re-encode with corruption handling
        final garments = garmentsResult.getData();
        final reEncodedResult = encodeGarments(garments);
        if (reEncodedResult.hasCorruption) {
          DetailedLogger.warning(
            'Garments re-encoding issues during update',
            metadata: reEncodedResult.corruptionInfo!.toJson(),
          );
        }
        orderToUpdate = order.copyWith(
          garments: Value(reEncodedResult.getData()),
        );
      }
    }

    // Handle measurements encoding if present
    if (order.measurements.present && order.measurements.value != null) {
      final measurementsValue = order.measurements.value;

      // Handle both String (JSON) and Map<String, String> types
      Map<String, String>? measurementsMap;
      if (measurementsValue is String && measurementsValue.isNotEmpty) {
        // Decode JSON string to Map
        try {
          final decoded = jsonDecode(measurementsValue);
          if (decoded is Map) {
            measurementsMap = Map<String, String>.from(decoded);
          }
        } catch (e) {
          DetailedLogger.error(
            'Failed to decode measurements JSON during update',
            exception: e,
            metadata: {'measurementsValue': measurementsValue},
          );
        }
      } else if (measurementsValue != null) {
        // measurementsValue is a Map (either Map<String, String> or generic Map)
        try {
          measurementsMap = Map<String, String>.from(measurementsValue as Map);
        } catch (e) {
          DetailedLogger.error(
            'Failed to convert measurements to Map<String, String>',
            exception: e,
            metadata: {'measurementsValueType': measurementsValue.runtimeType},
          );
        }
      }

      if (measurementsMap != null && measurementsMap.isNotEmpty) {
        final measurementsResult = encodeOrderMeasurements(measurementsMap);
        if (measurementsResult.hasCorruption) {
          DetailedLogger.warning(
            'Measurements encoding issues detected during order update',
            metadata: measurementsResult.corruptionInfo!.toJson(),
          );
        }
        orderToUpdate = orderToUpdate.copyWith(
          measurements: Value(measurementsResult.getData()),
        );
      }
    }

    await (update(
      orders,
    )..where((o) => o.id.equals(orderToUpdate.id.value))).write(orderToUpdate);

    PerformanceLogger.endTiming(
      'updateOrder',
      context: 'order ${order.id.value}',
    );
  }

  Future<void> batchUpsertOrders(
    List<OrdersCompanion> ordersToInsert,
    List<OrdersCompanion> ordersToUpdate,
  ) async {
    if (ordersToInsert.isEmpty && ordersToUpdate.isEmpty) {
      return; // Skip if no work to do
    }

    PerformanceLogger.startTiming('batchUpsertOrders');

    // Use a single transaction for all operations for better performance
    await transaction(() async {
      // Batch inserts - use insertOnConflictUpdate for upsert semantics
      if (ordersToInsert.isNotEmpty) {
        PerformanceLogger.startTiming('batchUpsertOrders.inserts');
        for (final orderCompanion in ordersToInsert) {
          await into(orders).insertOnConflictUpdate(orderCompanion);
        }
        PerformanceLogger.endTiming('batchUpsertOrders.inserts');
      }

      // Batch updates - group updates to minimize overhead
      if (ordersToUpdate.isNotEmpty) {
        PerformanceLogger.startTiming('batchUpsertOrders.updates');
        for (final orderCompanion in ordersToUpdate) {
          await (update(orders)
                ..where((o) => o.id.equals(orderCompanion.id.value)))
              .write(orderCompanion);
        }
        PerformanceLogger.endTiming('batchUpsertOrders.updates');
      }
    });

    PerformanceLogger.endTiming(
      'batchUpsertOrders',
      context:
          '${ordersToInsert.length} inserts, ${ordersToUpdate.length} updates',
    );

    // Log database operation for monitoring
    DetailedLogger.db(
      'Batch upsert completed',
      metadata: {
        'inserts': ordersToInsert.length,
        'updates': ordersToUpdate.length,
        'total': ordersToInsert.length + ordersToUpdate.length,
      },
    );
  }

  Future<void> deleteOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await transaction(() async {
        // Get the order data for audit logging before deletion
        final order = await getOrderById(validatedId);
        if (order != null) {
          // Log the deletion in audit logs
          await insertAuditLog(
            AuditLogsCompanion(
              id: Value(InputValidationService.generateSafeId()),
              operationType: const Value('delete'),
              entityType: const Value('order'),
              entityId: Value(validatedId),
              oldValues: Value(_serializeOrderForAudit(order)),
              newValues: const Value(null), // No new values for deletion
              metadata: Value(
                jsonEncode({
                  'orderNumber': order.orderNumber,
                  'customerName': order.customerName,
                  'total': order.total,
                  'status': order.status,
                  'deletedAt': DateTime.now().toUtc().toIso8601String(),
                }),
              ),
              createdAt: Value(DateTime.now().toUtc()),
            ),
          );
        }

        // First, delete all related data
        await deleteAttachmentsForOrder(validatedId);

        // Delete notification logs - handled at the service level for better error handling

        // Delete sync logs for this order
        await (delete(
          syncLogs,
        )..where((s) => s.orderId.equals(validatedId))).go();

        // Finally, delete the order itself
        await (delete(orders)..where((o) => o.id.equals(validatedId))).go();

        // Log deletion for operational purposes
        DetailedLogger.db(
          'Order deleted completely with all related data',
          metadata: {'orderId': validatedId},
        );
      });
    });
  }

  Future<void> deleteAttachmentsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (delete(
        attachments,
      )..where((a) => a.orderId.equals(validatedId))).go();
    });
  }

  Future<void> markOrderDeleted(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      // Get the order data for audit logging before marking as deleted
      final order = await getOrderById(validatedId);
      if (order != null) {
        // Log the soft deletion in audit logs
        await insertAuditLog(
          AuditLogsCompanion(
            id: Value(InputValidationService.generateSafeId()),
            operationType: const Value('soft_delete'),
            entityType: const Value('order'),
            entityId: Value(validatedId),
            oldValues: Value(_serializeOrderForAudit(order)),
            newValues: Value(
              _serializeOrderForAudit(order.copyWith(deleted: true)),
            ),
            metadata: Value(
              jsonEncode({
                'reason': 'User requested soft deletion',
                'deletedAt': DateTime.now().toUtc().toIso8601String(),
              }),
            ),
            createdAt: Value(DateTime.now().toUtc()),
          ),
        );
      }

      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          deleted: const Value(true),
          syncStatus: const Value('pending'),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      // Log soft deletion for operational purposes
      DetailedLogger.db(
        'Order marked as deleted (soft delete), sync status set to pending',
        metadata: {'orderId': validatedId},
      );
    });
  }

  Future<void> markOrderComplete(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          status: const Value('completed'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  // Additional methods for app initialization
  Future<List<Order>> getUnsyncedOrders() async => (select(orders)..where(
          (o) => o.syncStatus.equals('pending') & o.deleted.equals(false),
        ))
        .get();

  Future<List<Order>> getAllOrders({int? limit, int? offset}) async {
    PerformanceLogger.startTiming('getAllOrders');
    final query = select(orders)
      ..where((o) => o.deleted.equals(false))
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query.limit(limit, offset: offset ?? 0);
    }

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getAllOrders');

    PerformanceLogger.logDatabaseOperation(
      'getAllOrders',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    // Log warning for slow queries
    if (duration.inMilliseconds > 100) {
      DetailedLogger.warning(
        'Slow getAllOrders query detected',
        metadata: {
          'duration_ms': duration.inMilliseconds,
          'result_count': result.length,
          'limit': limit,
          'offset': offset,
        },
      );
    }

    return result;
  }

  // Optimized method for getting paginated orders with better performance
  Future<List<Order>> getOrdersPaginated({
    int page = 1,
    int pageSize = 50,
    String? status,
    String? searchQuery,
  }) async {
    PerformanceLogger.startTiming('getOrdersPaginated');

    final offset = (page - 1) * pageSize;

    var query = select(orders)..where((o) => o.deleted.equals(false));

    // Apply status filter if provided
    if (status != null && status != 'all') {
      query = query..where((o) => o.status.equals(status));
    }

    // Apply search filter if provided
    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      query = query
        ..where(
          (o) =>
              o.customerName.lower().contains(lowerQuery) |
              o.phone.contains(searchQuery) |
              o.orderNumber.lower().contains(lowerQuery) |
              o.notes.lower().contains(lowerQuery),
        );
    }

    // Apply sorting and pagination
    query = query
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ])
      ..limit(pageSize, offset: offset);

    final result = await query.get();
    final duration = PerformanceLogger.endTiming('getOrdersPaginated');

    PerformanceLogger.logDatabaseOperation(
      'getOrdersPaginated',
      duration,
      table: 'orders',
      rowCount: result.length,
    );

    return result;
  }

  // Get total count for pagination (cached for better performance)
  Future<int> getOrdersCount({String? status, String? searchQuery}) async {
    PerformanceLogger.startTiming('getOrdersCount');

    final query = selectOnly(orders)..addColumns([orders.id.count()]);

    // Apply same filters as getOrdersPaginated for consistency
    if (status != null && status != 'all') {
      query.where(orders.status.equals(status));
    }

    if (searchQuery != null && searchQuery.isNotEmpty) {
      final lowerQuery = searchQuery.toLowerCase();
      query.where(
        orders.deleted.equals(false) &
            (orders.customerName.lower().contains(lowerQuery) |
                orders.phone.contains(searchQuery) |
                orders.orderNumber.lower().contains(lowerQuery) |
                orders.notes.lower().contains(lowerQuery)),
      );
    } else {
      query.where(orders.deleted.equals(false));
    }

    final result = await query.getSingle();
    final count = result.read(orders.id.count()) ?? 0;
    final duration = PerformanceLogger.endTiming('getOrdersCount');

    PerformanceLogger.logDatabaseOperation(
      'getOrdersCount',
      duration,
      table: 'orders',
      rowCount: count,
    );

    return count;
  }

  Future<List<Order>> getOrdersForYear(int year) async {
    PerformanceLogger.startTiming('getOrdersForYear');
    final likeYearNew = '$year-%';
    final likeYearOld = 'DH-$year-%';
    final result =
        await (select(orders)
              ..where(
                (o) =>
                    o.deleted.equals(false) &
                    (o.orderNumber.like(likeYearNew) |
                        o.orderNumber.like(likeYearOld)),
              )
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.orderNumber,
                  mode: OrderingMode.desc,
                ),
              ])
              ..limit(100))
            .get();
    PerformanceLogger.logDatabaseOperation(
      'getOrdersForYear',
      PerformanceLogger.endTiming('getOrdersForYear'),
      table: 'orders',
      rowCount: result.length,
    );
    return result;
  }

  Future<void> markOrderActive(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          status: const Value('active'),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> enableNotificationsForOrders(List<String> orderIds) async {
    final validatedIds = orderIds
        .map(InputValidationService.validateOrderId)
        .toList();
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.isIn(validatedIds))).write(
        OrdersCompanion(
          reminderEnabled: const Value(true),
          reminderDaysBeforeDelivery: const Value(1),
          reminderTime: const Value('12:00'),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<void> updateNotificationIds(
    Map<String, int> orderIdToNotificationId,
  ) async {
    await db.safeExecute(() async {
      for (final entry in orderIdToNotificationId.entries) {
        final validatedId = InputValidationService.validateOrderId(entry.key);
        await (update(orders)..where((o) => o.id.equals(validatedId))).write(
          OrdersCompanion(
            notificationId: Value(entry.value),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );
      }
    });
  }

  // Order queries
  Stream<List<Order>> watchActiveOrders() => (select(orders)
          ..where((o) => o.status.equals('active') & o.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .watch();

  Stream<List<Order>> watchCompletedOrders() => (select(orders)
          ..where((o) => o.status.equals('completed') & o.deleted.equals(false))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
          ]))
        .watch();

  Stream<List<Order>> watchAllOrders() => (select(orders)
          ..where((o) => o.deleted.equals(false))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch();

  Future<List<Order>> getActiveOrders() async => (select(orders)
          ..where((o) => o.status.equals('active') & o.deleted.equals(false))
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .get();

  Future<List<Order>> getActiveOrdersWithoutNotifications() async => (select(orders)
          ..where(
            (o) =>
                o.status.equals('active') &
                o.deleted.equals(false) &
                o.reminderEnabled.equals(false),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.deliveryDate)]))
        .get();

  Future<Order?> getOrderById(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    return db.safeExecute(() async {
      final query = select(orders)..where((o) => o.id.equals(validatedId));
      final order = await query.getSingleOrNull();

      if (order != null) {
        DetailedLogger.db(
          'Retrieved order with payment amounts',
          metadata: {
            'orderId': order.id,
            'total': order.total,
            'paid': order.paid,
            'remaining': order.remaining,
            'measurementsLength': order.measurements?.length ?? 0,
            'measurementsPreview':
                order.measurements?.substring(
                  0,
                  order.measurements!.length > 100
                      ? 100
                      : order.measurements!.length,
                ) ??
                'null',
          },
        );
      }

      return order;
    });
  }

  Future<List<Order>> searchOrders(String query) async {
    final validatedQuery = InputValidationService.validateSearchQuery(query);
    final lowerQuery = validatedQuery.toLowerCase();
    return db.safeExecute(() async => (select(orders)
            ..where(
              (o) =>
                  o.customerName.lower().contains(lowerQuery) |
                  o.phone.contains(validatedQuery) |
                  o.orderNumber.lower().contains(lowerQuery) |
                  o.notes.lower().contains(lowerQuery),
            )
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .get());
  }

  Future<List<Order>> searchOrdersWithFilters({
    String? query,
    String? status,
    DateTime? startDate,
    DateTime? endDate,
    String sortBy = 'created_at',
    String sortOrder = 'desc',
  }) async {
    var queryBuilder = select(orders);

    // Apply search filter
    if (query != null && query.isNotEmpty) {
      final lowerQuery = query.toLowerCase();
      queryBuilder = queryBuilder
        ..where(
          (o) =>
              o.customerName.lower().contains(lowerQuery) |
              o.phone.contains(query) |
              o.orderNumber.lower().contains(lowerQuery) |
              o.notes.lower().contains(lowerQuery),
        );
    }

    // Apply status filter
    if (status != null && status != 'all') {
      queryBuilder = queryBuilder..where((o) => o.status.equals(status));
    }

    // Apply date range filter
    if (startDate != null) {
      queryBuilder = queryBuilder
        ..where((o) => o.createdAt.isBiggerOrEqualValue(startDate));
    }
    if (endDate != null) {
      queryBuilder = queryBuilder
        ..where((o) => o.createdAt.isSmallerOrEqualValue(endDate));
    }

    // Apply sorting
    final mode = sortOrder == 'desc'
        ? OrderingMode.desc
        : OrderingMode.asc;
    switch (sortBy) {
      case 'customer_name':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.customerName, mode: mode),
          ]);
        break;
      case 'order_number':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.orderNumber, mode: mode),
          ]);
        break;
      case 'delivery_date':
        queryBuilder = queryBuilder
          ..orderBy([
            (t) => OrderingTerm(expression: t.deliveryDate, mode: mode),
          ]);
        break;
      case 'status':
        queryBuilder = queryBuilder
          ..orderBy([(t) => OrderingTerm(expression: t.status, mode: mode)]);
        break;
      case 'created_at':
      default:
        queryBuilder = queryBuilder
          ..orderBy([(t) => OrderingTerm(expression: t.createdAt, mode: mode)]);
        break;
    }

    return queryBuilder.get();
  }

  Future<Order?> getOrderByNumber(String orderNumber) async {
    final validatedOrderNumber = InputValidationService.validateOrderNumber(
      orderNumber,
    );
    return db.safeExecute(() async => (select(orders)
            ..where((o) => o.orderNumber.equals(validatedOrderNumber)))
          .getSingleOrNull());
  }

  // Sync operations
  Future<List<Order>> getPendingSyncOrders() async => (select(
      orders,
    )..where((o) => o.syncStatus.isIn(['pending', 'failed']))).get();

  Future<List<Order>> getDeletedOrdersPendingSync() async => (select(orders)..where(
          (o) => o.deleted.equals(true) & o.syncStatus.equals('pending'),
        ))
        .get();

  Future<List<Order>> getDeletedOrders({DateTime? since, int? limit}) async {
    var query = select(orders)..where((o) => o.deleted.equals(true));

    if (since != null) {
      query = query..where((o) => o.updatedAt.isBiggerThanValue(since));
    }

    query = query
      ..orderBy([
        (t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc),
      ]);

    if (limit != null) {
      query = query..limit(limit);
    }

    return query.get();
  }

  Future<void> recoverOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    await db.safeExecute(() async {
      // Get the order data for audit logging before recovery
      final order = await getOrderById(validatedId);
      if (order != null) {
        // Log the recovery in audit logs
        await insertAuditLog(
          AuditLogsCompanion(
            id: Value(InputValidationService.generateSafeId()),
            operationType: const Value('recover'),
            entityType: const Value('order'),
            entityId: Value(validatedId),
            oldValues: Value(_serializeOrderForAudit(order)),
            newValues: Value(
              _serializeOrderForAudit(order.copyWith(deleted: false)),
            ),
            metadata: Value(
              jsonEncode({
                'reason': 'User requested order recovery',
                'recoveredAt': DateTime.now().toUtc().toIso8601String(),
              }),
            ),
            createdAt: Value(DateTime.now().toUtc()),
          ),
        );
      }

      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          deleted: const Value(false),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      // Log recovery for operational purposes
      DetailedLogger.db(
        'Order recovered from deletion',
        metadata: {'orderId': validatedId},
      );
    });
  }

  Future<bool> canRecoverOrder(String orderId) async {
    final order = await getOrderById(orderId);
    if (order == null || !order.deleted) {
      return false;
    }

    // Check if order was deleted within recovery window (7 days)
    final recoveryWindow = DateTime.now().subtract(const Duration(days: 7));
    return order.updatedAt.isAfter(recoveryWindow);
  }

  Future<void> markOrderSyncing(String id) async {
    final validatedId = InputValidationService.validateOrderId(id);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        const OrdersCompanion(syncStatus: Value('syncing')),
      );
    });
  }

  Future<void> markOrderSynced(
    String id,
    String remoteId,
    DateTime updatedAt,
  ) async {
    final validatedId = InputValidationService.validateOrderId(id);
    final validatedRemoteId = InputValidationService.validateOrderId(remoteId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          syncStatus: const Value('synced'),
          remoteId: Value(validatedRemoteId),
          updatedAt: Value(updatedAt),
        ),
      );
    });
  }

  Future<void> markOrderSyncFailed(String id, String errorMessage) async {
    final validatedId = InputValidationService.validateOrderId(id);
    final validatedErrorMessage = InputValidationService.validateErrorMessage(
      errorMessage,
    );

    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        const OrdersCompanion(syncStatus: Value('failed')),
      );

      // Log the error
      await insertSyncLog(
        SyncLogsCompanion(
          id: Value(InputValidationService.generateSafeId()),
          orderId: Value(validatedId),
          status: const Value('failed'),
          errorMessage: Value(validatedErrorMessage),
          attemptCount: const Value(1),
          createdAt: Value(DateTime.now().toUtc()),
          lastAttemptAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<void> updateOrderRemoteId(String orderId, String remoteId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    final validatedRemoteId = InputValidationService.validateOrderId(remoteId);
    await db.safeExecute(() async {
      await (update(orders)..where((o) => o.id.equals(validatedId))).write(
        OrdersCompanion(
          remoteId: Value(validatedRemoteId),
          updatedAt: Value(DateTime.now()),
        ),
      );
    });
  }

  Future<void> batchUpdateSyncStatus(
    List<String> syncedOrderIds,
    Map<String, String> failedOrderIds,
  ) async {
    PerformanceLogger.startTiming('batchUpdateSyncStatus');
    await transaction(() async {
      final now = DateTime.now();
      for (final orderId in syncedOrderIds) {
        await (update(orders)..where((o) => o.id.equals(orderId))).write(
          OrdersCompanion(
            syncStatus: const Value('synced'),
            updatedAt: Value(now),
          ),
        );
      }
      for (final entry in failedOrderIds.entries) {
        await (update(orders)..where((o) => o.id.equals(entry.key))).write(
          OrdersCompanion(
            syncStatus: const Value('failed'),
            updatedAt: Value(now),
          ),
        );
      }
    });
    PerformanceLogger.endTiming(
      'batchUpdateSyncStatus',
      context:
          '${syncedOrderIds.length} synced, ${failedOrderIds.length} failed',
    );
  }

  // Attachment operations
  Future<List<Attachment>> getAttachmentsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    return db.safeExecute(() async => (select(
        attachments,
      )..where((a) => a.orderId.equals(validatedId))).get());
  }

  Future<List<Attachment>> getAttachmentsForOrders(List<String> orderIds) async {
    if (orderIds.isEmpty) return [];
    final validatedIds = orderIds
        .map(InputValidationService.validateOrderId)
        .toList();
    return db.safeExecute(() async => (select(
        attachments,
      )..where((a) => a.orderId.isIn(validatedIds))).get());
  }

  Future<void> insertAttachment(AttachmentsCompanion attachment) async {
    await into(attachments).insert(attachment);
  }

  Future<void> updateAttachment(AttachmentsCompanion attachment) async {
    await (update(
      attachments,
    )..where((a) => a.id.equals(attachment.id.value))).write(attachment);
  }

  Future<Attachment?> getAttachmentById(String attachmentId) async {
    final validatedId = InputValidationService.validateOrderId(attachmentId);
    return db.safeExecute(() async => (select(
        attachments,
      )..where((a) => a.id.equals(validatedId))).getSingleOrNull());
  }

  Future<void> deleteAttachment(String attachmentId) async {
    final validatedId = InputValidationService.validateOrderId(attachmentId);
    await db.safeExecute(() async {
      await (delete(attachments)..where((a) => a.id.equals(validatedId))).go();
    });
  }

  /// Delete all orders and related records (garments, attachments, sync logs)
  Future<void> deleteAllOrdersAndRelated() async {
    await db.safeExecute(() async {
      await transaction(() async {
        await delete(attachments).go();
        await delete(orders).go();
        await delete(syncLogs).go();
      });
    });
  }

  // Sync log operations
  Future<void> insertSyncLog(SyncLogsCompanion syncLog) async {
    await into(syncLogs).insert(syncLog);
  }

  /// Store corruption information for later analysis and recovery
  Future<void> logCorruptionInfo(CorruptionInfo corruptionInfo) async {
    try {
      await insertAuditLog(
        AuditLogsCompanion(
          id: Value(InputValidationService.generateSafeId()),
          operationType: const Value('corruption_detected'),
          entityType: const Value('measurements'),
          entityId: Value(corruptionInfo.orderId),
          oldValues: const Value(null),
          newValues: Value(jsonEncode(corruptionInfo.toJson())),
          metadata: Value(
            jsonEncode({
              'corruptionType': corruptionInfo.corruptionType.toString(),
              'severity': corruptionInfo.severity.toString(),
              'originalDataLength': corruptionInfo.originalData.length,
              'detectedAt': corruptionInfo.detectedAt.toIso8601String(),
            }),
          ),
          createdAt: Value(DateTime.now().toUtc()),
        ),
      );

      DetailedLogger.info(
        'Corruption information logged for analysis',
        metadata: corruptionInfo.toJson(),
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to log corruption information',
        exception: e,
        metadata: corruptionInfo.toJson(),
      );
    }
  }

  /// Create a backup of corrupted data for manual recovery
  Future<String?> createCorruptionBackup({
    required String orderId,
    required String dataType, // 'measurements' or 'garments'
    required String corruptedData,
    required CorruptionInfo corruptionInfo,
  }) async {
    try {
      final backupId = InputValidationService.generateSafeId();
      final backupFileName =
          'corruption_backup_${dataType}_${orderId}_$backupId.json';

      // Create backup record in audit logs with full corrupted data
      await insertAuditLog(
        AuditLogsCompanion(
          id: Value(backupId),
          operationType: const Value('corruption_backup'),
          entityType: Value(dataType),
          entityId: Value(orderId),
          oldValues: Value(corruptedData), // Store the full corrupted data
          newValues: Value(
            jsonEncode({
              'backupId': backupId,
              'dataType': dataType,
              'corruptionType': corruptionInfo.corruptionType.toString(),
              'severity': corruptionInfo.severity.toString(),
              'originalLength': corruptedData.length,
              'backupCreatedAt': DateTime.now().toUtc().toIso8601String(),
            }),
          ),
          metadata: Value(
            jsonEncode({
              'corruptionInfo': corruptionInfo.toJson(),
              'backupFileName': backupFileName,
              'dataPreview': corruptedData.substring(
                0,
                corruptedData.length > 200 ? 200 : corruptedData.length,
              ),
            }),
          ),
          createdAt: Value(DateTime.now().toUtc()),
        ),
      );

      DetailedLogger.info(
        'Corruption backup created for manual recovery',
        metadata: {
          'backupId': backupId,
          'orderId': orderId,
          'dataType': dataType,
          'corruptionType': corruptionInfo.corruptionType.toString(),
          'severity': corruptionInfo.severity.toString(),
          'dataLength': corruptedData.length,
        },
      );

      return backupId;
    } catch (e) {
      DetailedLogger.error(
        'Failed to create corruption backup',
        exception: e,
        metadata: {
          'orderId': orderId,
          'dataType': dataType,
          'dataLength': corruptedData.length,
        },
      );
      return null;
    }
  }

  /// Get all corruption backups for an order
  Future<List<Map<String, dynamic>>> getCorruptionBackups(
    String orderId,
  ) async {
    try {
      final backups = await getAuditLogs(
        entityId: orderId,
        operationType: 'corruption_backup',
      );

      return backups.map((backup) {
        final metadata =
            jsonDecode(backup.metadata ?? '{}') as Map<String, dynamic>;
        final newValues =
            jsonDecode(backup.newValues ?? '{}') as Map<String, dynamic>;

        return {
          'backupId': backup.id,
          'dataType': backup.entityType,
          'corruptionType': newValues['corruptionType'],
          'severity': newValues['severity'],
          'originalLength': newValues['originalLength'],
          'corruptedData': backup.oldValues, // The full corrupted data
          'backupCreatedAt': newValues['backupCreatedAt'],
          'dataPreview': metadata['dataPreview'],
        };
      }).toList();
    } catch (e) {
      DetailedLogger.error(
        'Failed to retrieve corruption backups',
        exception: e,
        metadata: {'orderId': orderId},
      );
      return [];
    }
  }

  // Audit log operations
  Future<void> insertAuditLog(AuditLogsCompanion auditLog) async {
    await into(auditLogs).insert(auditLog);
  }

  Future<List<AuditLog>> getAuditLogs({
    String? entityType,
    String? entityId,
    String? operationType,
    DateTime? fromDate,
    DateTime? toDate,
  }) async {
    var query = select(auditLogs);

    if (entityType != null) {
      query = query..where((a) => a.entityType.equals(entityType));
    }
    if (entityId != null) {
      query = query..where((a) => a.entityId.equals(entityId));
    }
    if (operationType != null) {
      query = query..where((a) => a.operationType.equals(operationType));
    }
    if (fromDate != null) {
      query = query..where((a) => a.createdAt.isBiggerOrEqualValue(fromDate));
    }
    if (toDate != null) {
      query = query..where((a) => a.createdAt.isSmallerOrEqualValue(toDate));
    }

    return (query..orderBy([
          (a) => OrderingTerm(expression: a.createdAt, mode: OrderingMode.desc),
        ]))
        .get();
  }

  Future<List<AuditLog>> getAuditLogsForOrder(String orderId) async => getAuditLogs(entityId: orderId, entityType: 'order');

  Future<List<AuditLog>> getAllAuditLogs() async => (select(auditLogs)..orderBy([
          (a) => OrderingTerm(expression: a.createdAt, mode: OrderingMode.desc),
        ]))
        .get();

  Future<List<SyncLog>> getSyncLogs() async => (select(
      syncLogs,
    )..orderBy([(s) => OrderingTerm.desc(s.createdAt)])).get();

  /// Comprehensive corruption auto-healing for a single order
  Future<CorruptionHealingResult> autoHealOrderCorruption(
    String orderId,
  ) async {
    try {
      DetailedLogger.info(
        'Starting comprehensive corruption auto-healing for order',
        metadata: {'orderId': orderId},
      );

      final order = await getOrderById(orderId);
      if (order == null) {
        return CorruptionHealingResult.failure('Order not found: $orderId', []);
      }

      final healingActions = <String>[];
      var hasCorruption = false;

      // Check and heal garments corruption
      if (order.garments != null && order.garments!.isNotEmpty) {
        final garmentsResult = decodeGarments(order.garments);
        if (garmentsResult.hasCorruption) {
          hasCorruption = true;
          await _autoHealCorruptedGarments(order, order.garments!);
          healingActions.add('Cleared corrupted garments data');
        }
      }

      // Check and heal measurements corruption
      if (order.measurements != null && order.measurements!.isNotEmpty) {
        final measurementsResult = decodeOrderMeasurements(order);
        if (measurementsResult.hasCorruption) {
          hasCorruption = true;
          await _autoHealCorruptedMeasurements(order, order.measurements!);
          healingActions.add('Cleared corrupted measurements data');
        }
      }

      if (hasCorruption) {
        // Mark order for sync to update remote
        await (update(orders)..where((o) => o.id.equals(orderId))).write(
          OrdersCompanion(
            syncStatus: const Value('pending'),
            updatedAt: Value(DateTime.now().toUtc()),
          ),
        );

        DetailedLogger.success(
          'Order corruption auto-healed successfully',
          metadata: {
            'orderId': orderId,
            'orderNumber': order.orderNumber,
            'healingActions': healingActions,
          },
        );

        return CorruptionHealingResult.success(
          'Order corruption auto-healed',
          healingActions,
        );
      } else {
        return CorruptionHealingResult.success(
          'No corruption detected in order',
          [],
        );
      }
    } catch (e) {
      DetailedLogger.error(
        'Failed to auto-heal order corruption',
        exception: e,
        metadata: {'orderId': orderId},
      );
      return CorruptionHealingResult.failure('Auto-healing failed: $e', []);
    }
  }

  /// Batch corruption auto-healing for multiple orders
  Future<BatchCorruptionHealingResult> batchAutoHealCorruption({
    List<String>? orderIds,
    bool healAllOrders = false,
  }) async {
    try {
      DetailedLogger.info(
        'Starting batch corruption auto-healing',
        metadata: {
          'healAllOrders': healAllOrders,
          'specificOrderIds': orderIds?.length ?? 0,
        },
      );

      List<String> targetOrderIds;
      if (healAllOrders) {
        final allOrders = await getAllOrders();
        targetOrderIds = allOrders.map((o) => o.id).toList();
      } else if (orderIds != null && orderIds.isNotEmpty) {
        targetOrderIds = orderIds;
      } else {
        return BatchCorruptionHealingResult.failure(
          'No orders specified for batch healing',
          [],
          [],
        );
      }

      final healingResults = <CorruptionHealingResult>[];
      final successfulHealings = <String>[];
      final failedHealings = <String>[];

      for (final orderId in targetOrderIds) {
        final result = await autoHealOrderCorruption(orderId);
        healingResults.add(result);

        if (result.isSuccessful) {
          successfulHealings.add(orderId);
        } else {
          failedHealings.add(orderId);
        }
      }

      final totalActions = healingResults
          .expand((r) => r.healingActions)
          .toList();

      DetailedLogger.success(
        'Batch corruption auto-healing completed',
        metadata: {
          'totalOrders': targetOrderIds.length,
          'successfulHealings': successfulHealings.length,
          'failedHealings': failedHealings.length,
          'totalHealingActions': totalActions.length,
        },
      );

      return BatchCorruptionHealingResult.success(
        'Batch healing completed: ${successfulHealings.length}/${targetOrderIds.length} orders healed',
        totalActions,
        successfulHealings,
        failedHealings,
      );
    } catch (e) {
      DetailedLogger.error(
        'Batch corruption auto-healing failed',
        exception: e,
      );
      return BatchCorruptionHealingResult.failure(
        'Batch healing failed: $e',
        [],
        [],
      );
    }
  }

  /// Auto-heal corrupted garments by clearing them
  Future<void> _autoHealCorruptedGarments(
    Order order,
    String corruptedData,
  ) async {
    try {
      DetailedLogger.info(
        'Auto-healing corrupted garments',
        metadata: {
          'orderId': order.id,
          'orderNumber': order.orderNumber,
          'corruptedData': corruptedData.substring(
            0,
            corruptedData.length > 50 ? 50 : corruptedData.length,
          ),
        },
      );

      await (update(orders)..where((o) => o.id.equals(order.id))).write(
        OrdersCompanion(
          garments: const Value(null),
          updatedAt: Value(DateTime.now().toUtc()),
          syncStatus: const Value('pending'),
        ),
      );

      DetailedLogger.success(
        'Corrupted garments cleared - order can now be edited',
        metadata: {'orderId': order.id, 'orderNumber': order.orderNumber},
      );
    } catch (e) {
      DetailedLogger.error(
        'Failed to auto-heal corrupted garments',
        exception: e,
        metadata: {'orderId': order.id},
      );
    }
  }

  /// Comprehensive corruption prevention for new data
  Future<CorruptionPreventionResult> preventCorruption({
    required String orderId,
    Map<String, String>? measurements,
    List<Map<String, dynamic>>? garments,
  }) async {
    try {
      final preventionActions = <String>[];
      var hasIssues = false;

      // Validate measurements before encoding
      if (measurements != null) {
        final validationResult = _validateMeasurementsData(measurements);
        if (!validationResult.isValid) {
          hasIssues = true;
          preventionActions.addAll(validationResult.issues);
        }
      }

      // Validate garments before encoding
      if (garments != null) {
        final validationResult = _validateGarmentsData(garments);
        if (!validationResult.isValid) {
          hasIssues = true;
          preventionActions.addAll(validationResult.issues);
        }
      }

      if (hasIssues) {
        DetailedLogger.warning(
          'Corruption prevention detected issues',
          metadata: {'orderId': orderId, 'issues': preventionActions},
        );

        return CorruptionPreventionResult.failure(
          'Data validation failed',
          preventionActions,
        );
      }

      return CorruptionPreventionResult.success(
        'Data validation passed',
        preventionActions,
      );
    } catch (e) {
      DetailedLogger.error(
        'Corruption prevention failed',
        exception: e,
        metadata: {'orderId': orderId},
      );
      return CorruptionPreventionResult.failure(
        'Prevention check failed: $e',
        [],
      );
    }
  }

  /// Validate measurements data for corruption prevention
  DataValidationResult _validateMeasurementsData(
    Map<String, String> measurements,
  ) {
    final issues = <String>[];

    for (final entry in measurements.entries) {
      // Check for empty keys or values
      if (entry.key.trim().isEmpty) {
        issues.add('Empty measurement key found');
      }
      if (entry.value.trim().isEmpty) {
        issues.add('Empty measurement value for key: ${entry.key}');
      }

      // Check for reasonable value lengths
      if (entry.value.length > 100) {
        issues.add('Measurement value too long for key: ${entry.key}');
      }

      // Check for suspicious characters that might cause JSON issues
      if (entry.value.contains('"') || entry.value.contains(r'\')) {
        issues.add(
          'Suspicious characters in measurement value for key: ${entry.key}',
        );
      }
    }

    return DataValidationResult(isValid: issues.isEmpty, issues: issues);
  }

  /// Validate garments data for corruption prevention
  DataValidationResult _validateGarmentsData(
    List<Map<String, dynamic>> garments,
  ) {
    final issues = <String>[];

    for (var i = 0; i < garments.length; i++) {
      final garment = garments[i];

      // Check required fields
      if (!garment.containsKey('id') || garment['id'] == null) {
        issues.add('Garment $i missing required id field');
      }
      if (!garment.containsKey('type') || garment['type'] == null) {
        issues.add('Garment $i missing required type field');
      }

      // Check for reasonable field values
      if (garment.containsKey('id') && garment['id'] is String) {
        final id = garment['id'] as String;
        if (id.length > 100) {
          issues.add('Garment $i has id too long');
        }
      }

      if (garment.containsKey('type') && garment['type'] is String) {
        final type = garment['type'] as String;
        if (type.length > 50) {
          issues.add('Garment $i has type too long');
        }
      }
    }

    return DataValidationResult(isValid: issues.isEmpty, issues: issues);
  }

  /// Get corruption statistics for monitoring
  Future<CorruptionStatistics> getCorruptionStatistics() async {
    try {
      final corruptionLogs = await getAuditLogs(
        operationType: 'corruption_detected',
        fromDate: DateTime.now().subtract(const Duration(days: 30)),
      );

      final backupLogs = await getAuditLogs(
        operationType: 'corruption_backup',
        fromDate: DateTime.now().subtract(const Duration(days: 30)),
      );

      final totalOrders = await getAllOrders();
      final corruptedOrders = <String>{};

      for (final log in corruptionLogs) {
        corruptedOrders.add(log.entityId);
      }

      final corruptionRate = totalOrders.isNotEmpty
          ? (corruptedOrders.length / totalOrders.length * 100)
          : 0.0;

      return CorruptionStatistics(
        totalCorruptionIncidents: corruptionLogs.length,
        totalBackupsCreated: backupLogs.length,
        corruptedOrdersCount: corruptedOrders.length,
        totalOrdersCount: totalOrders.length,
        corruptionRate: corruptionRate,
        lastCorruptionDate: corruptionLogs.isNotEmpty
            ? corruptionLogs.first.createdAt
            : null,
      );
    } catch (e) {
      DetailedLogger.error('Failed to get corruption statistics', exception: e);
      return CorruptionStatistics.empty();
    }
  }

  Future<List<SyncLog>> getFailedSyncLogs() async => (select(syncLogs)
          ..where((s) => s.status.equals('failed'))
          ..orderBy([(s) => OrderingTerm.desc(s.createdAt)]))
        .get();

  Future<List<SyncLog>> getSyncLogsForOrder(String orderId) async {
    final validatedId = InputValidationService.validateOrderId(orderId);
    return db.safeExecute(() async => (select(syncLogs)
            ..where((s) => s.orderId.equals(validatedId))
            ..orderBy([
              (t) => OrderingTerm(
                expression: t.createdAt,
                mode: OrderingMode.desc,
              ),
            ]))
          .get());
  }

  Future<List<SyncLog>> getAllSyncLogs() async => (select(syncLogs)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .get();

  // Statistics
  Future<int> getTotalOrdersCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.deleted.equals(false)))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getActiveOrdersCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(
                orders.status.equals('active') & orders.deleted.equals(false),
              ))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getPendingSyncCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.syncStatus.isIn(['pending', 'failed'])))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<int> getSyncedCount() async {
    final result =
        await (selectOnly(orders)
              ..addColumns([orders.id.count()])
              ..where(orders.syncStatus.equals('synced')))
            .getSingle();
    return result.read(orders.id.count()) ?? 0;
  }

  Future<void> clearSyncLogs() async {
    await delete(syncLogs).go();
  }

  Future<void> insertQueueOperation(
    NetworkOperationsQueueCompanion operation,
  ) async {
    await into(networkOperationsQueue).insert(operation);
  }

  Future<void> updateQueueOperation(
    NetworkOperationsQueueCompanion operation,
  ) async {
    await (update(
      networkOperationsQueue,
    )..where((t) => t.id.equals(operation.id.value))).write(operation);
  }

  Future<List<NetworkOperationsQueueData>> getQueuedOperations({
    int? limit,
  }) async {
    final query = select(networkOperationsQueue)
      ..where((t) => t.status.equals('queued'))
      ..orderBy([
        (t) => OrderingTerm(expression: t.priority),
        (t) => OrderingTerm(expression: t.createdAt),
      ]);

    if (limit != null) {
      query.limit(limit);
    }

    return query.get();
  }

  Future<List<NetworkOperationsQueueData>> getInProgressOperations() async => (select(networkOperationsQueue)
          ..where((t) => t.status.equals('in_progress'))
          ..orderBy([(t) => OrderingTerm(expression: t.lastAttemptAt)]))
        .get();

  Future<List<NetworkOperationsQueueData>> getPausedOperations() async => (select(networkOperationsQueue)
          ..where((t) => t.status.equals('paused'))
          ..orderBy([
            (t) => OrderingTerm(expression: t.priority),
            (t) => OrderingTerm(expression: t.lastAttemptAt),
          ]))
        .get();

  Future<List<NetworkOperationsQueueData>> getFailedOperations() async => (select(networkOperationsQueue)
          ..where((t) => t.status.equals('failed'))
          ..orderBy([
            (t) => OrderingTerm(
              expression: t.lastAttemptAt,
              mode: OrderingMode.desc,
            ),
          ]))
        .get();

  Future<List<NetworkOperationsQueueData>> getAllQueueOperations() async => (select(networkOperationsQueue)..orderBy([
          (t) => OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
        ]))
        .get();

  Future<NetworkOperationsQueueData?> getQueueOperationById(String id) async => (select(
      networkOperationsQueue,
    )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<NetworkOperationsQueueData?> getQueueOperationByEntity({
    required String entityId,
    required String operationType,
  }) async => (select(networkOperationsQueue)..where(
          (t) =>
              t.entityId.equals(entityId) &
              t.operationType.equals(operationType) &
              t.status.isNotIn(['completed', 'failed']),
        ))
        .getSingleOrNull();

  Future<void> deleteQueueOperation(String id) async {
    await (delete(networkOperationsQueue)..where((t) => t.id.equals(id))).go();
  }

  Future<void> cleanupCompletedOperations({
    Duration olderThan = const Duration(days: 7),
  }) async {
    final cutoffDate = DateTime.now().subtract(olderThan);
    await (delete(networkOperationsQueue)..where(
          (t) =>
              t.status.equals('completed') &
              t.completedAt.isSmallerThanValue(cutoffDate),
        ))
        .go();
  }

  Future<void> deleteFailedOperations() async {
    await (delete(
      networkOperationsQueue,
    )..where((t) => t.status.equals('failed'))).go();
  }

  Future<Map<String, int>> getQueueStatistics() async {
    final allOps = await getAllQueueOperations();

    return {
      'total': allOps.length,
      'queued': allOps.where((op) => op.status == 'queued').length,
      'in_progress': allOps.where((op) => op.status == 'in_progress').length,
      'paused': allOps.where((op) => op.status == 'paused').length,
      'completed': allOps.where((op) => op.status == 'completed').length,
      'failed': allOps.where((op) => op.status == 'failed').length,
    };
  }
}

// Corruption healing result classes
class CorruptionHealingResult {

  CorruptionHealingResult._({
    required this.isSuccessful,
    required this.message,
    required this.healingActions,
  });

  factory CorruptionHealingResult.success(
    String message,
    List<String> actions,
  ) => CorruptionHealingResult._(
      isSuccessful: true,
      message: message,
      healingActions: actions,
    );

  factory CorruptionHealingResult.failure(
    String message,
    List<String> actions,
  ) => CorruptionHealingResult._(
      isSuccessful: false,
      message: message,
      healingActions: actions,
    );
  final bool isSuccessful;
  final String message;
  final List<String> healingActions;
}

class BatchCorruptionHealingResult {

  BatchCorruptionHealingResult._({
    required this.isSuccessful,
    required this.message,
    required this.totalHealingActions,
    required this.successfulHealings,
    required this.failedHealings,
  });

  factory BatchCorruptionHealingResult.success(
    String message,
    List<String> totalActions,
    List<String> successful,
    List<String> failed,
  ) => BatchCorruptionHealingResult._(
      isSuccessful: true,
      message: message,
      totalHealingActions: totalActions,
      successfulHealings: successful,
      failedHealings: failed,
    );

  factory BatchCorruptionHealingResult.failure(
    String message,
    List<String> totalActions,
    List<String> failed,
  ) => BatchCorruptionHealingResult._(
      isSuccessful: false,
      message: message,
      totalHealingActions: totalActions,
      successfulHealings: [],
      failedHealings: failed,
    );
  final bool isSuccessful;
  final String message;
  final List<String> totalHealingActions;
  final List<String> successfulHealings;
  final List<String> failedHealings;
}

class CorruptionPreventionResult {

  CorruptionPreventionResult._({
    required this.isSuccessful,
    required this.message,
    required this.preventionActions,
  });

  factory CorruptionPreventionResult.success(
    String message,
    List<String> actions,
  ) => CorruptionPreventionResult._(
      isSuccessful: true,
      message: message,
      preventionActions: actions,
    );

  factory CorruptionPreventionResult.failure(
    String message,
    List<String> actions,
  ) => CorruptionPreventionResult._(
      isSuccessful: false,
      message: message,
      preventionActions: actions,
    );
  final bool isSuccessful;
  final String message;
  final List<String> preventionActions;
}

class DataValidationResult {

  DataValidationResult({required this.isValid, required this.issues});
  final bool isValid;
  final List<String> issues;
}

class CorruptionStatistics {

  CorruptionStatistics({
    required this.totalCorruptionIncidents,
    required this.totalBackupsCreated,
    required this.corruptedOrdersCount,
    required this.totalOrdersCount,
    required this.corruptionRate,
    this.lastCorruptionDate,
  });

  factory CorruptionStatistics.empty() => CorruptionStatistics(
      totalCorruptionIncidents: 0,
      totalBackupsCreated: 0,
      corruptedOrdersCount: 0,
      totalOrdersCount: 0,
      corruptionRate: 0,
    );
  final int totalCorruptionIncidents;
  final int totalBackupsCreated;
  final int corruptedOrdersCount;
  final int totalOrdersCount;
  final double corruptionRate;
  final DateTime? lastCorruptionDate;

  Map<String, dynamic> toJson() => {
      'totalCorruptionIncidents': totalCorruptionIncidents,
      'totalBackupsCreated': totalBackupsCreated,
      'corruptedOrdersCount': corruptedOrdersCount,
      'totalOrdersCount': totalOrdersCount,
      'corruptionRate': corruptionRate,
      'lastCorruptionDate': lastCorruptionDate?.toIso8601String(),
    };
}
