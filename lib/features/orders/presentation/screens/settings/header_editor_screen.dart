import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../../../../../shared/models/header_template.dart';
import '../../../../../shared/providers/header_providers.dart';
import '../../widgets/header_canvas_widget.dart';
import '../../widgets/header_preview_widget.dart';

const _uuid = Uuid();

enum PaperSize { a4, a5, thermal80mm, custom }

extension PaperSizeExtension on PaperSize {
  String get name {
    switch (this) {
      case PaperSize.a4:
        return 'A4 (210×297mm)';
      case PaperSize.a5:
        return 'A5 (148×210mm)';
      case PaperSize.thermal80mm:
        return 'Thermal (80mm)';
      case PaperSize.custom:
        return 'Custom';
    }
  }

  double get widthMm {
    switch (this) {
      case PaperSize.a4:
        return 210.0;
      case PaperSize.a5:
        return 148.0;
      case PaperSize.thermal80mm:
        return 80.0;
      case PaperSize.custom:
        return 210.0;
    }
  }
}

class HeaderEditorScreen extends ConsumerStatefulWidget {
  final HeaderTemplate? template;

  const HeaderEditorScreen({super.key, this.template});

  @override
  ConsumerState<HeaderEditorScreen> createState() => _HeaderEditorScreenState();
}

