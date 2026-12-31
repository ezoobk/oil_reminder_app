import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/oil_reminder_config.dart';
import '../services/notification_service.dart';
import '../services/reminder_calculator.dart';
import '../widgets/oil_combo_field.dart';

class CarFormScreen extends StatefulWidget {
  const CarFormScreen({
    super.key,
    this.initialCar,
    this.defaultReminderHour = 9,
    this.defaultReminderMinute = 0,
    this.onDelete,
    this.fleetMode = false,
  });

  /// When null, creates a new car; otherwise edits the existing car.
  final OilReminderConfig? initialCar;

  /// Shown as «حذف السيارة» when editing. Called after the user confirms.
  final VoidCallback? onDelete;

  /// A fleet's vehicle: «مركبة» in the wording and a department field.
  final bool fleetMode;
  final int defaultReminderHour;
  final int defaultReminderMinute;

  @override
  State<CarFormScreen> createState() => _CarFormScreenState();
}

class _CarFormScreenState extends State<CarFormScreen> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _modelCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _carNameCtrl;
  late final TextEditingController _vinCtrl;
  late final TextEditingController _plateCtrl;
  late final TextEditingController _groupCtrl;

  /// The owner's word, or the fleet's.
  String _w(String car, String vehicle) => widget.fleetMode ? vehicle : car;
  late final TextEditingController _currentKmCtrl;
  late final TextEditingController _lastChangeKmCtrl;
  late final TextEditingController _intervalKmCtrl;
  late final TextEditingController _intervalMonthsCtrl;
  late final TextEditingController _earlyDaysCtrl;
  late final TextEditingController _earlyKmCtrl;

  late String _make;
  late String _oilBrand;
  late String _oilType;
  DateTime? _insuranceExpiryDate;
  DateTime? _inspectionExpiryDate;
  DateTime? _roadStampExpiryDate;
  late DateTime _lastChangeDate;
  late int _reminderHour;
  late int _reminderMinute;
  late bool _weeklyCheckIn;
  bool _submitted = false;

  bool get _isEditing => widget.initialCar != null;

  @override
  void initState() {
    super.initState();
    final c = widget.initialCar ?? OilReminderConfig.initial();
    _make = c.make;
    _modelCtrl = TextEditingController(text: c.model);
    _yearCtrl = TextEditingController(
      text: c.manufactureYear != null ? c.manufactureYear.toString() : '',
    );
    final autoName = OilReminderConfig.composeCarName(
      make: c.make,
      model: c.model,
      manufactureYear: c.manufactureYear,
    );
    final hasCustomCarName = _isEditing &&
        c.carName.trim().isNotEmpty &&
        OilReminderConfig.cleanCarName(c.carName) != autoName;
    _carNameCtrl = TextEditingController(
      text: hasCustomCarName ? c.carName : '',
    );
    _vinCtrl = TextEditingController(text: c.vin);
    _plateCtrl = TextEditingController(text: c.plateNumber);
    _groupCtrl = TextEditingController(text: c.groupLabel ?? '');
    _insuranceExpiryDate = c.insuranceExpiryDate;
    _inspectionExpiryDate = c.inspectionExpiryDate;
    _roadStampExpiryDate = c.roadStampExpiryDate;

    _oilBrand = c.lastFilledOilBrand;
    _oilType = c.lastFilledOilType;
    // A new car starts with empty readings, so nothing is in the way of typing.
    _currentKmCtrl =
        TextEditingController(text: _isEditing ? c.currentKm.toString() : '');
    _lastChangeKmCtrl = TextEditingController(
        text: _isEditing ? c.lastChangeKm.toString() : '');
    _intervalKmCtrl = TextEditingController(text: c.intervalKm.toString());
    _intervalMonthsCtrl =
        TextEditingController(text: c.intervalMonths.toString());
    _earlyDaysCtrl = TextEditingController(text: c.earlyWarningDays.toString());
    _earlyKmCtrl = TextEditingController(text: c.earlyWarningKm.toString());
    _lastChangeDate = c.lastChangeDate;
    _reminderHour = _isEditing ? c.reminderHour : widget.defaultReminderHour;
    _reminderMinute =
        _isEditing ? c.reminderMinute : widget.defaultReminderMinute;
    _weeklyCheckIn = c.weeklyOdometerCheckIn;
  }

  @override
  void dispose() {
    _modelCtrl.dispose();
    _yearCtrl.dispose();
    _carNameCtrl.dispose();
    _vinCtrl.dispose();
    _plateCtrl.dispose();
    _groupCtrl.dispose();
    _currentKmCtrl.dispose();
    _lastChangeKmCtrl.dispose();
    _intervalKmCtrl.dispose();
    _intervalMonthsCtrl.dispose();
    _earlyDaysCtrl.dispose();
    _earlyKmCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickLastChangeDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _lastChangeDate,
      firstDate: DateTime(2010),
      lastDate: DateTime.now(),
    );
    if (picked != null) {
      setState(() => _lastChangeDate = picked);
    }
  }

  Future<void> _pickExpiryDate({
    required DateTime? current,
    required ValueChanged<DateTime> onSelected,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() => onSelected(picked));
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

  String get _resolvedCarLabel {
    final customName = _carNameCtrl.text.trim();
    if (customName.isNotEmpty) return customName;
    final composed = OilReminderConfig.composeCarName(
      make: _make,
      model: _modelCtrl.text,
      manufactureYear: int.tryParse(_yearCtrl.text.trim()),
    );
    return composed.isNotEmpty ? composed : 'سيارتي';
  }

  Future<void> _testAlarm() async {
    if (!NotificationService.instance.isSupportedPlatform) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'إشعارات المنبه المحلية تعمل على هواتف أندرويد وآيفون؛ في المتصفح يمكنك استخدام زر "إضافة منبه للتقويم".',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final granted = await NotificationService.instance.requestPermissions();
    final carLabel = _resolvedCarLabel;
    final shown = await NotificationService.instance.showImmediateAlert(
      title: 'تجربة تنبيه عدّاد',
      body: 'التنبيهات تعمل لسيارة $carLabel.',
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          granted && shown
              ? 'تم إرسال إشعار تجريبي الآن'
              : 'يرجى تفعيل إذن الإشعارات من إعدادات الهاتف',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String? _validatePlateOrVin(String? _) {
    if (_plateCtrl.text.trim().isEmpty && _vinCtrl.text.trim().isEmpty) {
      return _w('أدخل رقم اللوحة أو رقم الشاصي لإنشاء رمز QR للسيارة',
          'أدخل رقم اللوحة أو رقم الشاصي لإنشاء رمز QR للمركبة');
    }
    return null;
  }

  void _onPlateOrVinChanged(String _) {
    if (_submitted) {
      _formKey.currentState?.validate();
    }
  }

  void _save() {
    _submitted = true;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final base = widget.initialCar ?? OilReminderConfig.initial();
    final make = _make.trim();
    final model = _modelCtrl.text.trim();
    final manufactureYear = int.parse(_yearCtrl.text.trim());
    final customName = _carNameCtrl.text.trim();
    final carName = customName.isNotEmpty
        ? customName
        : OilReminderConfig.composeCarName(
            make: make,
            model: model,
            manufactureYear: manufactureYear,
          );
    final currentKm = int.parse(_currentKmCtrl.text.trim());
    // Left empty: the last change counts as now, at the current reading.
    final lastChangeKm =
        int.tryParse(_lastChangeKmCtrl.text.trim()) ?? currentKm;

    final result = base.copyWith(
      carName: carName,
      make: make,
      model: model,
      manufactureYear: manufactureYear,
      vin: _vinCtrl.text.trim().toUpperCase(),
      plateNumber: _plateCtrl.text.trim(),
      groupLabel: widget.fleetMode ? _groupCtrl.text.trim() : null,
      insuranceExpiryDate: _insuranceExpiryDate,
      clearInsuranceExpiryDate: _insuranceExpiryDate == null,
      inspectionExpiryDate: _inspectionExpiryDate,
      clearInspectionExpiryDate: _inspectionExpiryDate == null,
      roadStampExpiryDate: _roadStampExpiryDate,
      clearRoadStampExpiryDate: _roadStampExpiryDate == null,
      oilBrand: _oilBrand.trim(),
      oilType: _oilType.trim(),
      lastChangeDate: _lastChangeDate,
      lastChangeKm: lastChangeKm,
      currentKm: currentKm < lastChangeKm ? lastChangeKm : currentKm,
      currentKmUpdatedAt: DateTime.now(),
      intervalKm: int.parse(_intervalKmCtrl.text),
      intervalMonths: int.parse(_intervalMonthsCtrl.text),
      earlyWarningDays: int.parse(_earlyDaysCtrl.text),
      earlyWarningKm: int.parse(_earlyKmCtrl.text),
      reminderHour: _reminderHour,
      reminderMinute: _reminderMinute,
      weeklyOdometerCheckIn: _weeklyCheckIn,
    );

    Navigator.of(context).pop(result);
  }

  Future<void> _confirmDelete() async {
    final car = widget.initialCar!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_w('حذف السيارة', 'حذف المركبة')),
        content: Text('هل تريد حذف «${car.carName}» وسجلها من التطبيق؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    Navigator.of(context).pop();
    widget.onDelete!();
  }

  @override
  Widget build(BuildContext context) {
    final maxYear = DateTime.now().year + 1;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing
            ? _w('تعديل بيانات السيارة', 'تعديل بيانات المركبة')
            : _w('إضافة سيارة جديدة', 'إضافة مركبة جديدة')),
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NumberedSection(
                    number: 1,
                    title: _w('السيارة', 'المركبة'),
                    children: [
                      OilComboField(
                        labelText: _w('نوع السيارة (الماركة) *',
                            'نوع المركبة (الماركة) *'),
                        hintText: 'اختر الماركة',
                        prefixIcon: Icons.directions_car_outlined,
                        options: CarOptions.brands,
                        initialValue: _make,
                        isRequired: true,
                        requiredMessage: _w('يرجى اختيار نوع السيارة (الماركة)',
                            'يرجى اختيار نوع المركبة (الماركة)'),
                        customHintText:
                            _w('أدخل ماركة السيارة', 'أدخل ماركة المركبة'),
                        onChanged: (value) => setState(() {
                          // Another make: its own model list.
                          if (value != _make) _modelCtrl.clear();
                          _make = value;
                        }),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 3,
                            child: OilComboField(
                              // A new list when the make changes.
                              key: ValueKey('model-$_make'),
                              labelText: 'الموديل *',
                              hintText: _make.trim().isEmpty
                                  ? 'اختر الماركة أولاً'
                                  : 'اختر الموديل',
                              prefixIcon: Icons.car_repair_outlined,
                              options: CarOptions.modelsFor(_make),
                              initialValue: _modelCtrl.text,
                              isRequired: true,
                              requiredMessage: _w(
                                  'أدخل موديل السيارة', 'أدخل موديل المركبة'),
                              customHintText: 'اكتب الموديل',
                              onChanged: (value) => _modelCtrl.text = value,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: _yearCtrl,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              decoration: const InputDecoration(
                                labelText: 'السنة *',
                                hintText: '2022',
                                prefixIcon: Icon(Icons.calendar_today_outlined),
                              ),
                              validator: (v) {
                                final year = int.tryParse((v ?? '').trim());
                                if (year == null ||
                                    year < 1950 ||
                                    year > maxYear) {
                                  return '1950 - $maxYear';
                                }
                                return null;
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _carNameCtrl,
                        decoration: InputDecoration(
                          labelText: _w('اسم مخصص للسيارة (اختياري)',
                              'اسم أو رقم داخلي للمركبة (اختياري)'),
                          hintText: 'يُنشأ تلقائياً من الماركة والموديل والسنة',
                          prefixIcon: const Icon(Icons.label_outline),
                        ),
                      ),
                      if (widget.fleetMode) ...[
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _groupCtrl,
                          maxLength: 60,
                          decoration: const InputDecoration(
                            labelText: 'القسم أو الفرع (اختياري)',
                            hintText: 'مثال: فرع بنغازي، التوزيع، الإدارة',
                            prefixIcon: Icon(Icons.account_tree_outlined),
                            counterText: '',
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      const _FormSectionHeader(
                        title: 'الشاصي واللوحة (أحدهما إلزامي)',
                        icon: Icons.badge_outlined,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _w('أدخل رقم اللوحة أو رقم الشاصي على الأقل لإنشاء رمز QR مميز للسيارة.',
                            'أدخل رقم اللوحة أو رقم الشاصي على الأقل لإنشاء رمز QR مميز للمركبة.'),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                            ),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _plateCtrl,
                        decoration: const InputDecoration(
                          labelText: 'رقم اللوحة',
                          hintText: 'مثال: أ ب ج 1234',
                          prefixIcon: Icon(Icons.credit_card_outlined),
                        ),
                        onChanged: _onPlateOrVinChanged,
                        validator: _validatePlateOrVin,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _vinCtrl,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(
                          labelText: 'رقم الشاصي',
                          hintText: 'مثال: 1HGBH41JXMN109186',
                          prefixIcon: Icon(Icons.qr_code_2_outlined),
                        ),
                        onChanged: _onPlateOrVinChanged,
                        validator: _validatePlateOrVin,
                      ),
                    ]),
                _NumberedSection(number: 2, title: 'الزيت والعداد', children: [
                  OilComboField(
                    labelText: 'نوع الزيت (الماركة)',
                    hintText: 'اختر ماركة الزيت',
                    prefixIcon: Icons.local_gas_station_outlined,
                    options: OilOptions.brands,
                    initialValue: _oilBrand,
                    customHintText: 'أدخل ماركة الزيت',
                    onChanged: (value) => _oilBrand = value,
                  ),
                  const SizedBox(height: 16),
                  OilComboField(
                    labelText: 'نوع / لزوجة الزيت *',
                    hintText: 'اختر نوع / لزوجة الزيت',
                    prefixIcon: Icons.oil_barrel_outlined,
                    options: OilOptions.viscosities,
                    initialValue: _oilType,
                    isRequired: true,
                    requiredMessage: 'يرجى اختيار نوع / لزوجة الزيت',
                    customHintText: 'أدخل نوع / لزوجة الزيت',
                    onChanged: (value) => _oilType = value,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _currentKmCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: 'العداد الحالي (كم) *',
                            hintText: 'مثال: 85000',
                            suffixText: 'كم',
                          ),
                          validator: (v) => (v ?? '').trim().isEmpty
                              ? 'أدخل العداد الحالي'
                              : OilReminderConfig.odometerError(v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _lastChangeKmCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: 'عداد آخر تغيير (كم)',
                            hintText: 'إن تركته: الحالي',
                            suffixText: 'كم',
                          ),
                          validator: (v) {
                            if ((v ?? '').trim().isEmpty) return null;
                            final error = OilReminderConfig.odometerError(v);
                            if (error != null) return error;
                            final last = int.parse(v!.trim());
                            final current =
                                int.tryParse(_currentKmCtrl.text.trim());
                            if (current != null && last > current) {
                              return 'لا يتجاوز العداد الحالي';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    leading: const Icon(Icons.event_outlined),
                    title: const Text('تاريخ آخر تغيير زيت'),
                    subtitle: Text(
                      ReminderCalculator.formatArabicDate(_lastChangeDate),
                    ),
                    trailing: const Text('تغيير'),
                    onTap: _pickLastChangeDate,
                  ),
                ]),
                _NumberedSection(number: 3, title: 'متى نذكّرك؟', children: [
                  TextFormField(
                    controller: _intervalKmCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'تغيير الزيت كل (كم)',
                      suffixText: 'كم',
                    ),
                    validator: (v) {
                      final val = int.tryParse(v ?? '');
                      if (val == null || val < 500 || val > 50000) {
                        return 'أدخل مسافة بين 500 و 50,000 كم';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [3000, 5000, 7000, 10000].map((km) {
                      return ActionChip(
                        label:
                            Text('${ReminderCalculator.formatNumber(km)} كم'),
                        onPressed: () => _intervalKmCtrl.text = km.toString(),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _intervalMonthsCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(
                      labelText: 'أو كل (أشهر)',
                      suffixText: 'شهر',
                    ),
                    validator: (v) {
                      final val = int.tryParse(v ?? '');
                      if (val == null || val < 1 || val > 36) {
                        return 'أدخل مدة بين 1 و 36 شهراً';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [3, 6, 9, 12].map((months) {
                      return ActionChip(
                        label: Text('$months أشهر'),
                        onPressed: () =>
                            _intervalMonthsCtrl.text = months.toString(),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _earlyDaysCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: 'تنبيه قبل الموعد (أيام)',
                          ),
                          validator: (v) {
                            final val = int.tryParse(v ?? '');
                            if (val == null || val < 0 || val > 60) {
                              return '0 - 60';
                            }
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: _earlyKmCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly
                          ],
                          decoration: const InputDecoration(
                            labelText: 'تنبيه قبل الموعد (كم)',
                          ),
                          validator: (v) {
                            final val = int.tryParse(v ?? '');
                            if (val == null || val < 0 || val > 5000) {
                              return '0 - 5000';
                            }
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    leading: const Icon(Icons.alarm),
                    title: const Text('وقت رنين التنبيه'),
                    subtitle: Text(
                      ReminderCalculator.formatTime(
                          _reminderHour, _reminderMinute),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _pickTime,
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    title: const Text('تذكير أسبوعي لتحديث العداد'),
                    subtitle: const Text(
                      'يرسل إشعاراً أسبوعياً لتحديث الكيلومترات في التطبيق',
                    ),
                    value: _weeklyCheckIn,
                    onChanged: (value) =>
                        setState(() => _weeklyCheckIn = value),
                  ),
                  const SizedBox(height: 16),
                  if (kIsWeb)
                    const _WebReminderNote()
                  else
                    OutlinedButton.icon(
                      onPressed: _testAlarm,
                      icon: const Icon(Icons.notifications_active_outlined),
                      label: const Text('تجربة التنبيه الآن'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                      ),
                    ),
                ]),
                _NumberedSection(
                    number: 4,
                    title: 'الوثائق',
                    hint: 'اختياري',
                    children: [
                      _ExpiryDateTile(
                        icon: Icons.verified_user_outlined,
                        title: 'صلاحية التأمين',
                        date: _insuranceExpiryDate,
                        onPick: () => _pickExpiryDate(
                          current: _insuranceExpiryDate,
                          onSelected: (picked) => _insuranceExpiryDate = picked,
                        ),
                        onClear: () =>
                            setState(() => _insuranceExpiryDate = null),
                      ),
                      const SizedBox(height: 10),
                      _ExpiryDateTile(
                        icon: Icons.fact_check_outlined,
                        title: 'صلاحية الفحص الفني',
                        date: _inspectionExpiryDate,
                        onPick: () => _pickExpiryDate(
                          current: _inspectionExpiryDate,
                          onSelected: (picked) =>
                              _inspectionExpiryDate = picked,
                        ),
                        onClear: () =>
                            setState(() => _inspectionExpiryDate = null),
                      ),
                      const SizedBox(height: 10),
                      _ExpiryDateTile(
                        icon: Icons.receipt_long_outlined,
                        title: 'صلاحية دمغة الجول',
                        date: _roadStampExpiryDate,
                        onPick: () => _pickExpiryDate(
                          current: _roadStampExpiryDate,
                          onSelected: (picked) => _roadStampExpiryDate = picked,
                        ),
                        onClear: () =>
                            setState(() => _roadStampExpiryDate = null),
                      ),
                    ]),
                const SizedBox(height: 4),
                FilledButton.icon(
                  onPressed: _save,
                  icon: Icon(_isEditing ? Icons.save_outlined : Icons.add),
                  label: Text(_isEditing
                      ? 'حفظ التعديلات'
                      : _w('إضافة السيارة', 'إضافة المركبة')),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                ),
                if (_isEditing && widget.onDelete != null) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: _confirmDelete,
                    style: TextButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.error,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    icon: const Icon(Icons.delete_outline),
                    label: Text(_w('حذف السيارة', 'حذف المركبة')),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FormSectionHeader extends StatelessWidget {
  const _FormSectionHeader({
    required this.title,
    required this.icon,
  });

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 20, color: colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
                color: colorScheme.primary,
              ),
        ),
      ],
    );
  }
}

class _ExpiryDateTile extends StatelessWidget {
  const _ExpiryDateTile({
    required this.icon,
    required this.title,
    required this.date,
    required this.onPick,
    required this.onClear,
  });

  final IconData icon;
  final String title;
  final DateTime? date;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ListTile(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      leading: Icon(icon),
      title: Text(title),
      subtitle: Text(
        date != null ? ReminderCalculator.formatArabicDate(date!) : 'غير محدد',
        style: date == null
            ? TextStyle(color: colorScheme.onSurfaceVariant)
            : null,
      ),
      trailing: date != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: 'مسح التاريخ',
                  icon: const Icon(Icons.close),
                  onPressed: onClear,
                ),
                const Text('تغيير'),
              ],
            )
          : const Text('تحديد'),
      onTap: onPick,
    );
  }
}

/// A numbered card of the car form («1 السيارة»، «2 الزيت والعداد» …).
class _NumberedSection extends StatelessWidget {
  const _NumberedSection({
    required this.number,
    required this.title,
    required this.children,
    this.hint,
  });

  final int number;
  final String title;
  final String? hint;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: theme.brightness == Brightness.light
            ? Colors.white
            : theme.colorScheme.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: theme.colorScheme.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$number',
                      style: TextStyle(
                        color: theme.colorScheme.onPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (hint != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      hint!,
                      style: TextStyle(
                        fontSize: 12,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 14),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

/// On the web the phone does not ring: say so, and point to the calendar.
class _WebReminderNote extends StatelessWidget {
  const _WebReminderNote();

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline, size: 18, color: muted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'في نسخة الويب لا يرنّ التنبيه: يظهر موعدك في الرئيسية حين تفتح التطبيق. '
            'لتنبيه على هاتفك اضغط «إضافة الموعد للتقويم» في الرئيسية، أو استعمل تطبيق Android.',
            style: TextStyle(fontSize: 12, color: muted, height: 1.6),
          ),
        ),
      ],
    );
  }
}
