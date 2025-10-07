import 'package:flutter/material.dart';

enum HeaderCellType { text, businessField, logo }

class HeaderTemplate {
  final String id;
  final String name;
  final bool isDefault;
  final List<HeaderCell> cells;
  final double heightMm;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String syncStatus;
  final String? remoteId;
  final bool deleted;

  const HeaderTemplate({
    required this.id,
    required this.name,
    required this.isDefault,
    required this.cells,
    required this.heightMm,
    required this.createdAt,
    required this.updatedAt,
    this.syncStatus = 'pending',
    this.remoteId,
    this.deleted = false,
  });

  HeaderTemplate copyWith({
    String? id,
    String? name,
    bool? isDefault,
    List<HeaderCell>? cells,
    double? heightMm,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? syncStatus,
    String? remoteId,
    bool? deleted,
  }) {
    return HeaderTemplate(
      id: id ?? this.id,
      name: name ?? this.name,
      isDefault: isDefault ?? this.isDefault,
      cells: cells ?? this.cells,
      heightMm: heightMm ?? this.heightMm,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      syncStatus: syncStatus ?? this.syncStatus,
      remoteId: remoteId ?? this.remoteId,
      deleted: deleted ?? this.deleted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'is_default': isDefault,
      'cells': cells.map((c) => c.toJson()).toList(),
      'height_mm': heightMm,
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      'sync_status': syncStatus,
      'remote_id': remoteId,
      'deleted': deleted,
    };
  }