class _HeaderEditorScreenState extends ConsumerState<HeaderEditorScreen> {
  late String _templateId;
  late String _templateName;
  late List<HeaderCell> _cells;
  late double _headerHeightMm;
  late PaperSize _selectedPaperSize;
  HeaderCell? _selectedCell;
  double _zoom = 1.0;
  bool _showGrid = true;
  bool _snapToGrid = true;
  bool _showPreview = true;
  final _nameController = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (widget.template != null) {
      _templateId = widget.template!.id;
      _templateName = widget.template!.name;
      _cells = List.from(widget.template!.cells);
      _headerHeightMm = widget.template!.heightMm;
    } else {
      _templateId = _uuid.v4();
      _templateName = 'New Template';
      _cells = [];
      _headerHeightMm = 50.0;
    }
    _selectedPaperSize = PaperSize.a4;
    _nameController.text = _templateName;
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width > 900;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.template != null ? 'Edit Header' : 'New Header'),
        actions: [
          if (isDesktop) ..._buildDesktopActions(),
          if (!isDesktop)
            IconButton(
              icon: const Icon(Icons.save),
              onPressed: _saveTemplate,
              tooltip: 'Save',
            ),
        ],
      ),
      body: isDesktop ? _buildDesktopLayout() : _buildMobileLayout(),
    );
  }

  List<Widget> _buildDesktopActions() {
    return [
      IconButton(
        icon: Icon(_showPreview ? Icons.visibility : Icons.visibility_off),
        onPressed: () => setState(() => _showPreview = !_showPreview),
        tooltip: _showPreview ? 'Hide Preview' : 'Show Preview',
      ),
      const SizedBox(width: 8),
      ElevatedButton.icon(
        onPressed: _saveTemplate,
        icon: const Icon(Icons.save),
        label: const Text('Save'),
      ),
      const SizedBox(width: 16),
    ];
  }

  Widget _buildDesktopLayout() {
    return Column(
      children: [
        _buildToolbar(),
        const Divider(height: 1),
        Expanded(
          child: Row(
            children: [
              Expanded(flex: _showPreview ? 1 : 2, child: _buildCanvasArea()),
              if (_showPreview) ...[
                const VerticalDivider(width: 1),
                Expanded(child: _buildPreviewArea()),
              ],
            ],
          ),
        ),
        const Divider(height: 1),
        _buildPropertiesPanel(),
      ],
    );
  }

  Widget _buildMobileLayout() {
    return Column(
      children: [
        _buildToolbar(),
        const Divider(height: 1),
        Expanded(
          child: _showPreview
              ? Column(
                  children: [
                    Expanded(child: _buildCanvasArea()),
                    const Divider(height: 1),
                    Expanded(child: _buildPreviewArea()),
                  ],
                )
              : _buildCanvasArea(),
        ),
        if (_selectedCell != null) ...[
          const Divider(height: 1),
          _buildPropertiesPanel(),
        ],
      ],
    );
  }

  Widget _buildToolbar() {
    return Container(
      padding: const EdgeInsets.all(8),
      color: Theme.of(context).colorScheme.surfaceVariant,
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: () => _addCell(HeaderCellType.text),
            icon: const Icon(Icons.text_fields, size: 18),
            label: const Text('Text'),
          ),
          OutlinedButton.icon(
            onPressed: () => _addCell(HeaderCellType.businessField),
            icon: const Icon(Icons.business, size: 18),
            label: const Text('Field'),
          ),
          OutlinedButton.icon(
            onPressed: () => _addCell(HeaderCellType.logo),
            icon: const Icon(Icons.image, size: 18),
            label: const Text('Logo'),
          ),
          const VerticalDivider(),
          DropdownButton<PaperSize>(
            value: _selectedPaperSize,
            items: PaperSize.values
                .map(
                  (size) =>
                      DropdownMenuItem(value: size, child: Text(size.name)),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _selectedPaperSize = value);
              }
            },
          ),
          const VerticalDivider(),
          IconButton(
            icon: Icon(_showGrid ? Icons.grid_on : Icons.grid_off),
            onPressed: () => setState(() => _showGrid = !_showGrid),
            tooltip: 'Toggle Grid',
          ),
          IconButton(
            icon: Icon(_snapToGrid ? Icons.grid_4x4 : Icons.grid_3x3),
            onPressed: () => setState(() => _snapToGrid = !_snapToGrid),
            tooltip: 'Snap to Grid',
          ),
          const VerticalDivider(),
          Text('${(_zoom * 100).toInt()}%'),
          IconButton(
            icon: const Icon(Icons.zoom_out),
            onPressed: _zoom > 0.5 ? () => setState(() => _zoom -= 0.1) : null,
          ),
          IconButton(
            icon: const Icon(Icons.zoom_in),
            onPressed: _zoom < 2.0 ? () => setState(() => _zoom += 0.1) : null,
          ),
        ],
      ),
    );
  }

  Widget _buildCanvasArea() {
    return Container(
      color: Colors.grey.shade200,
      child: Center(
        child: SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Transform.scale(
              scale: _zoom,
              child: HeaderCanvasWidget(
                cells: _cells,
                paperWidthMm: _selectedPaperSize.widthMm,
                headerHeightMm: _headerHeightMm,
                showGrid: _showGrid,
                snapToGrid: _snapToGrid,
                selectedCell: _selectedCell,
                onCellSelected: (cell) => setState(() => _selectedCell = cell),
                onCellUpdated: (cell) {
                  setState(() {
                    final index = _cells.indexWhere((c) => c.id == cell.id);
                    if (index >= 0) {
                      _cells[index] = cell;
                    }
                  });
                },
                onCellDeleted: (cell) {
                  setState(() {
                    _cells.removeWhere((c) => c.id == cell.id);
                    if (_selectedCell?.id == cell.id) {
                      _selectedCell = null;
                    }
                  });
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreviewArea() {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Preview', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          Expanded(
            child: HeaderPreviewWidget(
              cells: _cells,
              paperWidthMm: _selectedPaperSize.widthMm,
              headerHeightMm: _headerHeightMm,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertiesPanel() {
    if (_selectedCell == null) {
      return Container(
        padding: const EdgeInsets.all(16),
        child: const Text(
          'Select a cell to edit its properties',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      constraints: const BoxConstraints(maxHeight: 250),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Cell Properties',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _buildTextField(
                    'X (mm)',
                    _selectedCell!.x.toStringAsFixed(1),
                    (value) {
                      final x = double.tryParse(value);
                      if (x != null) {
                        _updateSelectedCell(_selectedCell!.copyWith(x: x));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTextField(
                    'Y (mm)',
                    _selectedCell!.y.toStringAsFixed(1),
                    (value) {
                      final y = double.tryParse(value);
                      if (y != null) {
                        _updateSelectedCell(_selectedCell!.copyWith(y: y));
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTextField(
                    'Width (mm)',
                    _selectedCell!.width.toStringAsFixed(1),
                    (value) {
                      final width = double.tryParse(value);
                      if (width != null) {
                        _updateSelectedCell(
                          _selectedCell!.copyWith(width: width),
                        );
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildTextField(
                    'Height (mm)',
                    _selectedCell!.height.toStringAsFixed(1),
                    (value) {
                      final height = double.tryParse(value);
                      if (height != null) {
                        _updateSelectedCell(
                          _selectedCell!.copyWith(height: height),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_selectedCell!.type == HeaderCellType.text ||
                _selectedCell!.type == HeaderCellType.businessField)
              _buildTextProperties(),
          ],
        ),
      ),
    );
  }

  Widget _buildTextProperties() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildTextField(
                'Font Size',
                _selectedCell!.fontSize.toStringAsFixed(0),
                (value) {
                  final fontSize = double.tryParse(value);
                  if (fontSize != null) {
                    _updateSelectedCell(
                      _selectedCell!.copyWith(fontSize: fontSize),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              icon: Icon(
                _selectedCell!.bold
                    ? Icons.format_bold
                    : Icons.format_bold_outlined,
              ),
              onPressed: () {
                _updateSelectedCell(
                  _selectedCell!.copyWith(bold: !_selectedCell!.bold),
                );
              },
              tooltip: 'Bold',
            ),
            IconButton(
              icon: Icon(
                _selectedCell!.italic
                    ? Icons.format_italic
                    : Icons.format_italic_outlined,
              ),
              onPressed: () {
                _updateSelectedCell(
                  _selectedCell!.copyWith(italic: !_selectedCell!.italic),
                );
              },
              tooltip: 'Italic',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTextField(
    String label,
    String initialValue,
    Function(String) onChanged,
  ) {
    return TextField(
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      controller: TextEditingController(text: initialValue),
      keyboardType: TextInputType.number,
      onSubmitted: onChanged,
    );
  }

  void _addCell(HeaderCellType type) {
    final now = DateTime.now().toUtc();
    final newCell = HeaderCell(
      id: _uuid.v4(),
      templateId: _templateId,
      type: type,
      x: 10.0,
      y: 10.0,
      width: type == HeaderCellType.logo ? 30.0 : 80.0,
      height: type == HeaderCellType.logo ? 30.0 : 15.0,
      content: type == HeaderCellType.text ? 'Text' : null,
      businessFieldKey: type == HeaderCellType.businessField
          ? 'businessName'
          : null,
      createdAt: now,
      updatedAt: now,
    );

    setState(() {
      _cells.add(newCell);
      _selectedCell = newCell;
    });
  }

  void _updateSelectedCell(HeaderCell updatedCell) {
    setState(() {
      final index = _cells.indexWhere((c) => c.id == updatedCell.id);
      if (index >= 0) {
        _cells[index] = updatedCell;
        _selectedCell = updatedCell;
      }
    });
  }

  Future<void> _saveTemplate() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save Template'),
        content: TextField(
          controller: _nameController,
          decoration: const InputDecoration(
            labelText: 'Template Name',
            border: OutlineInputBorder(),
          ),
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      final service = ref.read(headerServiceProvider);
      final template = HeaderTemplate(
        id: _templateId,
        name: _nameController.text,
        isDefault: widget.template?.isDefault ?? false,
        cells: _cells,
        heightMm: _headerHeightMm,
        createdAt: widget.template?.createdAt ?? DateTime.now().toUtc(),
        updatedAt: DateTime.now().toUtc(),
      );

      if (widget.template != null) {
        await service.updateTemplate(template);
      } else {
        await service.createTemplate(
          name: template.name,
          cells: template.cells,
          heightMm: template.heightMm,
        );
      }

      if (mounted) {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error saving template: $e')));
      }
    }
  }
}
