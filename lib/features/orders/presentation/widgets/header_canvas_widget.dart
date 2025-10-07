import 'package:flutter/material.dart';
import '../../../../shared/models/header_template.dart';

class HeaderCanvasWidget extends StatefulWidget {
  final List<HeaderCell> cells;
  final double paperWidthMm;
  final double headerHeightMm;
  final bool showGrid;
  final bool snapToGrid;
  final HeaderCell? selectedCell;
  final Function(HeaderCell) onCellSelected;
  final Function(HeaderCell) onCellUpdated;
  final Function(HeaderCell) onCellDeleted;

  const HeaderCanvasWidget({
    super.key,
    required this.cells,
    required this.paperWidthMm,
    required this.headerHeightMm,
    required this.showGrid,
    required this.snapToGrid,
    required this.selectedCell,
    required this.onCellSelected,
    required this.onCellUpdated,
    required this.onCellDeleted,
  });

  @override
  State<HeaderCanvasWidget> createState() => _HeaderCanvasWidgetState();
}

class _HeaderCanvasWidgetState extends State<HeaderCanvasWidget> {
  static const double _mmToPixelRatio = 3.0;
  static const double _gridSizeMm = 5.0;

  double get _canvasWidthPx => widget.paperWidthMm * _mmToPixelRatio;
  double get _canvasHeightPx => widget.headerHeightMm * _mmToPixelRatio;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _canvasWidthPx,
      height: _canvasHeightPx,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: Colors.grey.shade400, width: 2),
      ),
      child: Stack(
        children: [
          if (widget.showGrid) _buildGrid(),
          ...widget.cells.map((cell) => _buildCell(cell)),
        ],
      ),
    );
  }

  Widget _buildGrid() {
    return CustomPaint(
      size: Size(_canvasWidthPx, _canvasHeightPx),
      painter: GridPainter(
        gridSizePx: _gridSizeMm * _mmToPixelRatio,
        color: Colors.grey.shade300,
      ),
    );
  }

  Widget _buildCell(HeaderCell cell) {
    final isSelected = widget.selectedCell?.id == cell.id;
    final leftPx = cell.x * _mmToPixelRatio;
    final topPx = cell.y * _mmToPixelRatio;
    final widthPx = cell.width * _mmToPixelRatio;
    final heightPx = cell.height * _mmToPixelRatio;

    return Positioned(
      left: leftPx,
      top: topPx,
      width: widthPx,
      height: heightPx,
      child: GestureDetector(
        onTap: () => widget.onCellSelected(cell),
        onPanUpdate: (details) => _handlePan(cell, details),
        child: Container(
          decoration: BoxDecoration(
            color: _getCellColor(cell).withOpacity(0.1),
            border: Border.all(
              color: isSelected ? Colors.blue : _getCellColor(cell),
              width: isSelected ? 2 : 1,
            ),
          ),
          child: Stack(
            children: [
              Center(child: _buildCellContent(cell)),
              if (isSelected) ..._buildResizeHandles(cell),
              if (isSelected)
                Positioned(
                  top: 2,
                  right: 2,
                  child: GestureDetector(
                    onTap: () => widget.onCellDeleted(cell),
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: Colors.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.close,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCellContent(HeaderCell cell) {
    final String displayText;
    final IconData icon;

    switch (cell.type) {
      case HeaderCellType.logo:
        icon = Icons.image;
        displayText = 'Logo';
        break;
      case HeaderCellType.businessField:
        icon = Icons.business;
        displayText = _getBusinessFieldLabel(cell.businessFieldKey);
        break;
      case HeaderCellType.text:
        icon = Icons.text_fields;
        displayText = cell.content ?? 'Text';
        break;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 20, color: _getCellColor(cell)),
        const SizedBox(height: 4),
        Text(
          displayText,
          style: TextStyle(
            fontSize: 10,
            color: _getCellColor(cell),
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }

  List<Widget> _buildResizeHandles(HeaderCell cell) {
    return [
      _buildResizeHandle(cell, Alignment.topLeft),
      _buildResizeHandle(cell, Alignment.topRight),
      _buildResizeHandle(cell, Alignment.bottomLeft),
      _buildResizeHandle(cell, Alignment.bottomRight),
    ];
  }

  Widget _buildResizeHandle(HeaderCell cell, Alignment alignment) {
    return Align(
      alignment: alignment,
      child: GestureDetector(
        onPanUpdate: (details) => _handleResize(cell, details, alignment),
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: Colors.blue,
            border: Border.all(color: Colors.white, width: 1),
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }

  void _handlePan(HeaderCell cell, DragUpdateDetails details) {
    final dxMm = details.delta.dx / _mmToPixelRatio;
    final dyMm = details.delta.dy / _mmToPixelRatio;

    var newX = cell.x + dxMm;
    var newY = cell.y + dyMm;

    if (widget.snapToGrid) {
      newX = (newX / _gridSizeMm).round() * _gridSizeMm;
      newY = (newY / _gridSizeMm).round() * _gridSizeMm;
    }

    newX = newX.clamp(0.0, widget.paperWidthMm - cell.width);
    newY = newY.clamp(0.0, widget.headerHeightMm - cell.height);

    if (newX != cell.x || newY != cell.y) {
      widget.onCellUpdated(
        cell.copyWith(x: newX, y: newY, updatedAt: DateTime.now().toUtc()),
      );
    }
  }

  void _handleResize(
    HeaderCell cell,
    DragUpdateDetails details,
    Alignment alignment,
  ) {
    final dxMm = details.delta.dx / _mmToPixelRatio;
    final dyMm = details.delta.dy / _mmToPixelRatio;

    var newX = cell.x;
    var newY = cell.y;
    var newWidth = cell.width;
    var newHeight = cell.height;

    if (alignment == Alignment.topLeft) {
      newX += dxMm;
      newY += dyMm;
      newWidth -= dxMm;
      newHeight -= dyMm;
    } else if (alignment == Alignment.topRight) {
      newY += dyMm;
      newWidth += dxMm;
      newHeight -= dyMm;
    } else if (alignment == Alignment.bottomLeft) {
      newX += dxMm;
      newWidth -= dxMm;
      newHeight += dyMm;
    } else if (alignment == Alignment.bottomRight) {
      newWidth += dxMm;
      newHeight += dyMm;
    }

    newWidth = newWidth.clamp(10.0, widget.paperWidthMm - newX);
    newHeight = newHeight.clamp(5.0, widget.headerHeightMm - newY);

    if (widget.snapToGrid) {
      newX = (newX / _gridSizeMm).round() * _gridSizeMm;
      newY = (newY / _gridSizeMm).round() * _gridSizeMm;
      newWidth = (newWidth / _gridSizeMm).round() * _gridSizeMm;
      newHeight = (newHeight / _gridSizeMm).round() * _gridSizeMm;
    }

    widget.onCellUpdated(
      cell.copyWith(
        x: newX,
        y: newY,
        width: newWidth,
        height: newHeight,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Color _getCellColor(HeaderCell cell) {
    switch (cell.type) {
      case HeaderCellType.logo:
        return Colors.purple;
      case HeaderCellType.businessField:
        return Colors.blue;
      case HeaderCellType.text:
        return Colors.green;
    }
  }

  String _getBusinessFieldLabel(String? fieldKey) {
    if (fieldKey == null) return 'Field';
    switch (fieldKey) {
      case 'businessName':
        return 'Business Name';
      case 'businessAddress':
        return 'Address';
      case 'businessPhone':
        return 'Phone';
      case 'businessNtn':
        return 'NTN';
      default:
        return fieldKey;
    }
  }
}

class GridPainter extends CustomPainter {
  final double gridSizePx;
  final Color color;

  GridPainter({required this.gridSizePx, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 0.5;

    for (double x = 0; x < size.width; x += gridSizePx) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }

    for (double y = 0; y < size.height; y += gridSizePx) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
