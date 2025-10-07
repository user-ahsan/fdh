import 'dart:convert';
import 'package:drift/drift.dart';
import '../../../../shared/models/header_template.dart';
import 'app_database.dart';
import 'drift_tables.dart';

part 'header_dao.g.dart';

@DriftAccessor(tables: [HeaderTemplates, HeaderCells])
class HeaderDao extends DatabaseAccessor<AppDatabase> with _$HeaderDaoMixin {
  HeaderDao(AppDatabase db) : super(db);

  Future<List<HeaderTemplate>> getAllTemplates() async {
    final templatesData =
        await (select(headerTemplates)
              ..where((t) => t.deleted.equals(false))
              ..orderBy([
                (t) => OrderingTerm(
                  expression: t.isDefault,
                  mode: OrderingMode.desc,
                ),
                (t) => OrderingTerm(
                  expression: t.createdAt,
                  mode: OrderingMode.desc,
                ),
              ]))
            .get();

    final templates = <HeaderTemplate>[];
    for (final templateData in templatesData) {
      final cells = await _getCellsForTemplate(templateData.id);
      templates.add(_entityToModel(templateData, cells));
    }
    return templates;
  }

  Future<HeaderTemplate?> getTemplateById(String id) async {
    final templateData =
        await (select(headerTemplates)
              ..where((t) => t.id.equals(id) & t.deleted.equals(false)))
            .getSingleOrNull();

    if (templateData == null) return null;

    final cells = await _getCellsForTemplate(id);
    return _entityToModel(templateData, cells);
  }

  Future<HeaderTemplate?> getDefaultTemplate() async {
    final templateData =
        await (select(headerTemplates)
              ..where((t) => t.isDefault.equals(true) & t.deleted.equals(false))
              ..limit(1))
            .getSingleOrNull();

    if (templateData == null) return null;

    final cells = await _getCellsForTemplate(templateData.id);
    return _entityToModel(templateData, cells);
  }

  Future<List<HeaderCell>> _getCellsForTemplate(String templateId) async {
    final cellsData =
        await (select(headerCells)
              ..where((c) => c.templateId.equals(templateId))
              ..orderBy([(c) => OrderingTerm(expression: c.zIndex)]))
            .get();

    return cellsData.map(_cellEntityToModel).toList();
  }

  Future<String> createTemplate(HeaderTemplate template) async {
    await into(headerTemplates).insert(
      HeaderTemplatesCompanion(
        id: Value(template.id),
        name: Value(template.name),
        isDefault: Value(template.isDefault),
        heightMm: Value(template.heightMm),
        createdAt: Value(template.createdAt),
        updatedAt: Value(template.updatedAt),
        syncStatus: Value(template.syncStatus),
        remoteId: Value(template.remoteId),
        deleted: Value(template.deleted),
      ),
    );

    for (final cell in template.cells) {
      await _insertCell(cell);
    }

    return template.id;
  }

  Future<void> updateTemplate(HeaderTemplate template) async {
    await (update(
      headerTemplates,
    )..where((t) => t.id.equals(template.id))).write(
      HeaderTemplatesCompanion(
        name: Value(template.name),
        isDefault: Value(template.isDefault),
        heightMm: Value(template.heightMm),
        updatedAt: Value(DateTime.now().toUtc()),
        syncStatus: Value('pending'),
      ),
    );

    await (delete(
      headerCells,
    )..where((c) => c.templateId.equals(template.id))).go();

    for (final cell in template.cells) {
      await _insertCell(cell);
    }
  }

  Future<void> deleteTemplate(String id) async {
    await (update(headerTemplates)..where((t) => t.id.equals(id))).write(
      HeaderTemplatesCompanion(
        deleted: const Value(true),
        updatedAt: Value(DateTime.now().toUtc()),
        syncStatus: const Value('pending'),
      ),
    );
  }

