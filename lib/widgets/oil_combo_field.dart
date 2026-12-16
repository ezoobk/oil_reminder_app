import 'package:flutter/material.dart';
import '../models/oil_reminder_config.dart';

/// A ComboBox form field supporting preset choices plus a custom "أخرى" entry.
class OilComboField extends StatefulWidget {
  const OilComboField({
    super.key,
    required this.labelText,
    required this.hintText,
    required this.options,
    required this.initialValue,
    required this.onChanged,
    this.prefixIcon,
    this.isRequired = false,
    this.requiredMessage = 'هذا الحقل مطلوب',
    this.customHintText = 'أدخل القيمة يدوياً',
  });

  final String labelText;
  final String hintText;
  final List<String> options;
  final String initialValue;
  final ValueChanged<String> onChanged;
  final IconData? prefixIcon;
  final bool isRequired;
  final String requiredMessage;
  final String customHintText;

  @override
  State<OilComboField> createState() => _OilComboFieldState();
}

class _OilComboFieldState extends State<OilComboField> {
  late final TextEditingController _customCtrl;
  late final List<String> _dropdownOptions;
  String? _selectedValue;

  @override
  void initState() {
    super.initState();
    _customCtrl = TextEditingController();
    final trimmed = widget.initialValue.trim();

    _dropdownOptions = [...widget.options];
    if (trimmed.isNotEmpty &&
        trimmed != OilOptions.customOption &&
        !_dropdownOptions.contains(trimmed)) {
      _dropdownOptions.insert(0, trimmed);
    }

    _selectedValue = trimmed.isEmpty ? null : trimmed;
  }

  @override
  void dispose() {
    _customCtrl.dispose();
    super.dispose();
  }

  bool get _isCustomSelected => _selectedValue == OilOptions.customOption;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          initialValue: _selectedValue,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: widget.labelText,
            hintText: widget.hintText,
            prefixIcon:
                widget.prefixIcon != null ? Icon(widget.prefixIcon) : null,
            border: const OutlineInputBorder(),
          ),
          items: [
            if (!widget.isRequired)
              const DropdownMenuItem<String>(
                value: '',
                child: Text('غير محدد'),
              ),
            ..._dropdownOptions.map(
              (option) => DropdownMenuItem<String>(
                value: option,
                child: Text(
                  option,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            const DropdownMenuItem<String>(
              value: OilOptions.customOption,
              child: Text(OilOptions.customOption),
            ),
          ],
          onChanged: (value) {
            setState(() {
              _selectedValue = value;
            });
            if (value == OilOptions.customOption) {
              widget.onChanged(_customCtrl.text.trim());
            } else {
              widget.onChanged((value ?? '').trim());
            }
          },
          validator: (value) {
            if (!widget.isRequired) return null;
            if (value == null || value.trim().isEmpty) {
              return widget.requiredMessage;
            }
            if (value == OilOptions.customOption &&
                _customCtrl.text.trim().isEmpty) {
              return widget.requiredMessage;
            }
            return null;
          },
        ),
        if (_isCustomSelected) ...[
          const SizedBox(height: 8),
          TextFormField(
            controller: _customCtrl,
            decoration: InputDecoration(
              labelText: widget.customHintText,
              border: const OutlineInputBorder(),
            ),
            onChanged: (text) => widget.onChanged(text.trim()),
            validator: (value) {
              if (widget.isRequired &&
                  (value == null || value.trim().isEmpty)) {
                return widget.requiredMessage;
              }
              return null;
            },
          ),
        ],
      ],
    );
  }
}
