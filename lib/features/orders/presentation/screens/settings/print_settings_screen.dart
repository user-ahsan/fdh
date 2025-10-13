import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../../shared/services/core/settings_service.dart';

class PrintSettingsScreen extends StatefulWidget {
  const PrintSettingsScreen({Key? key}) : super(key: key);

  @override
  State<PrintSettingsScreen> createState() => _PrintSettingsScreenState();
}

class _PrintSettingsScreenState extends State<PrintSettingsScreen> {
  late bool _receiptWatermarkEnabled;
  late String _receiptWatermarkText;
  late double _receiptWatermarkOpacity;

  late bool _jobSheetWatermarkEnabled;
  late String _jobSheetWatermarkText;
  late double _jobSheetWatermarkOpacity;

  late String _pageSizeType;
  late double _customWidth;
  late double _customHeight;
  late String _customUnit;
  late double _logoSize;

  final TextEditingController _receiptTextController = TextEditingController();
  final TextEditingController _jobSheetTextController = TextEditingController();
  final TextEditingController _customWidthController = TextEditingController();
  final TextEditingController _customHeightController = TextEditingController();

  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  void _loadSettings() {
    _receiptWatermarkEnabled = SettingsService.receiptWatermarkEnabled;
    _receiptWatermarkText = SettingsService.receiptWatermarkText;
    _receiptWatermarkOpacity = SettingsService.receiptWatermarkOpacity;

    _jobSheetWatermarkEnabled = SettingsService.jobSheetWatermarkEnabled;
    _jobSheetWatermarkText = SettingsService.jobSheetWatermarkText;
    _jobSheetWatermarkOpacity = SettingsService.jobSheetWatermarkOpacity;

    _pageSizeType = SettingsService.printPageSizeType;
    _customWidth = SettingsService.printCustomWidth;
    _customHeight = SettingsService.printCustomHeight;
    _customUnit = SettingsService.printCustomUnit;
    _logoSize = SettingsService.jobSheetLogoSize;

    _receiptTextController.text = _receiptWatermarkText;
    _jobSheetTextController.text = _jobSheetWatermarkText;
    _customWidthController.text = _customWidth.toString();
    _customHeightController.text = _customHeight.toString();
  }