  Future<void> setDefaultTemplate(String id) async {
    await transaction(() async {
      await (update(
        headerTemplates,
      )..where((t) => t.isDefault.equals(true))).write(
        HeaderTemplatesCompanion(
          isDefault: const Value(false),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );

      await (update(headerTemplates)..where((t) => t.id.equals(id))).write(
        HeaderTemplatesCompanion(
          isDefault: const Value(true),
          updatedAt: Value(DateTime.now().toUtc()),
        ),
      );
    });
  }

  Future<void> _insertCell(HeaderCell cell) async {
    await into(headerCells).insert(
      HeaderCellsCompanion(
        id: Value(cell.id),
        templateId: Value(cell.templateId),
        type: Value(cell.type.name),
        x: Value(cell.x),
        y: Value(cell.y),
        width: Value(cell.width),
        height: Value(cell.height),
        content: Value(cell.content),
        businessFieldKey: Value(cell.businessFieldKey),
        textAlign: Value(cell.textAlign),
        fontSize: Value(cell.fontSize),
        bold: Value(cell.bold),
        italic: Value(cell.italic),
        backgroundColor: Value(cell.backgroundColor),
        textColor: Value(cell.textColor),
        borderColor: Value(cell.borderColor),
        borderWidth: Value(cell.borderWidth),
        borderTop: Value(cell.borderTop),
        borderRight: Value(cell.borderRight),
        borderBottom: Value(cell.borderBottom),
        borderLeft: Value(cell.borderLeft),
        paddingTop: Value(cell.paddingTop),
        paddingRight: Value(cell.paddingRight),
        paddingBottom: Value(cell.paddingBottom),
        paddingLeft: Value(cell.paddingLeft),
        opacity: Value(cell.opacity),
        zIndex: Value(cell.zIndex),
        visibilityCondition: Value(
          cell.visibilityCondition != null
              ? jsonEncode(cell.visibilityCondition!.toJson())
              : null,
        ),
        createdAt: Value(cell.createdAt),
        updatedAt: Value(cell.updatedAt),
      ),
    );
  }

  HeaderTemplate _entityToModel(
    HeaderTemplateEntity entity,
    List<HeaderCell> cells,
  ) {
    return HeaderTemplate(
      id: entity.id,
      name: entity.name,
      isDefault: entity.isDefault,
      cells: cells,
      heightMm: entity.heightMm,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
      syncStatus: entity.syncStatus,
      remoteId: entity.remoteId,
      deleted: entity.deleted,
    );
  }

  HeaderCell _cellEntityToModel(HeaderCellEntity entity) {
    return HeaderCell(
      id: entity.id,
      templateId: entity.templateId,
      type: HeaderCellType.values.firstWhere(
        (e) => e.name == entity.type,
        orElse: () => HeaderCellType.text,
      ),
      x: entity.x,
      y: entity.y,
      width: entity.width,
      height: entity.height,
      content: entity.content,
      businessFieldKey: entity.businessFieldKey,
      textAlign: entity.textAlign,
      fontSize: entity.fontSize,
      bold: entity.bold,
      italic: entity.italic,
      backgroundColor: entity.backgroundColor,
      textColor: entity.textColor,
      borderColor: entity.borderColor,
      borderWidth: entity.borderWidth,
      borderTop: entity.borderTop,
      borderRight: entity.borderRight,
      borderBottom: entity.borderBottom,
      borderLeft: entity.borderLeft,
      paddingTop: entity.paddingTop,
      paddingRight: entity.paddingRight,
      paddingBottom: entity.paddingBottom,
      paddingLeft: entity.paddingLeft,
      opacity: entity.opacity,
      zIndex: entity.zIndex,
      visibilityCondition: entity.visibilityCondition != null
          ? VisibilityCondition.fromJson(
              jsonDecode(entity.visibilityCondition!) as Map<String, dynamic>,
            )
          : null,
      createdAt: entity.createdAt,
      updatedAt: entity.updatedAt,
    );
  }

  Stream<List<HeaderTemplate>> watchAllTemplates() {
    return (select(headerTemplates)
          ..where((t) => t.deleted.equals(false))
          ..orderBy([
            (t) =>
                OrderingTerm(expression: t.isDefault, mode: OrderingMode.desc),
            (t) =>
                OrderingTerm(expression: t.createdAt, mode: OrderingMode.desc),
          ]))
        .watch()
        .asyncMap((templatesData) async {
          final templates = <HeaderTemplate>[];
          for (final templateData in templatesData) {
            final cells = await _getCellsForTemplate(templateData.id);
            templates.add(_entityToModel(templateData, cells));
          }
          return templates;
        });
  }

  Future<void> updateSyncStatus(
    String id,
    String status,
    String? remoteId,
  ) async {
    await (update(headerTemplates)..where((t) => t.id.equals(id))).write(
      HeaderTemplatesCompanion(
        syncStatus: Value(status),
        remoteId: Value(remoteId),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  Future<List<HeaderTemplate>> getPendingSyncTemplates() async {
    final templatesData =
        await (select(headerTemplates)..where(
              (t) => t.syncStatus.equals('pending') & t.deleted.equals(false),
            ))
            .get();

    final templates = <HeaderTemplate>[];
    for (final templateData in templatesData) {
      final cells = await _getCellsForTemplate(templateData.id);
      templates.add(_entityToModel(templateData, cells));
    }
    return templates;
  }
}
