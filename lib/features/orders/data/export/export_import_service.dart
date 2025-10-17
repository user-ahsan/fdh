import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'dart:developer' as developer;

import 'package:archive/archive_io.dart';
import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';
// supabase_flutter import removed with JSON/CSV removal

import '../../../../shared/models/order.dart' as models;
import '../../../../shared/models/garment_type.dart';
import '../../../../shared/services/media/file_picker_service.dart';
import '../db/app_database.dart';
import '../db/orders_dao.dart';

class ExportImportService {
  ExportImportService(this._ordersDao);

  final OrdersDao _ordersDao;

  // Removed JSON export per request

  // Removed CSV export per request

  // Removed light JSON export per request

  // Helper: check if Supabase backend reachable (used to decide export fallback)
  // Removed backend availability check used only for JSON/CSV export

  // Removed JSON/CSV file picker export per request

  // Removed JSON direct file export per request

  // Removed JSON/CSV export and share per request

  // Removed JSON import per request

  // Removed CSV import per request

  // Removed JSON/CSV file-picker import per request

  // Export full dataset as a ZIP: root directory named by current date, each order as subfolder with order.json and images
  Future<String?> exportAsZipWithImages() async {
    try {
      developer.log('Export ZIP: start', name: 'Export');
      // Prepare temp working directory
      final tempDir = await getTemporaryDirectory();
      final rootDirName = _getDateStamp();
      final workingRoot = Directory(p.join(tempDir.path, rootDirName));
      if (workingRoot.existsSync()) {
        workingRoot.deleteSync(recursive: true);
      }
      workingRoot.createSync(recursive: true);

      // Gather data
      final orders = await _ordersDao.getAllOrders();

      for (final order in orders) {
        final orderFolderName = _sanitizeName(order.orderNumber);
        final orderDir = Directory(p.join(workingRoot.path, orderFolderName));
        orderDir.createSync(recursive: true);

        final orderWithGarments = await _ordersDao.getOrderByIdWithGarments(
          order.id,
        );
        final garments = orderWithGarments?.garments ?? [];
        final attachments = await _ordersDao.getAttachmentsForOrder(order.id);

        // Copy images into order folder and build attachment JSON metadata with local file names
        final attachmentJsonList = <Map<String, dynamic>>[];
        for (final att in attachments) {
          final attJson = att.toJson();

          String? imageFileName;
          if (att.filePath.isNotEmpty) {
            final src = File(att.filePath);
            if (src.existsSync()) {
              imageFileName = att.fileName;
              final destPath = p.join(orderDir.path, imageFileName);
              File(destPath).writeAsBytesSync(src.readAsBytesSync());
              attJson['imageFileName'] = imageFileName;
            }
          }

          if (att.thumbnailPath != null && att.thumbnailPath!.isNotEmpty) {
            final thumbSrc = File(att.thumbnailPath!);
            if (thumbSrc.existsSync()) {
              final thumbName = _thumbnailNameFor(att);
              final destPath = p.join(orderDir.path, thumbName);
              File(destPath).writeAsBytesSync(thumbSrc.readAsBytesSync());
              attJson['thumbnailFileName'] = thumbName;
            }
          }

          attachmentJsonList.add(attJson);
        }

        // Write order.json into the folder
        final orderJson = {
          'order': order.toJson(),
          'garments': garments.map(_garmentToPortableJson).toList(),
          'attachments': attachmentJsonList,
        };
        final orderJsonPath = p.join(orderDir.path, 'order.json');
        File(orderJsonPath).writeAsStringSync(
          const JsonEncoder.withIndent('  ').convert(orderJson),
        );
      }

      // Compute destination path
      final suggestedName = 'dulhahouse_backup_${_getTimestamp()}.zip';
      String zipPath;
      // On mobile, saving via file picker requires bytes; instead, write to app storage
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        final Directory baseDir = Platform.isAndroid
            ? (await getExternalStorageDirectory() ??
                  await getApplicationDocumentsDirectory())
            : await getApplicationDocumentsDirectory();
        final backupsDir = Directory(
          p.join(baseDir.path, 'DulhaHouse', 'Backups'),
        );
        if (!backupsDir.existsSync()) {
          backupsDir.createSync(recursive: true);
        }
        zipPath = p.join(backupsDir.path, suggestedName);
      } else {
        final savePath = await FilePickerService.saveFile(
          dialogTitle: 'Save backup zip',
          fileName: suggestedName,
          allowedExtensions: ['zip'],
        );
        // Fallback to temp zip if user cancels save dialog
        zipPath = savePath ?? p.join(tempDir.path, suggestedName);
      }

      // Create zip synchronously to avoid isolate send restrictions from drift objects
      developer.log(
        'Export ZIP: zipping ${workingRoot.path} → $zipPath',
        name: 'Export',
      );
      final encoder = ZipFileEncoder();
      encoder.create(zipPath);
      encoder.addDirectory(workingRoot);
      encoder.close();
      developer.log('Export ZIP: zip complete at $zipPath', name: 'Export');

      // Cleanup working directory
      try {
        if (workingRoot.existsSync()) {
          workingRoot.deleteSync(recursive: true);
        }
      } catch (_) {}

      // If saved to temp (desktop picker cancel), share it as fallback
      if (!kIsWeb && !(Platform.isAndroid || Platform.isIOS)) {
        // We only attempted picker on desktop/web path above.
        // If zipPath resides in tempDir (picker canceled), offer share.
        if (p.dirname(zipPath) == tempDir.path) {
          await Share.shareXFiles([XFile(zipPath)], text: 'DulhaHouse Backup');
        }
      }

      return zipPath;
    } catch (e) {
      developer.log('Export ZIP: failed $e', name: 'Export', error: e);
      throw Exception('Failed to export ZIP: $e');
    }
  }

  // Explicit: Save ZIP directly to app storage (Android/iOS) or user-picked dir (desktop)
  Future<String> exportAsZipWithImagesToLocalStorage() async {
    final result = await exportAsZipWithImages();
    if (result == null) {
      throw Exception('Export canceled');
    }
    return result;
  }

  // compute-based zipping removed due to isolate send restrictions

  // Import from ZIP produced by exportAsZipWithImages
  Future<ImportResult> importFromZip(String zipFilePath) async {
    try {
      // Extract ZIP to temp directory
      final tempDir = await getTemporaryDirectory();
      final extractDir = Directory(
        p.join(tempDir.path, 'import_${_getTimestamp()}'),
      );
      if (extractDir.existsSync()) {
        extractDir.deleteSync(recursive: true);
      }
      extractDir.createSync(recursive: true);

      extractFileToDisk(zipFilePath, extractDir.path);

      int importedOrders = 0;
      int skippedOrders = 0;
      int importedImages = 0;
      final errors = <String>[];

      // Find all order.json files anywhere under extracted root
      final orderJsonFiles = extractDir
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => p.basename(f.path).toLowerCase() == 'order.json')
          .toList();

      for (final orderJsonFile in orderJsonFiles) {
        final orderDir = Directory(p.dirname(orderJsonFile.path));
        try {
          final orderJsonContent = orderJsonFile.readAsStringSync();
          final Map<String, dynamic> orderBundle = json.decode(
            orderJsonContent,
          );
          final orderMap = Map<String, dynamic>.from(
            orderBundle['order'] as Map,
          );
          _normalizeOrderMap(orderMap, p.basename(orderDir.path));
          final garmentsData = orderBundle['garments'] as List<dynamic>? ?? [];
          final attachmentsData =
              orderBundle['attachments'] as List<dynamic>? ?? [];

          // Build order model first
          final order = models.Order.fromJson(orderMap);

          // Skip if order exists
          final existingOrder = await _ordersDao.getOrderByNumber(
            order.orderNumber,
          );
          if (existingOrder != null) {
            skippedOrders++;
            continue;
          }

          // Insert order and garments
          await _ordersDao.insertOrder(
            OrdersCompanion(
              id: Value(order.id),
              orderNumber: Value(order.orderNumber),
              customerName: Value(order.customerName),
              phone: Value(order.phone),
              address: Value(order.address),
              orderReceivedAt: Value(order.orderReceivedAt),
              deliveryDate: Value(order.deliveryDate),
              status: Value(order.status),
              notes: Value(order.notes),
              measurements: Value(order.measurements),
              total: Value(order.total),
              paid: Value(order.paid),
              remaining: Value(order.remaining),
              createdAt: Value(order.createdAt),
              updatedAt: Value(order.updatedAt),
              syncStatus: const Value('pending'),
              remoteId: Value(order.remoteId),
              deleted: Value(order.deleted),
            ),
            garmentsData.map((raw) {
              final g = Map<String, dynamic>.from(raw as Map);
              final id = (g['id'] as String?) ?? const Uuid().v4();
              final typeStr = (g['type'] as String?) ?? 'other';
              final qv = g['quantity'];
              final quantity = qv is int ? qv : (qv is num ? qv.toInt() : 1);
              final notes = g['notes'] as String?;
              final rate = (g['rate'] as num?)?.toDouble() ?? 0.0;

              // Convert to models.Garment with improved type handling
              String typeId;
              if (g.containsKey('type_id') && (g['type_id'] as String).isNotEmpty) {
                // New format: use type_id directly
                typeId = g['type_id'] as String;
              } else if (g.containsKey('type_name')) {
                // Export format: use type_name to find ID
                final garmentType = GarmentType.fromString(g['type_name'] as String);
                typeId = garmentType.id;
              } else {
                // Legacy format: use type string
                final garmentType = GarmentType.fromString(typeStr);
                typeId = garmentType.id;
              }
              
              return models.Garment(
                id: id,
                orderId: order.id,
                typeId: typeId,
                quantity: quantity,
                rate: rate,
                notes: notes,
              );
            }).toList(),
          );

          // Import attachments: read image files from disk and pass as base64 to reuse helper
          for (final raw in attachmentsData) {
            try {
              final Map<String, dynamic> att = Map<String, dynamic>.from(raw);

              // Image
              final imageFileName = att['imageFileName'] as String?;
              if (imageFileName != null) {
                final imagePath = p.join(orderDir.path, imageFileName);
                final imgFile = File(imagePath);
                if (imgFile.existsSync()) {
                  att['imageData'] = base64Encode(imgFile.readAsBytesSync());
                }
              }

              // Thumbnail
              final thumbName = att['thumbnailFileName'] as String?;
              if (thumbName != null) {
                final thumbPath = p.join(orderDir.path, thumbName);
                final tFile = File(thumbPath);
                if (tFile.existsSync()) {
                  att['thumbnailData'] = base64Encode(tFile.readAsBytesSync());
                }
              }

              await _importAttachmentWithImage(order.id, att);
              if (att['imageData'] != null) {
                importedImages++;
              }
            } catch (e) {
              errors.add('Failed attachment in ${order.orderNumber}: $e');
            }
          }

          importedOrders++;
        } catch (e) {
          errors.add('Failed to import from folder ${orderDir.path}: $e');
        }
      }

      // Cleanup extracted files
      try {
        if (extractDir.existsSync()) {
          extractDir.deleteSync(recursive: true);
        }
      } catch (_) {}

      return ImportResult(
        importedOrders: importedOrders,
        skippedOrders: skippedOrders,
        importedImages: importedImages,
        errors: errors,
      );
    } catch (e) {
      throw Exception('Failed to import ZIP: $e');
    }
  }

  // Import from file
  Future<ImportResult> importFromFile() async {
    try {
      // Check if file picker is supported on current platform
      if (!FilePickerService.isSupported) {
        throw Exception('File picker not supported on this platform');
      }

      final result = await FilePickerService.pickDocuments(
        allowedExtensions: ['zip'],
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) {
        throw Exception('No file selected');
      }

      final file = File(result.files.first.path!);
      return await importFromZip(file.path);
    } catch (e) {
      throw Exception('Failed to import from file: $e');
    }
  }

  // Helper methods
  // Removed CSV helpers

  // Removed CSV helpers

  String _getTimestamp() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}';
  }

  String _getDateStamp() {
    final now = DateTime.now();
    return '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
  }

  // Generate standardized image file name
  String _generateImageFileName(String orderNumber, String originalFileName) {
    final timestamp = _getTimestamp();
    final extension = originalFileName.split('.').last.toLowerCase();
    return '${orderNumber}_${timestamp}.$extension';
  }

  // Generate standardized thumbnail file name
  String _generateThumbnailFileName(
    String orderNumber,
    String originalFileName,
  ) {
    final timestamp = _getTimestamp();
    return '${orderNumber}_${timestamp}_thumb.jpg';
  }

  String _thumbnailNameFor(dynamic att) {
    // Try to infer thumbnail name from existing thumb path, else synthesize
    if (att.thumbnailPath != null && att.thumbnailPath!.isNotEmpty) {
      return p.basename(att.thumbnailPath!);
    }
    return _generateThumbnailFileName(att.orderId, att.fileName);
  }

  // Portable garment JSON normalizer: ensures types match app expectations
  Map<String, dynamic> _garmentToPortableJson(models.Garment g) {
    Map<String, dynamic> json = g.toJson();
    // Ensure quantity is int
    final q = json['quantity'];
    if (q is double) json['quantity'] = q.toInt();
    
    // For export compatibility, also include the type name for legacy imports
    json['type_name'] = g.type.name;
    json['type_display_name'] = g.type.displayName;
    
    // Measurements are now at order level, not garment level
    return json;
  }

  void _normalizeAttachmentMap(Map<String, dynamic> m) {
    if (m.containsKey('orderId')) m['order_id'] = m['orderId'];
    if (m.containsKey('fileName')) m['file_name'] = m['fileName'];
    if (m.containsKey('filePath')) m['file_path'] = m['filePath'];
    if (m.containsKey('thumbnailPath'))
      m['thumbnail_path'] = m['thumbnailPath'];
    if (m.containsKey('mimeType')) m['mime_type'] = m['mimeType'];
    if (m.containsKey('fileSize')) m['file_size'] = m['fileSize'];
    if (m.containsKey('thumbnailSize'))
      m['thumbnail_size'] = m['thumbnailSize'];
    if (m.containsKey('remoteUrl')) m['remote_url'] = m['remoteUrl'];
    if (m.containsKey('thumbnailRemoteUrl')) {
      m['thumbnail_remote_url'] = m['thumbnailRemoteUrl'];
    }
    if (m.containsKey('createdAt')) m['created_at'] = m['createdAt'];
    if (m.containsKey('syncStatus')) m['sync_status'] = m['syncStatus'];
    if (m.containsKey('errorMessage')) m['error_message'] = m['errorMessage'];
    if (m.containsKey('retryCount')) m['retry_count'] = m['retryCount'];
    m['id'] = (m['id'] as String?) ?? const Uuid().v4();
    final ca = m['created_at'];
    if (ca is int) {
      m['created_at'] = DateTime.fromMillisecondsSinceEpoch(
        ca,
        isUtc: true,
      ).toIso8601String();
    }
  }

  String _sanitizeName(String input) {
    return input.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  }

  // Composite marker parsing removed

  // Simple CSV row splitter that handles basic quoted fields
  // Removed CSV helpers

  // Import attachment with image data
  Future<void> _importAttachmentWithImage(
    String orderId,
    Map<String, dynamic> attachmentData,
  ) async {
    try {
      // Normalize attachment keys
      final Map<String, dynamic> attMap = Map<String, dynamic>.from(
        attachmentData,
      );
      _normalizeAttachmentMap(attMap);
      // Create attachment directory if it doesn't exist
      final appDir = await getApplicationDocumentsDirectory();
      final attachmentsDir = Directory('${appDir.path}/attachments');
      if (!await attachmentsDir.exists()) {
        await attachmentsDir.create(recursive: true);
      }

      final attachment = models.Attachment.fromJson(attMap);
      String? imagePath;
      String? thumbnailPath;

      // Save image data if available
      if (attMap['imageData'] != null) {
        final imageBytes = base64Decode(attMap['imageData'] as String);
        final imageFileName =
            attMap['imageFileName'] as String? ??
            _generateImageFileName(attachment.orderId, attachment.fileName);
        imagePath = '${attachmentsDir.path}/$imageFileName';

        final imageFile = File(imagePath);
        await imageFile.writeAsBytes(imageBytes);
      }

      // Save thumbnail data if available
      if (attMap['thumbnailData'] != null) {
        final thumbnailBytes = base64Decode(attMap['thumbnailData'] as String);
        final thumbnailFileName =
            attMap['thumbnailFileName'] as String? ??
            _generateThumbnailFileName(attachment.orderId, attachment.fileName);
        thumbnailPath = '${attachmentsDir.path}/$thumbnailFileName';

        final thumbnailFile = File(thumbnailPath);
        await thumbnailFile.writeAsBytes(thumbnailBytes);
      }

      // Insert attachment into database
      await _ordersDao.insertAttachment(
        AttachmentsCompanion(
          id: Value(attachment.id),
          orderId: Value(orderId),
          fileName: Value(attachment.fileName),
          filePath: Value(imagePath ?? attachment.filePath),
          thumbnailPath: Value(thumbnailPath),
          mimeType: Value(attachment.mimeType),
          fileSize: Value(attachment.fileSize),
          thumbnailSize: Value(attachment.thumbnailSize),
          createdAt: Value(attachment.createdAt),
          uploaded: const Value(false),
          thumbnailUploaded: const Value(false),
          remoteUrl: Value(attachment.remoteUrl),
          thumbnailRemoteUrl: Value(attachment.thumbnailRemoteUrl),
          syncStatus: const Value('pending'),
          errorMessage: Value(attachment.errorMessage),
          retryCount: Value(attachment.retryCount),
        ),
      );
    } catch (e) {
      throw Exception('Failed to import attachment: $e');
    }
  }

  void _normalizeOrderMap(Map<String, dynamic> raw, String? folderName) {
    // Map camelCase keys to snake_case expected by models.Order.fromJson
    Map<String, dynamic> m = raw;
    // Copy camelCase to snake_case if needed
    if (m.containsKey('orderNumber')) m['order_number'] = m['orderNumber'];
    if (m.containsKey('customerName')) m['customer_name'] = m['customerName'];
    if (m.containsKey('orderReceivedAt'))
      m['order_received_at'] = m['orderReceivedAt'];
    if (m.containsKey('deliveryDate')) m['delivery_date'] = m['deliveryDate'];
    if (m.containsKey('createdAt')) m['created_at'] = m['createdAt'];
    if (m.containsKey('updatedAt')) m['updated_at'] = m['updatedAt'];

    // Coerce epoch millis to ISO-8601 strings if values are ints
    String _coerceTs(dynamic v) {
      if (v is int) {
        // Some dumps use microseconds (very large numbers). Treat >= 1e12 as microseconds.
        if (v >= 1000000000000) {
          final dt = DateTime.fromMicrosecondsSinceEpoch(v, isUtc: true);
          return dt.toIso8601String();
        } else {
          final dt = DateTime.fromMillisecondsSinceEpoch(v, isUtc: true);
          return dt.toIso8601String();
        }
      }
      if (v is String && v.isNotEmpty) return v;
      return DateTime.now().toIso8601String();
    }

    if (m['order_received_at'] != null) {
      m['order_received_at'] = _coerceTs(m['order_received_at']);
    }
    if (m['delivery_date'] != null) {
      m['delivery_date'] = _coerceTs(m['delivery_date']);
    }
    if (m['created_at'] != null) {
      m['created_at'] = _coerceTs(m['created_at']);
    }
    if (m['updated_at'] != null) {
      m['updated_at'] = _coerceTs(m['updated_at']);
    }

    // Default/derive order number if missing
    if ((m['order_number'] as String?) == null ||
        (m['order_number'] as String?)!.isEmpty) {
      if (folderName != null && folderName.isNotEmpty) {
        m['order_number'] = folderName;
      } else if (m['orderNumber'] is String &&
          (m['orderNumber'] as String).isNotEmpty) {
        m['order_number'] = m['orderNumber'];
      } else {
        m['order_number'] =
            'IMPORT-${_getTimestamp()}-${const Uuid().v4().substring(0, 6)}';
      }
    }

    // Fallbacks for required fields
    m['id'] = (m['id'] as String?) ?? const Uuid().v4();
    m['customer_name'] =
        (m['customer_name'] as String?) ??
        (m['customerName'] as String?) ??
        'Unknown';
    m['phone'] = (m['phone'] as String?) ?? '';
    m['status'] = (m['status'] as String?) ?? 'active';
  }
}

class ImportResult {
  final int importedOrders;
  final int skippedOrders;
  final int importedImages;
  final List<String> errors;

  ImportResult({
    required this.importedOrders,
    required this.skippedOrders,
    required this.importedImages,
    required this.errors,
  });

  bool get hasErrors => errors.isNotEmpty;
  bool get hasWarnings => skippedOrders > 0;
}

// Top-level private holder used by export/import service
// Composite info helper removed
