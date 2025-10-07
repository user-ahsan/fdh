import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/header_template.dart';
import '../../../features/orders/data/db/app_database.dart';
import '../core/error_handling_service.dart';

class HeaderService {
  static final HeaderService _instance = HeaderService._internal();
  factory HeaderService() => _instance;
  HeaderService._internal();

  static const _uuid = Uuid();
  static SupabaseClient get _supabase => Supabase.instance.client;

  Future<List<HeaderTemplate>> getAllTemplates() async {
    try {
      final db = AppDatabase.instance;
      return await db.headerDao.getAllTemplates();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get header templates: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.getAllTemplates',
      );
      return [];
    }
  }

  Future<HeaderTemplate?> getDefaultTemplate() async {
    try {
      final db = AppDatabase.instance;
      return await db.headerDao.getDefaultTemplate();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get default header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.getDefaultTemplate',
      );
      return null;
    }
  }

  Future<HeaderTemplate?> getTemplateById(String id) async {
    try {
      final db = AppDatabase.instance;
      return await db.headerDao.getTemplateById(id);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to get header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.getTemplateById',
      );
      return null;
    }
  }

  Future<String> createTemplate({
    required String name,
    required List<HeaderCell> cells,
    double heightMm = 50.0,
    bool isDefault = false,
  }) async {
    final now = DateTime.now().toUtc();
    final template = HeaderTemplate(
      id: _uuid.v4(),
      name: name,
      isDefault: isDefault,
      cells: cells,
      heightMm: heightMm,
      createdAt: now,
      updatedAt: now,
    );

    try {
      final db = AppDatabase.instance;
      await db.headerDao.createTemplate(template);

      syncToSupabase(template.id);

      return template.id;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to create header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.createTemplate',
      );
      rethrow;
    }
  }

  Future<void> updateTemplate(HeaderTemplate template) async {
    try {
      final updatedTemplate = template.copyWith(
        updatedAt: DateTime.now().toUtc(),
        syncStatus: 'pending',
      );

      final db = AppDatabase.instance;
      await db.headerDao.updateTemplate(updatedTemplate);

      syncToSupabase(template.id);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to update header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.updateTemplate',
      );
      rethrow;
    }
  }

  Future<void> deleteTemplate(String id) async {
    try {
      final db = AppDatabase.instance;
      await db.headerDao.deleteTemplate(id);

      syncToSupabase(id);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to delete header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.deleteTemplate',
      );
      rethrow;
    }
  }

  Future<void> setDefaultTemplate(String id) async {
    try {
      final db = AppDatabase.instance;
      await db.headerDao.setDefaultTemplate(id);

      syncAllToSupabase();
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to set default header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.setDefaultTemplate',
      );
      rethrow;
    }
  }

  Future<HeaderTemplate> duplicateTemplate(
    String sourceId,
    String newName,
  ) async {
    try {
      final source = await getTemplateById(sourceId);
      if (source == null) {
        throw Exception('Source template not found');
      }

      final now = DateTime.now().toUtc();
      final newId = _uuid.v4();
      final newCells = source.cells
          .map(
            (cell) => cell.copyWith(
              id: _uuid.v4(),
              templateId: newId,
              createdAt: now,
              updatedAt: now,
            ),
          )
          .toList();

      final newTemplate = source.copyWith(
        id: newId,
        name: newName,
        isDefault: false,
        cells: newCells,
        createdAt: now,
        updatedAt: now,
        syncStatus: 'pending',
        remoteId: null,
      );

      final db = AppDatabase.instance;
      await db.headerDao.createTemplate(newTemplate);

      syncToSupabase(newId);

      return newTemplate;
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to duplicate header template: $e',
        exception: e,
        type: ErrorType.database,
        context: 'HeaderService.duplicateTemplate',
      );
      rethrow;
    }
  }

  Stream<List<HeaderTemplate>> watchAllTemplates() {
    final db = AppDatabase.instance;
    return db.headerDao.watchAllTemplates();
  }

  Future<void> syncToSupabase(String templateId) async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final template = await getTemplateById(templateId);
      if (template == null || template.deleted) {
        if (template?.remoteId != null) {
          await _supabase
              .from('header_templates')
              .delete()
              .eq('id', template!.remoteId!);
        }
        return;
      }

      final templateData = {
        'owner': user.id,
        'name': template.name,
        'is_default': template.isDefault,
        'height_mm': template.heightMm,
        'created_at': template.createdAt.toIso8601String(),
        'updated_at': template.updatedAt.toIso8601String(),
      };

      final remoteTemplate = await _supabase
          .from('header_templates')
          .upsert({
            ...templateData,
            if (template.remoteId != null) 'id': template.remoteId,
          }, onConflict: 'id')
          .select()
          .single();

      final remoteId = remoteTemplate['id'] as String;

      await _supabase.from('header_cells').delete().eq('template_id', remoteId);

      for (final cell in template.cells) {
        await _supabase.from('header_cells').insert({
          'template_id': remoteId,
          'type': cell.type.name,
          'x': cell.x,
          'y': cell.y,
          'width': cell.width,
          'height': cell.height,
          'content': cell.content,
          'business_field_key': cell.businessFieldKey,
          'text_align': cell.textAlign,
          'font_size': cell.fontSize,
          'bold': cell.bold,
          'italic': cell.italic,
          'background_color': cell.backgroundColor,
          'text_color': cell.textColor,
          'border_color': cell.borderColor,
          'border_width': cell.borderWidth,
          'border_top': cell.borderTop,
          'border_right': cell.borderRight,
          'border_bottom': cell.borderBottom,
          'border_left': cell.borderLeft,
          'padding_top': cell.paddingTop,
          'padding_right': cell.paddingRight,
          'padding_bottom': cell.paddingBottom,
          'padding_left': cell.paddingLeft,
          'opacity': cell.opacity,
          'z_index': cell.zIndex,
          'visibility_condition': cell.visibilityCondition?.toJson(),
          'created_at': cell.createdAt.toIso8601String(),
          'updated_at': cell.updatedAt.toIso8601String(),
        });
      }

      final db = AppDatabase.instance;
      await db.headerDao.updateSyncStatus(templateId, 'synced', remoteId);
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to sync header template to Supabase: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'HeaderService.syncToSupabase',
      );
    }
  }

  Future<void> syncAllToSupabase() async {
    try {
      final db = AppDatabase.instance;
      final templates = await db.headerDao.getPendingSyncTemplates();

      for (final template in templates) {
        await syncToSupabase(template.id);
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to sync all header templates: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'HeaderService.syncAllToSupabase',
      );
    }
  }

  Future<void> pullFromSupabase() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final remoteTemplates = await _supabase
          .from('header_templates')
          .select('*, header_cells(*)')
          .eq('owner', user.id)
          .order('created_at', ascending: false);

      final db = AppDatabase.instance;

      for (final remoteData in remoteTemplates as List) {
        final remoteId = remoteData['id'] as String;
        final cellsData = remoteData['header_cells'] as List<dynamic>;

        final cells = cellsData.map((cellData) {
          return HeaderCell(
            id: _uuid.v4(),
            templateId: remoteId,
            type: HeaderCellType.values.firstWhere(
              (e) => e.name == cellData['type'],
              orElse: () => HeaderCellType.text,
            ),
            x: (cellData['x'] as num).toDouble(),
            y: (cellData['y'] as num).toDouble(),
            width: (cellData['width'] as num).toDouble(),
            height: (cellData['height'] as num).toDouble(),
            content: cellData['content'] as String?,
            businessFieldKey: cellData['business_field_key'] as String?,
            textAlign: cellData['text_align'] as String? ?? 'left',
            fontSize: (cellData['font_size'] as num?)?.toDouble() ?? 14.0,
            bold: cellData['bold'] as bool? ?? false,
            italic: cellData['italic'] as bool? ?? false,
            backgroundColor: cellData['background_color'] as String?,
            textColor: cellData['text_color'] as String?,
            borderColor: cellData['border_color'] as String?,
            borderWidth: (cellData['border_width'] as num?)?.toDouble() ?? 0.0,
            borderTop: cellData['border_top'] as bool? ?? false,
            borderRight: cellData['border_right'] as bool? ?? false,
            borderBottom: cellData['border_bottom'] as bool? ?? false,
            borderLeft: cellData['border_left'] as bool? ?? false,
            paddingTop: (cellData['padding_top'] as num?)?.toDouble() ?? 2.0,
            paddingRight:
                (cellData['padding_right'] as num?)?.toDouble() ?? 4.0,
            paddingBottom:
                (cellData['padding_bottom'] as num?)?.toDouble() ?? 2.0,
            paddingLeft: (cellData['padding_left'] as num?)?.toDouble() ?? 4.0,
            opacity: (cellData['opacity'] as num?)?.toDouble() ?? 1.0,
            zIndex: cellData['z_index'] as int? ?? 0,
            visibilityCondition: cellData['visibility_condition'] != null
                ? VisibilityCondition.fromJson(
                    cellData['visibility_condition'] as Map<String, dynamic>,
                  )
                : null,
            createdAt: DateTime.parse(cellData['created_at'] as String),
            updatedAt: DateTime.parse(cellData['updated_at'] as String),
          );
        }).toList();

        final template = HeaderTemplate(
          id: _uuid.v4(),
          name: remoteData['name'] as String,
          isDefault: remoteData['is_default'] as bool? ?? false,
          cells: cells,
          heightMm: (remoteData['height_mm'] as num?)?.toDouble() ?? 50.0,
          createdAt: DateTime.parse(remoteData['created_at'] as String),
          updatedAt: DateTime.parse(remoteData['updated_at'] as String),
          syncStatus: 'synced',
          remoteId: remoteId,
        );

        final existing = await db.headerDao.getTemplateById(template.id);
        if (existing == null) {
          await db.headerDao.createTemplate(template);
        }
      }
    } catch (e) {
      ErrorHandlingService.handleError(
        'Failed to pull header templates from Supabase: $e',
        exception: e,
        type: ErrorType.sync,
        context: 'HeaderService.pullFromSupabase',
      );
    }
  }

  Future<HeaderTemplate> createDefaultTemplate() async {
    final now = DateTime.now().toUtc();
    final templateId = _uuid.v4();

    final cells = [
      HeaderCell(
        id: _uuid.v4(),
        templateId: templateId,
        type: HeaderCellType.logo,
        x: 10.0,
        y: 10.0,
        width: 30.0,
        height: 30.0,
        createdAt: now,
        updatedAt: now,
      ),
      HeaderCell(
        id: _uuid.v4(),
        templateId: templateId,
        type: HeaderCellType.businessField,
        x: 50.0,
        y: 10.0,
        width: 140.0,
        height: 10.0,
        businessFieldKey: 'businessName',
        textAlign: 'center',
        fontSize: 20.0,
        bold: true,
        createdAt: now,
        updatedAt: now,
      ),
      HeaderCell(
        id: _uuid.v4(),
        templateId: templateId,
        type: HeaderCellType.businessField,
        x: 50.0,
        y: 22.0,
        width: 140.0,
        height: 8.0,
        businessFieldKey: 'businessAddress',
        textAlign: 'center',
        fontSize: 12.0,
        createdAt: now,
        updatedAt: now,
      ),
      HeaderCell(
        id: _uuid.v4(),
        templateId: templateId,
        type: HeaderCellType.businessField,
        x: 50.0,
        y: 32.0,
        width: 140.0,
        height: 8.0,
        businessFieldKey: 'businessPhone',
        textAlign: 'center',
        fontSize: 12.0,
        createdAt: now,
        updatedAt: now,
      ),
    ];

    final template = HeaderTemplate(
      id: templateId,
      name: 'Default Template',
      isDefault: true,
      cells: cells,
      heightMm: 50.0,
      createdAt: now,
      updatedAt: now,
    );

    final db = AppDatabase.instance;
    await db.headerDao.createTemplate(template);

    syncToSupabase(templateId);

    return template;
  }
}