  factory HeaderTemplate.fromJson(Map<String, dynamic> json) {
    return HeaderTemplate(
      id: json['id'] as String,
      name: json['name'] as String,
      isDefault: json['is_default'] as bool? ?? false,
      cells:
          (json['cells'] as List<dynamic>?)
              ?.map((c) => HeaderCell.fromJson(c as Map<String, dynamic>))
              .toList() ??
          [],
      heightMm: (json['height_mm'] as num?)?.toDouble() ?? 50.0,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
      syncStatus: json['sync_status'] as String? ?? 'pending',
      remoteId: json['remote_id'] as String?,
      deleted: json['deleted'] as bool? ?? false,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HeaderTemplate && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class HeaderCell {
  final String id;
  final String templateId;
  final HeaderCellType type;
  final double x;
  final double y;
  final double width;
  final double height;
  final String? content;
  final String? businessFieldKey;
  final String textAlign;
  final double fontSize;
  final bool bold;
  final bool italic;
  final String? backgroundColor;
  final String? textColor;
  final String? borderColor;
  final double borderWidth;
  final bool borderTop;
  final bool borderRight;
  final bool borderBottom;
  final bool borderLeft;
  final double paddingTop;
  final double paddingRight;
  final double paddingBottom;
  final double paddingLeft;
  final double opacity;
  final int zIndex;
  final VisibilityCondition? visibilityCondition;
  final DateTime createdAt;
  final DateTime updatedAt;

  const HeaderCell({
    required this.id,
    required this.templateId,
    required this.type,
    required this.x,
    required this.y,
    required this.width,
    required this.height,
    this.content,
    this.businessFieldKey,
    this.textAlign = 'left',
    this.fontSize = 14.0,
    this.bold = false,
    this.italic = false,
    this.backgroundColor,
    this.textColor,
    this.borderColor,
    this.borderWidth = 0.0,
    this.borderTop = false,
    this.borderRight = false,
    this.borderBottom = false,
    this.borderLeft = false,
    this.paddingTop = 2.0,
    this.paddingRight = 4.0,
    this.paddingBottom = 2.0,
    this.paddingLeft = 4.0,
    this.opacity = 1.0,
    this.zIndex = 0,
    this.visibilityCondition,
    required this.createdAt,
    required this.updatedAt,
  });

  HeaderCell copyWith({
    String? id,
    String? templateId,
    HeaderCellType? type,
    double? x,
    double? y,
    double? width,
    double? height,
    String? content,
    String? businessFieldKey,
    String? textAlign,
    double? fontSize,
    bool? bold,
    bool? italic,
    String? backgroundColor,
    String? textColor,
    String? borderColor,
    double? borderWidth,
    bool? borderTop,
    bool? borderRight,
    bool? borderBottom,
    bool? borderLeft,
    double? paddingTop,
    double? paddingRight,
    double? paddingBottom,
    double? paddingLeft,
    double? opacity,
    int? zIndex,
    VisibilityCondition? visibilityCondition,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return HeaderCell(
      id: id ?? this.id,
      templateId: templateId ?? this.templateId,
      type: type ?? this.type,
      x: x ?? this.x,
      y: y ?? this.y,
      width: width ?? this.width,
      height: height ?? this.height,
      content: content ?? this.content,
      businessFieldKey: businessFieldKey ?? this.businessFieldKey,
      textAlign: textAlign ?? this.textAlign,
      fontSize: fontSize ?? this.fontSize,
      bold: bold ?? this.bold,
      italic: italic ?? this.italic,
      backgroundColor: backgroundColor ?? this.backgroundColor,
      textColor: textColor ?? this.textColor,
      borderColor: borderColor ?? this.borderColor,
      borderWidth: borderWidth ?? this.borderWidth,
      borderTop: borderTop ?? this.borderTop,
      borderRight: borderRight ?? this.borderRight,
      borderBottom: borderBottom ?? this.borderBottom,
      borderLeft: borderLeft ?? this.borderLeft,
      paddingTop: paddingTop ?? this.paddingTop,
      paddingRight: paddingRight ?? this.paddingRight,
      paddingBottom: paddingBottom ?? this.paddingBottom,
      paddingLeft: paddingLeft ?? this.paddingLeft,
      opacity: opacity ?? this.opacity,
      zIndex: zIndex ?? this.zIndex,
      visibilityCondition: visibilityCondition ?? this.visibilityCondition,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  TextAlign get textAlignEnum {
    switch (textAlign) {
      case 'center':
        return TextAlign.center;
      case 'right':
        return TextAlign.right;
      case 'justify':
        return TextAlign.justify;
      case 'left':
      default:
        return TextAlign.left;
    }
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'template_id': templateId,
      'type': type.name,
      'x': x,
      'y': y,
      'width': width,
      'height': height,
      'content': content,
      'business_field_key': businessFieldKey,
      'text_align': textAlign,
      'font_size': fontSize,
      'bold': bold,
      'italic': italic,
      'background_color': backgroundColor,
      'text_color': textColor,
      'border_color': borderColor,
      'border_width': borderWidth,
      'border_top': borderTop,
      'border_right': borderRight,
      'border_bottom': borderBottom,
      'border_left': borderLeft,
      'padding_top': paddingTop,
      'padding_right': paddingRight,
      'padding_bottom': paddingBottom,
      'padding_left': paddingLeft,
      'opacity': opacity,
      'z_index': zIndex,
      'visibility_condition': visibilityCondition?.toJson(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory HeaderCell.fromJson(Map<String, dynamic> json) {
    return HeaderCell(
      id: json['id'] as String,
      templateId: json['template_id'] as String,
      type: HeaderCellType.values.firstWhere(
        (e) => e.name == json['type'],
        orElse: () => HeaderCellType.text,
      ),
      x: (json['x'] as num).toDouble(),
      y: (json['y'] as num).toDouble(),
      width: (json['width'] as num).toDouble(),
      height: (json['height'] as num).toDouble(),
      content: json['content'] as String?,
      businessFieldKey: json['business_field_key'] as String?,
      textAlign: json['text_align'] as String? ?? 'left',
      fontSize: (json['font_size'] as num?)?.toDouble() ?? 14.0,
      bold: json['bold'] as bool? ?? false,
      italic: json['italic'] as bool? ?? false,
      backgroundColor: json['background_color'] as String?,
      textColor: json['text_color'] as String?,
      borderColor: json['border_color'] as String?,
      borderWidth: (json['border_width'] as num?)?.toDouble() ?? 0.0,
      borderTop: json['border_top'] as bool? ?? false,
      borderRight: json['border_right'] as bool? ?? false,
      borderBottom: json['border_bottom'] as bool? ?? false,
      borderLeft: json['border_left'] as bool? ?? false,
      paddingTop: (json['padding_top'] as num?)?.toDouble() ?? 2.0,
      paddingRight: (json['padding_right'] as num?)?.toDouble() ?? 4.0,
      paddingBottom: (json['padding_bottom'] as num?)?.toDouble() ?? 2.0,
      paddingLeft: (json['padding_left'] as num?)?.toDouble() ?? 4.0,
      opacity: (json['opacity'] as num?)?.toDouble() ?? 1.0,
      zIndex: json['z_index'] as int? ?? 0,
      visibilityCondition: json['visibility_condition'] != null
          ? VisibilityCondition.fromJson(
              json['visibility_condition'] as Map<String, dynamic>,
            )
          : null,
      createdAt: DateTime.parse(json['created_at'] as String),
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is HeaderCell && other.id == id;
  }

  @override
  int get hashCode => id.hashCode;
}

class VisibilityCondition {
  final String type;
  final String operator;
  final String? value;

  const VisibilityCondition({
    required this.type,
    required this.operator,
    this.value,
  });

  Map<String, dynamic> toJson() {
    return {'type': type, 'operator': operator, 'value': value};
  }

  factory VisibilityCondition.fromJson(Map<String, dynamic> json) {
    return VisibilityCondition(
      type: json['type'] as String,
      operator: json['operator'] as String,
      value: json['value'] as String?,
    );
  }
}
