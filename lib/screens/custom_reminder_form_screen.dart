import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import '../services/reminder_calculator.dart';

class CustomReminderFormScreen extends StatefulWidget {
  const CustomReminderFormScreen({
    super.key,
    required this.cars,
    this.initialCarId,
    this.initialReminder,
    this.defaultHour = 9,
    this.defaultMinute = 0,
  });

  final List<OilReminderConfig> cars;
  final String? initialCarId;
  final CustomReminder? initialReminder;
  final int defaultHour;
  final int defaultMinute;

  @override
  State<CustomReminderFormScreen> createState() =>
      _CustomReminderFormScreenState();
}

class _CustomReminderFormScreenState extends State<CustomReminderFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _titleCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _targetKmCtrl;
  late final TextEditingController _earlyKmCtrl;
  late final TextEditingController _earlyDaysCtrl;

  late CustomReminderTrigger _trigger;
  String? _selectedCarId;
  late DateTime _targetDate;
  late int _reminderHour;
  late int _reminderMinute;

  bool get _isEditing => widget.initialReminder != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.initialReminder;
    OilReminderConfig? preferredCar;
    if (widget.initialCarId != null) {
      for (final car in widget.cars) {
        if (car.id == widget.initialCarId) {
          preferredCar = car;
          break;
        }
      }
    }
    final defaultCar =
        preferredCar ?? (widget.cars.isNotEmpty ? widget.cars.first : null);

    _trigger = existing?.trigger ??
        (widget.cars.isNotEmpty
            ? CustomReminderTrigger.both
            : CustomReminderTrigger.date);

    final existingCarExists = existing?.carId != null &&
        widget.cars.any((car) => car.id == existing!.carId);
    _selectedCarId = existingCarExists
        ? existing!.carId
        : (preferredCar?.id ??
            (_trigger == CustomReminderTrigger.date ? null : defaultCar?.id));

    final initialKm = existing?.targetKm ??
        (defaultCar != null ? defaultCar.currentKm + 5000 : 5000);
    _targetDate =
        existing?.targetDate ?? ReminderCalculator.addMonths(DateTime.now(), 1);
    _reminderHour = existing?.reminderHour ?? widget.defaultHour;
    _reminderMinute = existing?.reminderMinute ?? widget.defaultMinute;

    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _notesCtrl = TextEditingController(text: existing?.notes ?? '');
    _targetKmCtrl = TextEditingController(text: initialKm.toString());
    _earlyKmCtrl = TextEditingController(
      text: (existing?.earlyWarningKm ?? 500).toString(),
    );
    _earlyDaysCtrl = TextEditingController(
      text: (existing?.earlyWarningDays ?? 7).toString(),
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _notesCtrl.dispose();
    _targetKmCtrl.dispose();
    _earlyKmCtrl.dispose();
    _earlyDaysCtrl.dispose();
    super.dispose();
  }

  OilReminderConfig? get _selectedCar {
    if (_selectedCarId == null) return null;
    for (final car in widget.cars) {
      if (car.id == _selectedCarId) return car;
    }
    return null;
  }

  bool get _usesMileage =>
      _trigger == CustomReminderTrigger.mileage ||
      _trigger == CustomReminderTrigger.both;

  bool get _usesDate =>
      _trigger == CustomReminderTrigger.date ||
      _trigger == CustomReminderTrigger.both;

  Future<void> _pickTargetDate() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year - 1);
    final initial = _targetDate.isBefore(firstDate) ? now : _targetDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: firstDate,
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => _targetDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _reminderHour, minute: _reminderMinute),
    );
    if (picked != null) {
      setState(() {
        _reminderHour = picked.hour;
        _reminderMinute = picked.minute;
      });
    }
  }

  void _onTriggerChanged(CustomReminderTrigger nextTrigger) {
    setState(() {
      _trigger = nextTrigger;
      if (nextTrigger != CustomReminderTrigger.date &&
          _selectedCarId == null &&
          widget.cars.isNotEmpty) {
        _selectedCarId = widget.cars.first.id;
      }
    });
  }

  void _save() {
    if (_usesMileage && widget.cars.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'أضف سيارة أولاً لربط منبه قراءة العداد، أو اختر "التاريخ".',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final existing = widget.initialReminder;
    final now = DateTime.now();

    final result = CustomReminder(
      id: existing?.id ?? 'rem-${now.microsecondsSinceEpoch}',
      title: _titleCtrl.text.trim(),
      notes: _notesCtrl.text.trim(),
      trigger: _trigger,
      carId: _selectedCarId,
      targetKm: _usesMileage ? int.parse(_targetKmCtrl.text) : null,
      earlyWarningKm:
          _usesMileage ? (int.tryParse(_earlyKmCtrl.text) ?? 500) : 500,
      targetDate: _usesDate ? _targetDate : null,
      earlyWarningDays:
          _usesDate ? (int.tryParse(_earlyDaysCtrl.text) ?? 7) : 7,
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      isEnabled: existing?.isEnabled ?? true,
      isCompleted: existing?.isCompleted ?? false,
      createdAt: existing?.createdAt ?? now,
    );

    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final selectedCar = _selectedCar;
    final baseKm = selectedCar?.currentKm ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'تعديل المنبه المخصص' : 'إضافة منبه مخصص'),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'عنوان المنبه *',
                    hintText: 'مثال: تغيير الفحمات أو تجديد الرخصة',
                    prefixIcon: Icon(Icons.notifications_active_outlined),
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'يرجى إدخال عنوان المنبه';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: CustomReminder.presetTitles.map((preset) {
                    return ActionChip(
                      label: Text(preset),
                      onPressed: () {
                        _titleCtrl.text = preset;
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 20),
                Text(
                  'يعتمد المنبه على:',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<CustomReminderTrigger>(
                  segments: const [
                    ButtonSegment(
                      value: CustomReminderTrigger.mileage,
                      icon: Icon(Icons.speed_outlined),
                      label: Text('قراءة العداد'),
                    ),
                    ButtonSegment(
                      value: CustomReminderTrigger.date,
                      icon: Icon(Icons.calendar_today_outlined),
                      label: Text('التاريخ'),
                    ),
                    ButtonSegment(
                      value: CustomReminderTrigger.both,
                      icon: Icon(Icons.merge_type_outlined),
                      label: Text('كلاهما'),
                    ),
                  ],
                  selected: {_trigger},
                  onSelectionChanged: (selected) {
                    if (selected.isNotEmpty) {
                      _onTriggerChanged(selected.first);
                    }
                  },
                ),
                const SizedBox(height: 16),
                if (widget.cars.isEmpty && _usesMileage)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'لا توجد سيارات مضافة حالياً لربط منبه العداد بها. أضف سيارة أولاً أو اختر الاعتماد على التاريخ فقط.',
                      style: TextStyle(color: colorScheme.onErrorContainer),
                    ),
                  )
                else if (widget.cars.isNotEmpty)
                  DropdownButtonFormField<String?>(
                    initialValue: _selectedCarId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'السيارة المرتبطة',
                      prefixIcon: Icon(Icons.directions_car_outlined),
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      if (!_usesMileage)
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('تنبيه عام (بدون سيارة محددة)'),
                        ),
                      ...widget.cars.map(
                        (car) => DropdownMenuItem<String?>(
                          value: car.id,
                          child: Text(
                            '${car.carName} (${ReminderCalculator.formatNumber(car.currentKm)} كم)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() => _selectedCarId = value);
                    },
                    validator: (value) {
                      if (_usesMileage && (value == null || value.isEmpty)) {
                        return 'يرجى اختيار السيارة لمتابعة قراءة العداد';
                      }
                      return null;
                    },
                  ),
                if (_usesMileage) ...[
                  const SizedBox(height: 20),
                  const _SectionLabel(
                    icon: Icons.speed_outlined,
                    label: 'إعدادات قراءة العداد',
                  ),
                  const SizedBox(height: 8),
                  if (selectedCar != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                        'العداد الحالي لـ ${selectedCar.carName}: ${ReminderCalculator.formatNumber(selectedCar.currentKm)} كم',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  TextFormField(
                    controller: _targetKmCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'قراءة العداد المستهدفة (كم) *',
                      suffixText: 'كم',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value ?? '');
                      if (parsed == null || parsed <= 0) {
                        return 'أدخل قراءة عداد مستهدفة صحيحة';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [1000, 5000, 10000, 20000].map((delta) {
                      return ActionChip(
                        label: Text(
                            '+${ReminderCalculator.formatNumber(delta)} كم'),
                        onPressed: () {
                          _targetKmCtrl.text = (baseKm + delta).toString();
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _earlyKmCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'تنبيه مسبق قبل الوصول بـ (كم)',
                      suffixText: 'كم',
                      border: OutlineInputBorder(),
                    ),
                    validator: (value) {
                      final parsed = int.tryParse(value ?? '');
                      if (parsed == null || parsed < 0 || parsed > 10000) {
                        return 'أدخل قيمة بين 0 و 10,000 كم';
                      }
                      return null;
                    },
                  ),
                ],
                if (_usesDate) ...[
                  const SizedBox(height: 20),
                  const _SectionLabel(
                    icon: Icons.calendar_today_outlined,
                    label: 'إعدادات التاريخ والتوقيت',
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('التاريخ المستهدف'),
                    subtitle: Text(
                      ReminderCalculator.formatArabicDate(_targetDate),
                    ),
                    trailing: const Text('تحديد'),
                    onTap: _pickTargetDate,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      (label: 'بعد شهر', months: 1),
                      (label: 'بعد 3 أشهر', months: 3),
                      (label: 'بعد 6 أشهر', months: 6),
                      (label: 'بعد سنة', months: 12),
                    ].map((preset) {
                      return ActionChip(
                        label: Text(preset.label),
                        onPressed: () {
                          setState(() {
                            _targetDate = ReminderCalculator.addMonths(
                              DateTime.now(),
                              preset.months,
                            );
                          });
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _earlyDaysCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          decoration: const InputDecoration(
                            labelText: 'تنبيه مسبق (أيام)',
                            border: OutlineInputBorder(),
                          ),
                          validator: (value) {
                            final parsed = int.tryParse(value ?? '');
                            if (parsed == null || parsed < 0 || parsed > 90) {
                              return '0 - 90';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: colorScheme.outlineVariant),
                          ),
                          leading: const Icon(Icons.alarm_outlined),
                          title: const Text('الوقت'),
                          subtitle: Text(
                            ReminderCalculator.formatTime(
                              _reminderHour,
                              _reminderMinute,
                            ),
                          ),
                          onTap: _pickTime,
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 20),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'ملاحظات (اختياري)',
                    hintText: 'مثال: مركز الصيانة أو تفاصيل إضافية',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton.icon(
                  onPressed: _save,
                  icon:
                      Icon(_isEditing ? Icons.save_outlined : Icons.add_alarm),
                  label: Text(_isEditing ? 'حفظ التعديلات' : 'حفظ المنبه'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(50),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 18, color: colorScheme.primary),
        const SizedBox(width: 6),
        Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
        ),
      ],
    );
  }
}
