import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../shared/models/header_template.dart';
import '../../../../shared/services/core/settings_service.dart';

class HeaderPreviewWidget extends StatelessWidget {
  final List<HeaderCell> cells;
  final double paperWidthMm;
  final double headerHeightMm;

  const HeaderPreviewWidget({
    super.key,
    required this.cells,
    required this.paperWidthMm,
    required this.headerHeightMm,
  });

  static const double _mmToPixelRatio = 3.0;

  double get _canvasWidthPx => paperWidthMm * _mmToPixelRatio;
  double get _canvasHeightPx => headerHeightMm * _mmToPixelRatio;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        child: Container(
          width: _canvasWidthPx,
          height: _canvasHeightPx,
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: Colors.grey.shade300),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.1),
                blurRadius: 10,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Stack(
            children: cells.map((cell) => _buildCell(cell)).toList(),
          ),
        ),
      ),
    );
  }

  Widget _buildCell(HeaderCell cell) {
    final leftPx = cell.x * _mmToPixelRatio;
    final topPx = cell.y * _mmToPixelRatio;
    final widthPx = cell.width * _mmToPixelRatio;
    final heightPx = cell.height * _mmToPixelRatio;

    return Positioned(
      left: leftPx,
      top: topPx,
      width: widthPx,
      height: heightPx,
      child: Opacity(
        opacity: cell.opacity,
        child: Container(
          padding: EdgeInsets.fromLTRB(
            cell.paddingLeft * _mmToPixelRatio,
            cell.paddingTop * _mmToPixelRatio,
            cell.paddingRight * _mmToPixelRatio,
            cell.paddingBottom * _mmToPixelRatio,
          ),
          decoration: BoxDecoration(
            color: cell.backgroundColor != null
                ? _colorFromHex(cell.backgroundColor!)
                : null,
            border: Border(
              top: cell.borderTop
                  ? BorderSide(
                      color: cell.borderColor != null
                          ? _colorFromHex(cell.borderColor!)
                          : Colors.black,
                      width: cell.borderWidth,
                    )
                  : BorderSide.none,
              right: cell.borderRight
                  ? BorderSide(
                      color: cell.borderColor != null
                          ? _colorFromHex(cell.borderColor!)
                          : Colors.black,
                      width: cell.borderWidth,
                    )
                  : BorderSide.none,
              bottom: cell.borderBottom
                  ? BorderSide(
                      color: cell.borderColor != null
                          ? _colorFromHex(cell.borderColor!)
                          : Colors.black,
                      width: cell.borderWidth,
                    )
                  : BorderSide.none,
              left: cell.borderLeft
                  ? BorderSide(
                      color: cell.borderColor != null
                          ? _colorFromHex(cell.borderColor!)
                          : Colors.black,
                      width: cell.borderWidth,
                    )
                  : BorderSide.none,
            ),
          ),
          child: _buildCellContent(cell),
        ),
      ),
    );
  }

  Widget _buildCellContent(HeaderCell cell) {
    switch (cell.type) {
      case HeaderCellType.logo:
        return _buildLogoContent(cell);
      case HeaderCellType.businessField:
        return _buildBusinessFieldContent(cell);
      case HeaderCellType.text:
        return _buildTextContent(cell);
    }
  }

  Widget _buildLogoContent(HeaderCell cell) {
    final logoPath = SettingsService.businessLogo;
    if (logoPath.isEmpty ||
        (!logoPath.startsWith('http') && !File(logoPath).existsSync())) {
      return Center(
        child: Icon(Icons.image, size: 40, color: Colors.grey.shade400),
      );
    }

    try {
      final ext = logoPath.split('.').last.toLowerCase();
      if (ext == 'svg') {
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image, size: 40, color: Colors.blue.shade400),
              const SizedBox(height: 4),
              Text(
                logoPath.startsWith('http') ? 'Cloud SVG' : 'SVG Logo',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
              ),
            ],
          ),
        );
      } else if (logoPath.startsWith('http')) {
        // For cloud URLs, show a placeholder with cloud indicator
        return Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.cloud, size: 40, color: Colors.blue.shade400),
              const SizedBox(height: 4),
              Text(
                'Cloud Logo',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
              ),
            ],
          ),
        );
      } else {
        return Center(child: Image.file(File(logoPath), fit: BoxFit.contain));
      }
    } catch (e) {
      return Center(
        child: Icon(Icons.broken_image, size: 40, color: Colors.grey.shade400),
      );
    }
  }

  Widget _buildBusinessFieldContent(HeaderCell cell) {
    final value = _getBusinessFieldValue(cell.businessFieldKey);
    return Align(
      alignment: _getAlignment(cell.textAlign),
      child: Text(
        value,
        style: TextStyle(
          fontSize: cell.fontSize,
          fontWeight: cell.bold ? FontWeight.bold : FontWeight.normal,
          fontStyle: cell.italic ? FontStyle.italic : FontStyle.normal,
          color: cell.textColor != null
              ? _colorFromHex(cell.textColor!)
              : Colors.black,
        ),
        textAlign: _getTextAlign(cell.textAlign),
        overflow: TextOverflow.ellipsis,
        maxLines: 3,
      ),
    );
  }

  Widget _buildTextContent(HeaderCell cell) {
    return Align(
      alignment: _getAlignment(cell.textAlign),
      child: Text(
        cell.content ?? '',
        style: TextStyle(
          fontSize: cell.fontSize,
          fontWeight: cell.bold ? FontWeight.bold : FontWeight.normal,
          fontStyle: cell.italic ? FontStyle.italic : FontStyle.normal,
          color: cell.textColor != null
              ? _colorFromHex(cell.textColor!)
              : Colors.black,
        ),
        textAlign: _getTextAlign(cell.textAlign),
        overflow: TextOverflow.ellipsis,
        maxLines: 3,
      ),
    );
  }

  String _getBusinessFieldValue(String? fieldKey) {
    if (fieldKey == null) return '';

    switch (fieldKey) {
      case 'businessName':
        return SettingsService.businessName.isNotEmpty
            ? SettingsService.businessName
            : 'Business Name';
      case 'businessAddress':
        return SettingsService.businessAddress.isNotEmpty
            ? SettingsService.businessAddress
            : 'Business Address';
      case 'businessPhone':
        return SettingsService.businessPhone.isNotEmpty
            ? SettingsService.businessPhone
            : 'Phone Number';
      default:
        return '';
    }
  }

  Color _colorFromHex(String hexString) {
    final hex = hexString.replaceAll('#', '');
    if (hex.length == 6) {
      return Color(int.parse('FF$hex', radix: 16));
    }
    return Colors.black;
  }

  Alignment _getAlignment(String align) {
    switch (align) {
      case 'center':
        return Alignment.center;
      case 'right':
        return Alignment.centerRight;
      case 'left':
      default:
        return Alignment.centerLeft;
    }
  }

  TextAlign _getTextAlign(String align) {
    switch (align) {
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
}
