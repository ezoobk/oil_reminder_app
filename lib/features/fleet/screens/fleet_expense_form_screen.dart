import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../services/photo_service.dart';
import '../../../services/reminder_calculator.dart';
import '../../../widgets/photo_attach_button.dart';
import '../models/fleet_expense.dart';
import '../services/fleet_expense_service.dart';

/// «مصروف جديد» for one vehicle; pops the new [FleetExpense].
class FleetExpenseFormScreen extends StatefulWidget {
  const FleetExpenseFormScreen({
    super.key,
    required this.car,
    this.now,
    this.uploadPhoto,
    this.photosAvailable,
  });

  final OilReminderConfig car;
  final DateTime? now;

  /// Sends the invoice photo and returns its path; PhotoService by default.
  final Future<String> Function(Uint8List jpeg)? uploadPhoto;

  /// Photos need an account on the server; the default asks PhotoService.
  final bool? photosAvailable;

  @override
  State<FleetExpenseFormScreen> createState() => _FleetExpenseFormScreenState();
}

class _FleetExpenseFormScreenState extends State<FleetExpenseFormScreen> {
  final _formKey = GlobalKey<FormState>();
  ExpenseCategory _category = ExpenseCategory.maintenance;
  late DateTime _date = _today;
  final _amountCtrl = TextEditingController();
  late final _odometerCtrl =
      TextEditingController(text: '${widget.car.currentKm}');
  final _descriptionCtrl = TextEditingController();
  final _vendorCtrl = TextEditingController();
  Uint8List? _photo;
  bool _saving = false;

  bool get _photosAvailable =>
      widget.photosAvailable ?? PhotoService.instance.isAvailable;

  DateTime get _today {
    final n = widget.now ?? DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _odometerCtrl.dispose();
    _descriptionCtrl.dispose();
    _vendorCtrl.dispose();
    super.dispose();
  }

  /// «1٬250.5» or «1250,5» typed on any keyboard.
  static double? parseAmount(String raw) {
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    var t = raw.trim();
    for (var i = 0; i < 10; i++) {
      t = t.replaceAll(arabic[i], '$i');
    }
    t = t.replaceAll('٫', '.').replaceAll('٬', '').replaceAll(' ', '');
    // One comma and no dot is a decimal comma; otherwise commas group.
    if (!t.contains('.') && ','.allMatches(t).length == 1) {
      t = t.replaceAll(',', '.');
    } else {
      t = t.replaceAll(',', '');
    }
    return double.tryParse(t);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(_today.year - 3),
      lastDate: _today,
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final km = int.tryParse(_odometerCtrl.text.trim());
    String? receiptPath;
    Uint8List? pendingPhoto;
    if (_photo case final bytes?) {
      setState(() => _saving = true);
      try {
        receiptPath =
            await (widget.uploadPhoto ?? PhotoService.instance.upload)(bytes);
      } catch (e) {
        debugPrint('FleetExpenseForm: photo kept for later: $e');
        pendingPhoto = bytes;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'حُفظ المصروف، وستُرفع صورة الفاتورة تلقائياً عند توفر الاتصال.'),
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
      if (!mounted) return;
    }
    Navigator.of(context).pop(FleetExpense(
      id: FleetExpenseService.newId(),
      vehicleId: widget.car.id,
      category: _category,
      amountLyd: parseAmount(_amountCtrl.text)!,
      spentOn: _date,
      odometerKm: km,
      description: _descriptionCtrl.text.trim(),
      vendor: _vendorCtrl.text.trim(),
      receiptPath: receiptPath,
      pendingPhoto: pendingPhoto,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isToday = _date == _today;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'إلغاء',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('مصروف جديد'),
            Text(widget.car.carName,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: _saving ? null : _save,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
            child: _saving
                ? const SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Text('حفظ المصروف'),
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            Text('النوع', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 1.6,
              children: [
                for (final c in ExpenseCategory.values)
                  _CategoryTile(
                    category: c,
                    selected: c == _category,
                    onTap: () => setState(() => _category = c),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
              decoration: const InputDecoration(
                labelText: 'المبلغ (د.ل) *',
                hintText: '0.000',
                suffixText: 'د.ل',
              ),
              validator: (v) {
                final amount = parseAmount(v ?? '');
                if (amount == null || amount <= 0) return 'أدخل المبلغ';
                if (amount > FleetExpense.maxAmountLyd) {
                  return 'مبلغ كبير جداً، راجعه';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'التاريخ',
                        suffixIcon: Icon(Icons.event_outlined),
                      ),
                      child: Text(isToday
                          ? 'اليوم'
                          : ReminderCalculator.formatArabicDate(_date)),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _odometerCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'العداد',
                      suffixText: 'كم',
                    ),
                    validator: (v) => (v ?? '').trim().isEmpty
                        ? null
                        : OilReminderConfig.odometerError(v),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descriptionCtrl,
              maxLength: 300,
              decoration: const InputDecoration(
                labelText: 'الوصف',
                hintText: 'مثال: تبديل فحمات أمامية',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _vendorCtrl,
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'الورشة أو المورّد (اختياري)',
                counterText: '',
              ),
            ),
            if (_photosAvailable) ...[
              const SizedBox(height: 12),
              PhotoAttachButton(
                label: 'إرفاق صورة الفاتورة',
                onChanged: (b) => _photo = b,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final ExpenseCategory category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? scheme.primary : scheme.surfaceContainerLowest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(category.icon,
                  size: 20,
                  color: selected ? scheme.onPrimary : scheme.primary),
              const SizedBox(height: 4),
              Text(
                category.label,
                style: TextStyle(
                  fontSize: 13,
                  color: selected ? scheme.onPrimary : scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