  @override
  void dispose() {
    _receiptTextController.dispose();
    _jobSheetTextController.dispose();
    _customWidthController.dispose();
    _customHeightController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Print Settings'),
        actions: [
          TextButton(
            onPressed: _isLoading ? null : _saveSettings,
            child: const Text('Save'),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildWatermarkSection(
                    'Receipt Watermark',
                    _receiptWatermarkEnabled,
                    _receiptWatermarkText,
                    _receiptWatermarkOpacity,
                    _receiptTextController,
                    (enabled) =>
                        setState(() => _receiptWatermarkEnabled = enabled),
                    (text) => setState(() => _receiptWatermarkText = text),
                    (opacity) =>
                        setState(() => _receiptWatermarkOpacity = opacity),
                  ),
                  const SizedBox(height: 24),
                  _buildWatermarkSection(
                    'Job Sheet Watermark',
                    _jobSheetWatermarkEnabled,
                    _jobSheetWatermarkText,
                    _jobSheetWatermarkOpacity,
                    _jobSheetTextController,
                    (enabled) =>
                        setState(() => _jobSheetWatermarkEnabled = enabled),
                    (text) => setState(() => _jobSheetWatermarkText = text),
                    (opacity) =>
                        setState(() => _jobSheetWatermarkOpacity = opacity),
                  ),
                  const SizedBox(height: 24),
                  _buildPageSizeSection(),
                  const SizedBox(height: 24),
                  _buildLogoSizeSection(),
                  const SizedBox(height: 24),
                  _buildPreviewCard(),
                ],
              ),
            ),
    );
  }

  Widget _buildWatermarkSection(
    String title,
    bool enabled,
    String text,
    double opacity,
    TextEditingController controller,
    ValueChanged<bool> onEnabledChanged,
    ValueChanged<String> onTextChanged,
    ValueChanged<double> onOpacityChanged,
  ) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Enable watermark'),
              value: enabled,
              onChanged: onEnabledChanged,
            ),
            if (enabled) ...[
              const SizedBox(height: 16),
              TextField(
                controller: controller,
                decoration: InputDecoration(
                  labelText: 'Watermark text',
                  hintText: SettingsService.businessName.isEmpty
                      ? 'Enter watermark text'
                      : SettingsService.businessName,
                  border: const OutlineInputBorder(),
                ),
                onChanged: onTextChanged,
              ),
              const SizedBox(height: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Opacity: ${(opacity * 100).round()}%',
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  Slider(
                    value: opacity,
                    min: 0.01,
                    max: 0.3,
                    divisions: 29,
                    onChanged: onOpacityChanged,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLogoSizeSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Job Sheet Logo Size',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Size: ${_logoSize.toInt()}px',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
                Slider(
                  value: _logoSize,
                  min: 50,
                  max: 200,
                  divisions: 30,
                  label: '${_logoSize.toInt()}px',
                  onChanged: (value) {
                    setState(() {
                      _logoSize = value;
                    });
                  },
                ),
                Text(
                  'Adjust the size of the logo displayed on job sheets',
                  style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPageSizeSection() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Page Size',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _pageSizeType,
              decoration: const InputDecoration(
                labelText: 'Page size',
                border: OutlineInputBorder(),
              ),
              items: const [
                DropdownMenuItem(value: 'a4', child: Text('A4 (210 × 297 mm)')),
                DropdownMenuItem(value: 'a5', child: Text('A5 (148 × 210 mm)')),
                DropdownMenuItem(
                  value: 'letter',
                  child: Text('Letter (8.5 × 11 in)'),
                ),
                DropdownMenuItem(
                  value: 'legal',
                  child: Text('Legal (8.5 × 14 in)'),
                ),
                DropdownMenuItem(value: 'custom', child: Text('Custom')),
              ],
              onChanged: (value) {
                setState(() {
                  _pageSizeType = value!;
                });
              },
            ),
            if (_pageSizeType == 'custom') ...[
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _customUnit,
                      decoration: const InputDecoration(
                        labelText: 'Unit',
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: 'inches',
                          child: Text('Inches'),
                        ),
                        DropdownMenuItem(
                          value: 'mm',
                          child: Text('Millimeters'),
                        ),
                        DropdownMenuItem(
                          value: 'cm',
                          child: Text('Centimeters'),
                        ),
                      ],
                      onChanged: (value) {
                        setState(() {
                          _customUnit = value!;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _customWidthController,
                      decoration: InputDecoration(
                        labelText: 'Width ($_customUnit)',
                        border: const OutlineInputBorder(),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d*'),
                        ),
                      ],
                      onChanged: (value) {
                        final parsed = double.tryParse(value);
                        if (parsed != null) {
                          _customWidth = parsed;
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextField(
                      controller: _customHeightController,
                      decoration: InputDecoration(
                        labelText: 'Height ($_customUnit)',
                        border: const OutlineInputBorder(),
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*\.?\d*'),
                        ),
                      ],
                      onChanged: (value) {
                        final parsed = double.tryParse(value);
                        if (parsed != null) {
                          _customHeight = parsed;
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Current Configuration',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            _buildConfigRow(
              'Receipt Watermark',
              _receiptWatermarkEnabled ? 'Enabled' : 'Disabled',
            ),
            _buildConfigRow(
              'Job Sheet Watermark',
              _jobSheetWatermarkEnabled ? 'Enabled' : 'Disabled',
            ),
            _buildConfigRow('Logo Size', '${_logoSize.toInt()}px'),
            _buildConfigRow('Page Size', _getPageSizeDescription()),
            if (_pageSizeType == 'custom') ...[
              _buildConfigRow('Custom Width', '$_customWidth $_customUnit'),
              _buildConfigRow('Custom Height', '$_customHeight $_customUnit'),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConfigRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.w500)),
          Text(value),
        ],
      ),
    );
  }

  String _getPageSizeDescription() {
    switch (_pageSizeType) {
      case 'a4':
        return 'A4 (210 × 297 mm)';
      case 'a5':
        return 'A5 (148 × 210 mm)';
      case 'letter':
        return 'Letter (8.5 × 11 in)';
      case 'legal':
        return 'Legal (8.5 × 14 in)';
      case 'custom':
        return 'Custom ($_customWidth × $_customHeight $_customUnit)';
      default:
        return 'Unknown';
    }
  }

  Future<void> _saveSettings() async {
    if (_isLoading) return;

    // Validate custom dimensions
    if (_pageSizeType == 'custom') {
      if (_customWidth <= 0 || _customHeight <= 0) {
        _showError('Custom width and height must be greater than 0');
        return;
      }
      if (_customWidth > 100 || _customHeight > 100) {
        _showError('Custom dimensions must be less than 100');
        return;
      }
    }

    setState(() {
      _isLoading = true;
    });

    try {
      // Save watermark settings
      await SettingsService.setReceiptWatermarkEnabled(
        _receiptWatermarkEnabled,
      );
      await SettingsService.setReceiptWatermarkText(_receiptWatermarkText);
      await SettingsService.setReceiptWatermarkOpacity(
        _receiptWatermarkOpacity,
      );

      await SettingsService.setJobSheetWatermarkEnabled(
        _jobSheetWatermarkEnabled,
      );
      await SettingsService.setJobSheetWatermarkText(_jobSheetWatermarkText);
      await SettingsService.setJobSheetWatermarkOpacity(
        _jobSheetWatermarkOpacity,
      );

      // Save page size settings
      await SettingsService.setPrintPageSizeType(_pageSizeType);
      await SettingsService.setPrintCustomWidth(_customWidth);
      await SettingsService.setPrintCustomHeight(_customHeight);
      await SettingsService.setPrintCustomUnit(_customUnit);

      // Save logo size
      await SettingsService.setJobSheetLogoSize(_logoSize);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Print settings saved successfully'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      _showError('Failed to save settings: $e');
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  void _showError(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red),
      );
    }
  }
}
