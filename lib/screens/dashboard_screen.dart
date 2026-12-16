import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/oil_reminder_config.dart';
import '../models/platform_news_item.dart';
import '../models/user_settings.dart';
import '../services/calendar_export_service.dart';
import '../services/notification_service.dart';
import '../services/platform_news_service.dart';
import '../services/reminder_calculator.dart';
import '../widgets/car_qr_code_widget.dart';
import '../widgets/oil_combo_field.dart';
import 'custom_reminder_form_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    required this.cars,
    this.username = 'demo',
    required this.selectedIndex,
    required this.onSelectedIndexChanged,
    required this.onCarUpdated,
    required this.onEditCar,
    required this.onAddCar,
    this.customReminders = const [],
    this.notificationsEnabled = true,
    this.onUpdateReminder,
    this.onDeleteReminder,
    this.newsService,
  });

  final List<OilReminderConfig> cars;
  final String username;
  final int selectedIndex;
  final ValueChanged<int> onSelectedIndexChanged;
  final ValueChanged<OilReminderConfig> onCarUpdated;
  final ValueChanged<OilReminderConfig> onEditCar;
  final VoidCallback onAddCar;
  final List<CustomReminder> customReminders;
  final bool notificationsEnabled;
  final ValueChanged<CustomReminder>? onUpdateReminder;
  final ValueChanged<CustomReminder>? onDeleteReminder;
  final PlatformNewsService? newsService;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final CalendarExportService _calendarExport = CalendarExportService();
  late final PlatformNewsService _newsService =
      widget.newsService ?? PlatformNewsService();
  late PageController _pageController;
  bool _exporting = false;
  List<PlatformNewsItem> _publishedNews = [];
  bool _loadingNews = true;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _clampedIndex,
      viewportFraction: 0.92,
    );
    _loadPublishedNews();
  }

  Future<void> _loadPublishedNews() async {
    try {
      final news = await _newsService.loadPublishedNews();
      if (!mounted) return;
      setState(() {
        _publishedNews = news;
        _loadingNews = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingNews = false);
    }
  }

  Future<void> _openNewsDetailsDialog(PlatformNewsItem item) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return AlertDialog(
          title: Row(
            children: [
              Expanded(child: Text(item.title)),
              if (item.isPinned)
                Icon(Icons.push_pin, size: 18, color: colorScheme.primary),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Chip(
                      label: Text(item.category.arabicLabel),
                      visualDensity: VisualDensity.compact,
                    ),
                    Text(
                      ReminderCalculator.formatArabicDate(item.publishedAt),
                      style: Theme.of(dialogContext)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: colorScheme.onSurfaceVariant),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  item.body.isNotEmpty ? item.body : item.summary,
                  style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(
                        height: 1.5,
                      ),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('إغلاق'),
            ),
          ],
        );
      },
    );
  }

  int get _clampedIndex {
    if (widget.cars.isEmpty) return 0;
    return widget.selectedIndex.clamp(0, widget.cars.length - 1);
  }

  @override
  void didUpdateWidget(covariant DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cars.isNotEmpty &&
        _pageController.hasClients &&
        _pageController.page?.round() != _clampedIndex) {
      _pageController.animateToPage(
        _clampedIndex,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _showSnackBar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openUpdateOdometerDialog(OilReminderConfig config) async {
    final controller = TextEditingController(text: config.currentKm.toString());
    final formKey = GlobalKey<FormState>();

    final newKm = await showDialog<int>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('تحديث عداد ${config.carName}'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'قراءة العداد الحالية (كم)',
                    suffixText: 'كم',
                    border: OutlineInputBorder(),
                  ),
                  validator: (value) {
                    final parsed = int.tryParse(value ?? '');
                    if (parsed == null || parsed < 0) {
                      return 'أدخل رقماً صحيحاً';
                    }
                    if (parsed < config.lastChangeKm) {
                      return 'يجب أن يكون أكبر من أو يساوي ${ReminderCalculator.formatNumber(config.lastChangeKm)}';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [100, 500, 1000].map((delta) {
                    return ActionChip(
                      label: Text('+${ReminderCalculator.formatNumber(delta)}'),
                      onPressed: () {
                        final current =
                            int.tryParse(controller.text) ?? config.currentKm;
                        controller.text = (current + delta).toString();
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () {
                if (formKey.currentState?.validate() ?? false) {
                  Navigator.of(context).pop(int.parse(controller.text));
                }
              },
              child: const Text('حفظ'),
            ),
          ],
        );
      },
    );

    if (newKm == null) return;

    final updated = config.copyWith(
      currentKm: newKm,
      currentKmUpdatedAt: DateTime.now(),
    );
    widget.onCarUpdated(updated);

    final status = ReminderCalculator.evaluate(updated);
    if (widget.notificationsEnabled) {
      if (status.kmRemaining <= 0) {
        await NotificationService.instance.showImmediateAlert(
          title: 'حان موعد تغيير زيت ${updated.carName}!',
          body:
              'وصل العداد إلى ${ReminderCalculator.formatNumber(updated.currentKm)} كم وتجاوز حد التغيير (${ReminderCalculator.formatNumber(status.nextDueKm)} كم).',
        );
      } else if (status.kmRemaining <= updated.earlyWarningKm) {
        await NotificationService.instance.showImmediateAlert(
          title: 'اقترب موعد تغيير زيت ${updated.carName}',
          body:
              'تبقى ${ReminderCalculator.formatNumber(status.kmRemaining)} كم فقط على موعد تغيير الزيت القادم.',
        );
      }

      for (final reminder in widget.customReminders) {
        if (reminder.carId != updated.id ||
            !reminder.isEnabled ||
            reminder.isCompleted ||
            !reminder.usesMileage ||
            reminder.targetKm == null) {
          continue;
        }
        final remStatus = ReminderCalculator.evaluateCustomReminder(
          reminder,
          car: updated,
        );
        final remaining = remStatus.kmRemaining;
        if (remaining == null) continue;
        if (remaining <= 0) {
          await NotificationService.instance.showImmediateAlert(
            title: 'حان موعد: ${reminder.title} - ${updated.carName}',
            body:
                'وصل العداد إلى ${ReminderCalculator.formatNumber(updated.currentKm)} كم (الهدف: ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم).',
          );
        } else if (remaining <= reminder.earlyWarningKm) {
          await NotificationService.instance.showImmediateAlert(
            title: 'اقترب موعد: ${reminder.title} - ${updated.carName}',
            body:
                'تبقى ${ReminderCalculator.formatNumber(remaining)} كم على الهدف (${ReminderCalculator.formatNumber(reminder.targetKm!)} كم).',
          );
        }
      }
    }

    _showSnackBar(
      'تم تحديث عداد ${updated.carName} إلى ${ReminderCalculator.formatNumber(newKm)} كم',
    );
  }

  Future<void> _openLogOilChangeDialog(OilReminderConfig config) async {
    DateTime selectedDate = DateTime.now();
    final kmController =
        TextEditingController(text: config.currentKm.toString());
    final notesController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    String selectedOilBrand = config.lastFilledOilBrand;
    String selectedOilType = config.lastFilledOilType;
    bool oilFilterChanged = false;
    bool airFilterChanged = false;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text('تغيير زيت ${config.carName}'),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.event),
                        title: const Text('تاريخ التغيير'),
                        subtitle: Text(
                          ReminderCalculator.formatArabicDate(selectedDate),
                        ),
                        trailing: TextButton(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: context,
                              initialDate: selectedDate,
                              firstDate: DateTime(2015),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                selectedDate = picked;
                              });
                            }
                          },
                          child: const Text('تعديل'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: kmController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        decoration: const InputDecoration(
                          labelText: 'قراءة العداد عند التغيير (كم)',
                          suffixText: 'كم',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          final parsed = int.tryParse(value ?? '');
                          if (parsed == null || parsed < 0) {
                            return 'أدخل رقم عداد صحيح';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      OilComboField(
                        labelText: 'نوع الزيت (الماركة)',
                        hintText: 'اختر ماركة الزيت',
                        options: OilOptions.brands,
                        initialValue: selectedOilBrand,
                        customHintText: 'أدخل ماركة الزيت',
                        onChanged: (value) {
                          selectedOilBrand = value;
                        },
                      ),
                      const SizedBox(height: 12),
                      OilComboField(
                        labelText: 'نوع / لزوجة الزيت *',
                        hintText: 'اختر نوع / لزوجة الزيت',
                        options: OilOptions.viscosities,
                        initialValue: selectedOilType,
                        isRequired: true,
                        requiredMessage: 'يرجى اختيار نوع / لزوجة الزيت',
                        customHintText: 'أدخل نوع / لزوجة الزيت',
                        onChanged: (value) {
                          selectedOilType = value;
                        },
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'تغيير الفلاتر:',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text('فلتر الزيت'),
                        value: oilFilterChanged,
                        onChanged: (value) {
                          setDialogState(() {
                            oilFilterChanged = value ?? false;
                          });
                        },
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text('فلتر الهواء'),
                        value: airFilterChanged,
                        onChanged: (value) {
                          setDialogState(() {
                            airFilterChanged = value ?? false;
                          });
                        },
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'ملاحظات (اختياري)',
                          hintText: 'مثال: إضافة ملاحظة عن الصيانة',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    if (formKey.currentState?.validate() ?? false) {
                      Navigator.of(context).pop(true);
                    }
                  },
                  child: const Text('تأكيد وإعادة ضبط المنبه'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed != true) return;

    final changeKm = int.parse(kmController.text);
    final oilBrand = selectedOilBrand.trim();
    final oilType = selectedOilType.trim();
    final notes = notesController.text.trim();

    final entry = OilHistoryEntry(
      id: const Uuid().v4(),
      changedAt: selectedDate,
      odometerKm: changeKm,
      oilBrand: oilBrand,
      oilType: oilType,
      oilFilterChanged: oilFilterChanged,
      airFilterChanged: airFilterChanged,
      notes: notes,
    );

    final updated = config.copyWith(
      lastChangeDate: selectedDate,
      lastChangeKm: changeKm,
      currentKm: changeKm,
      currentKmUpdatedAt: DateTime.now(),
      oilBrand: oilBrand,
      oilType: oilType.isNotEmpty ? oilType : config.oilType,
      history: [entry, ...config.history],
    );

    widget.onCarUpdated(updated);
    final nextStatus = ReminderCalculator.evaluate(updated);
    _showSnackBar(
      'تم تسجيل التغيير! الموعد القادم: ${ReminderCalculator.formatArabicDate(nextStatus.nextDueDate)} أو ${ReminderCalculator.formatNumber(nextStatus.nextDueKm)} كم',
    );
  }

  Future<void> _openCustomRemindersDialog(
    OilReminderConfig car,
    List<CustomReminder> reminders,
  ) async {
    final items = [...reminders]
      ..sort((a, b) {
        final sa = ReminderCalculator.evaluateCustomReminder(a, car: car);
        final sb = ReminderCalculator.evaluateCustomReminder(b, car: car);
        final rankA = switch (sa.urgency) {
          ReminderUrgency.overdue => 0,
          ReminderUrgency.soon => 1,
          ReminderUrgency.ok => 2,
        };
        final rankB = switch (sb.urgency) {
          ReminderUrgency.overdue => 0,
          ReminderUrgency.soon => 1,
          ReminderUrgency.ok => 2,
        };
        return rankA.compareTo(rankB);
      });

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final colorScheme = Theme.of(dialogContext).colorScheme;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: Text('المنبهات المخصصة - ${car.carName}'),
              content: SizedBox(
                width: double.maxFinite,
                child: items.isEmpty
                    ? const Text('لا توجد منبهات مخصصة نشطة لهذه السيارة.')
                    : SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int i = 0; i < items.length; i++) ...[
                              if (i > 0) const SizedBox(height: 10),
                              _CustomReminderPopupItem(
                                car: car,
                                reminder: items[i],
                                colorScheme: colorScheme,
                                onMarkCompleted: widget.onUpdateReminder != null
                                    ? () {
                                        final updated = items[i]
                                            .copyWith(isCompleted: true);
                                        widget.onUpdateReminder!(updated);
                                        setDialogState(
                                            () => items.removeAt(i));
                                        if (items.isEmpty) {
                                          Navigator.of(dialogContext).pop();
                                        }
                                      }
                                    : null,
                                onEdit: widget.onUpdateReminder != null
                                    ? () async {
                                        final current = items[i];
                                        final edited =
                                            await Navigator.of(dialogContext)
                                                .push<CustomReminder>(
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CustomReminderFormScreen(
                                              cars: widget.cars,
                                              initialReminder: current,
                                            ),
                                          ),
                                        );
                                        if (edited != null) {
                                          widget.onUpdateReminder!(edited);
                                          setDialogState(
                                              () => items[i] = edited);
                                        }
                                      }
                                    : null,
                                onDelete: widget.onDeleteReminder != null
                                    ? () {
                                        final removed = items[i];
                                        widget.onDeleteReminder!(removed);
                                        setDialogState(
                                            () => items.removeAt(i));
                                        if (items.isEmpty) {
                                          Navigator.of(dialogContext).pop();
                                        }
                                      }
                                    : null,
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إغلاق'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _exportCalendar(
    BuildContext buttonContext,
    OilReminderConfig config,
  ) async {
    if (_exporting) return;

    setState(() => _exporting = true);
    try {
      final box = buttonContext.findRenderObject() as RenderBox?;
      final origin = box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size;
      await _calendarExport.exportAndShareCalendarAlarm(
        config,
        sharePositionOrigin: origin,
      );
    } catch (e) {
      _showSnackBar('تعذر تصدير ملف التقويم: $e');
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cars = widget.cars;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('لوحة التحكم'),
        actions: [
          if (cars.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Center(
                child: Text(
                  'اسحب البطاقة يميناً أو يساراً',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: cars.isEmpty
            ? SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(24),
                      child: Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                          side: BorderSide(color: colorScheme.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.directions_car_outlined,
                                size: 64,
                                color: colorScheme.primary,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'لا توجد سيارات في لوحة التحكم',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              const Text(
                                'أضف سيارة جديدة لتظهر بطاقتها هنا وتبدأ متابعة تغيير الزيت.',
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              FilledButton.icon(
                                onPressed: widget.onAddCar,
                                icon: const Icon(Icons.add),
                                label: const Text('إضافة سيارة جديدة'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _LatestNewsSection(
                      news: _publishedNews,
                      loading: _loadingNews,
                      onRefresh: _loadPublishedNews,
                      onTapItem: _openNewsDetailsDialog,
                    ),
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final hasMultiple = cars.length > 1;
                  const minPageHeight = 640.0;

                  final pageView = PageView.builder(
                    controller: _pageController,
                    itemCount: cars.length,
                    onPageChanged: widget.onSelectedIndexChanged,
                    itemBuilder: (context, index) {
                      final config = cars[index];
                      final carReminders = widget.customReminders
                          .where(
                            (r) =>
                                r.carId == config.id &&
                                r.isEnabled &&
                                !r.isCompleted,
                          )
                          .toList(growable: false);
                      return Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 6,
                        ),
                        child: Align(
                          alignment: Alignment.topCenter,
                          child: _CarDashboardCard(
                            config: config,
                            username: widget.username,
                            index: index,
                            totalCars: cars.length,
                            exporting: _exporting,
                            customReminders: carReminders,
                            onUpdateOdometer: () =>
                                _openUpdateOdometerDialog(config),
                            onLogOilChange: () =>
                                _openLogOilChangeDialog(config),
                            onExportCalendar: (btnCtx) =>
                                _exportCalendar(btnCtx, config),
                            onEditCar: () => widget.onEditCar(config),
                            onShowCustomReminders: () =>
                                _openCustomRemindersDialog(
                              config,
                              carReminders,
                            ),
                          ),
                        ),
                      );
                    },
                  );

                  final chipsBar = hasMultiple
                      ? Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                          child: SizedBox(
                            height: 40,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: cars.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, index) {
                                final selected = index == _clampedIndex;
                                return ChoiceChip(
                                  label: Text(cars[index].carName),
                                  selected: selected,
                                  onSelected: (_) => _goToPage(index),
                                );
                              },
                            ),
                          ),
                        )
                      : const SizedBox.shrink();

                  final pagerBar = hasMultiple
                      ? Padding(
                          padding: const EdgeInsets.only(bottom: 10, top: 4),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              IconButton(
                                tooltip: 'السيارة السابقة',
                                onPressed: _clampedIndex > 0
                                    ? () => _goToPage(_clampedIndex - 1)
                                    : null,
                                icon: const Icon(Icons.arrow_back),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: List.generate(cars.length, (index) {
                                  final active = index == _clampedIndex;
                                  return AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    width: active ? 20 : 8,
                                    height: 8,
                                    decoration: BoxDecoration(
                                      color: active
                                          ? colorScheme.primary
                                          : colorScheme.outlineVariant,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                  );
                                }),
                              ),
                              IconButton(
                                tooltip: 'السيارة التالية',
                                onPressed: _clampedIndex < cars.length - 1
                                    ? () => _goToPage(_clampedIndex + 1)
                                    : null,
                                icon: const Icon(Icons.arrow_forward),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink();

                  return SingleChildScrollView(
                    padding: const EdgeInsets.only(bottom: 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (hasMultiple) chipsBar,
                        SizedBox(height: minPageHeight, child: pageView),
                        if (hasMultiple) pagerBar,
                        _LatestNewsSection(
                          news: _publishedNews,
                          loading: _loadingNews,
                          onRefresh: _loadPublishedNews,
                          onTapItem: _openNewsDetailsDialog,
                        ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _CarDashboardCard extends StatelessWidget {
  const _CarDashboardCard({
    required this.config,
    required this.username,
    required this.index,
    required this.totalCars,
    required this.exporting,
    required this.customReminders,
    required this.onUpdateOdometer,
    required this.onLogOilChange,
    required this.onExportCalendar,
    required this.onEditCar,
    required this.onShowCustomReminders,
  });

  final OilReminderConfig config;
  final String username;
  final int index;
  final int totalCars;
  final bool exporting;
  final List<CustomReminder> customReminders;
  final VoidCallback onUpdateOdometer;
  final VoidCallback onLogOilChange;
  final ValueChanged<BuildContext> onExportCalendar;
  final VoidCallback onEditCar;
  final VoidCallback onShowCustomReminders;

  @override
  Widget build(BuildContext context) {
    final status = ReminderCalculator.evaluate(config);
    final colorScheme = Theme.of(context).colorScheme;
    final oilSummary = ReminderCalculator.formatOilSummary(
      config.oilBrand,
      config.oilType,
    );

    return Card(
      elevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primaryContainer,
                  foregroundColor: colorScheme.onPrimaryContainer,
                  child: const Icon(Icons.directions_car),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        config.carName,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                      ),
                      if (config.makeModelYearSummary.isNotEmpty &&
                          config.makeModelYearSummary != config.carName)
                        Text(
                          config.makeModelYearSummary,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                      if (config.plateNumber.isNotEmpty ||
                          config.vin.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            [
                              if (config.plateNumber.isNotEmpty)
                                'اللوحة: ${config.plateNumber}',
                              if (config.vin.isNotEmpty)
                                'الشاصي: ${config.vin}',
                            ].join(' • '),
                            style:
                                Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                          ),
                        ),
                      if (totalCars > 1)
                        Text(
                          'بطاقة ${index + 1} من $totalCars',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                    ],
                  ),
                ),
                CarQrCodeIconButton(
                  car: config,
                  username: username,
                ),
                IconButton(
                  tooltip: 'تعديل بيانات السيارة',
                  onPressed: onEditCar,
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
            if (oilSummary.isNotEmpty) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.secondaryContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.oil_barrel_outlined,
                        size: 16,
                        color: colorScheme.onSecondaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'الزيت: $oilSummary',
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSecondaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            _MetricProgressBox(
              icon: Icons.calendar_today_outlined,
              title: 'حسب التاريخ (كل ${config.intervalMonths} أشهر)',
              progress: null,
              primaryValue:
                  'الموعد: ${ReminderCalculator.formatArabicDate(status.nextDueDate)}',
              secondaryValue: status.daysRemaining >= 0
                  ? 'متبقي ${status.daysRemaining} يوم'
                  : 'متأخر بـ ${status.daysRemaining.abs()} يوم',
              subtitle:
                  'آخر تغيير: ${ReminderCalculator.formatArabicDate(config.lastChangeDate)}',
              isHighlighted: status.trigger == DueTrigger.date ||
                  status.trigger == DueTrigger.both,
              urgency: status.daysRemaining <= 0
                  ? ReminderUrgency.overdue
                  : (status.daysRemaining <= config.earlyWarningDays
                      ? ReminderUrgency.soon
                      : ReminderUrgency.ok),
            ),
            const SizedBox(height: 8),
            _MetricProgressBox(
              icon: Icons.speed_outlined,
              title:
                  'حسب المسافة (كل ${ReminderCalculator.formatNumber(config.intervalKm)} كم)',
              progress: status.kmProgress,
              primaryValue:
                  'المستهدف: ${ReminderCalculator.formatNumber(status.nextDueKm)} كم',
              secondaryValue: status.kmRemaining >= 0
                  ? 'متبقي ${ReminderCalculator.formatNumber(status.kmRemaining)} كم'
                  : 'تجاوز بـ ${ReminderCalculator.formatNumber(status.kmRemaining.abs())} كم',
              subtitle:
                  'العداد الحالي: ${ReminderCalculator.formatNumber(config.currentKm)} كم',
              isHighlighted: status.trigger == DueTrigger.mileage ||
                  status.trigger == DueTrigger.both,
              urgency: status.kmRemaining <= 0
                  ? ReminderUrgency.overdue
                  : (status.kmRemaining <= config.earlyWarningKm
                      ? ReminderUrgency.soon
                      : ReminderUrgency.ok),
              actionLabel: 'تحديث قراءة العداد',
              actionIcon: Icons.speed,
              onAction: onUpdateOdometer,
            ),
            if (config.hasDocumentDates) ...[
              const SizedBox(height: 8),
              _DocumentValidityRowBar(config: config),
            ],
            if (customReminders.isNotEmpty) ...[
              const SizedBox(height: 8),
              _CustomRemindersSummaryBanner(
                car: config,
                reminders: customReminders,
                onTap: onShowCustomReminders,
              ),
            ],
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: onLogOilChange,
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('تم تغيير الزيت الآن'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(40),
              ),
            ),
            const SizedBox(height: 6),
            Builder(
              builder: (buttonContext) {
                return OutlinedButton.icon(
                  onPressed:
                      exporting ? null : () => onExportCalendar(buttonContext),
                  icon: exporting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.calendar_month_outlined),
                  label: const Text('إضافة منبه للتقويم (.ics)'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(38),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            Text(
              'التنبيه مجدول الساعة ${ReminderCalculator.formatTime(config.reminderHour, config.reminderMinute)}'
              '${config.earlyWarningDays > 0 ? ' • وتنبيه مسبق قبل الموعد بـ ${config.earlyWarningDays} أيام' : ''}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricProgressBox extends StatelessWidget {
  const _MetricProgressBox({
    required this.icon,
    required this.title,
    required this.progress,
    required this.primaryValue,
    required this.secondaryValue,
    required this.subtitle,
    required this.isHighlighted,
    required this.urgency,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final double? progress;
  final String primaryValue;
  final String secondaryValue;
  final String subtitle;
  final bool isHighlighted;
  final ReminderUrgency urgency;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final barColor = switch (urgency) {
      ReminderUrgency.ok => const Color(0xFF15804B),
      ReminderUrgency.soon => const Color(0xFFD97706),
      ReminderUrgency.overdue => const Color(0xFFDC2626),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlighted
              ? barColor.withValues(alpha: 0.5)
              : colorScheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: barColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              Text(
                secondaryValue,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: barColor,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ],
          ),
          if (progress != null) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                color: barColor,
                backgroundColor: barColor.withValues(alpha: 0.15),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  primaryValue,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  subtitle,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton.tonalIcon(
                onPressed: onAction,
                icon: Icon(actionIcon ?? Icons.speed, size: 16),
                label: Text(actionLabel!),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  textStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DocumentValidityRowBar extends StatelessWidget {
  const _DocumentValidityRowBar({required this.config});

  final OilReminderConfig config;

  @override
  Widget build(BuildContext context) {
    final items = <({String tooltip, IconData icon, DateTime date})>[
      if (config.insuranceExpiryDate != null)
        (
          tooltip: 'التأمين',
          icon: Icons.verified_user_outlined,
          date: config.insuranceExpiryDate!,
        ),
      if (config.inspectionExpiryDate != null)
        (
          tooltip: 'الفحص الفني',
          icon: Icons.fact_check_outlined,
          date: config.inspectionExpiryDate!,
        ),
      if (config.roadStampExpiryDate != null)
        (
          tooltip: 'دمغة الجول',
          icon: Icons.receipt_long_outlined,
          date: config.roadStampExpiryDate!,
        ),
    ];

    return Row(
      children: [
        for (int i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _DocumentValidityPill(
              tooltip: items[i].tooltip,
              icon: items[i].icon,
              date: items[i].date,
            ),
          ),
        ],
      ],
    );
  }
}

class _DocumentValidityPill extends StatelessWidget {
  const _DocumentValidityPill({
    required this.tooltip,
    required this.icon,
    required this.date,
  });

  final String tooltip;
  final IconData icon;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final info = ReminderCalculator.evaluateDocumentValidity(date);
    final (Color bg, Color fg, String daysText) = switch (info.status) {
      DocumentExpiryStatus.valid => (
          const Color(0xFFE7F6EE),
          const Color(0xFF0F6B3D),
          'باقي ${info.daysRemaining} يوم',
        ),
      DocumentExpiryStatus.expiringSoon => (
          const Color(0xFFFFF4E0),
          const Color(0xFF9A5B00),
          info.daysRemaining == 0
              ? 'ينتهي اليوم'
              : 'باقي ${info.daysRemaining} يوم',
        ),
      DocumentExpiryStatus.expired => (
          const Color(0xFFFDECEC),
          const Color(0xFFB3261E),
          'منتهي ${info.daysRemaining.abs()} يوم',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            tooltip,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: fg,
              fontSize: 11,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  daysText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CustomRemindersSummaryBanner extends StatelessWidget {
  const _CustomRemindersSummaryBanner({
    required this.car,
    required this.reminders,
    this.onTap,
  });

  final OilReminderConfig car;
  final List<CustomReminder> reminders;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    int overdueCount = 0;
    int soonCount = 0;

    for (final reminder in reminders) {
      final status = ReminderCalculator.evaluateCustomReminder(
        reminder,
        car: car,
      );
      if (status.urgency == ReminderUrgency.overdue) {
        overdueCount++;
      } else if (status.urgency == ReminderUrgency.soon) {
        soonCount++;
      }
    }

    final (Color bg, Color fg, String summary) = overdueCount > 0
        ? (
            const Color(0xFFFDECEC),
            const Color(0xFFB3261E),
            'منبهات مخصصة: $overdueCount مستحق الآن',
          )
        : soonCount > 0
            ? (
                const Color(0xFFFFF4E0),
                const Color(0xFF9A5B00),
                'منبهات مخصصة: $soonCount يقترب موعده',
              )
            : (
                colorScheme.surfaceContainerHighest,
                colorScheme.onSurfaceVariant,
                'منبهات مخصصة نشطة: ${reminders.length}',
              );

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Icon(Icons.notifications_active_outlined, size: 16, color: fg),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (onTap != null)
              Icon(Icons.chevron_right, size: 18, color: fg),
          ],
        ),
      ),
    );
  }
}

class _CustomReminderPopupItem extends StatelessWidget {
  const _CustomReminderPopupItem({
    required this.car,
    required this.reminder,
    required this.colorScheme,
    this.onMarkCompleted,
    this.onEdit,
    this.onDelete,
  });

  final OilReminderConfig car;
  final CustomReminder reminder;
  final ColorScheme colorScheme;
  final VoidCallback? onMarkCompleted;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final status = ReminderCalculator.evaluateCustomReminder(
      reminder,
      car: car,
    );
    final (Color badgeBg, Color badgeFg, String badgeText) =
        switch (status.urgency) {
      ReminderUrgency.ok => (
          const Color(0xFFE7F6EE),
          const Color(0xFF0F6B3D),
          'نشط',
        ),
      ReminderUrgency.soon => (
          const Color(0xFFFFF4E0),
          const Color(0xFF9A5B00),
          'اقترب الموعد',
        ),
      ReminderUrgency.overdue => (
          const Color(0xFFFDECEC),
          const Color(0xFFB3261E),
          'حان الموعد',
        ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  reminder.title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  badgeText,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'النوع: ${reminder.trigger.arabicLabel}',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          if (reminder.usesMileage && reminder.targetKm != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.speed_outlined, size: 15),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status.kmRemaining != null
                        ? (status.kmRemaining! >= 0
                            ? 'العداد المستهدف: ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم • متبقي ${ReminderCalculator.formatNumber(status.kmRemaining!)} كم'
                            : 'العداد المستهدف: ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم • تجاوز بـ ${ReminderCalculator.formatNumber(status.kmRemaining!.abs())} كم')
                        : 'العداد المستهدف: ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          if (reminder.usesDate && reminder.targetDate != null) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(Icons.calendar_today_outlined, size: 15),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    status.daysRemaining != null
                        ? (status.daysRemaining! >= 0
                            ? 'الموعد: ${ReminderCalculator.formatArabicDate(reminder.targetDate!)} • متبقي ${status.daysRemaining} يوم (${ReminderCalculator.formatTime(reminder.reminderHour, reminder.reminderMinute)})'
                            : 'الموعد: ${ReminderCalculator.formatArabicDate(reminder.targetDate!)} • متأخر بـ ${status.daysRemaining!.abs()} يوم')
                        : 'الموعد: ${ReminderCalculator.formatArabicDate(reminder.targetDate!)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ],
          if (reminder.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'ملاحظات: ${reminder.notes}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
          if (onMarkCompleted != null || onEdit != null || onDelete != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                if (onMarkCompleted != null)
                  TextButton.icon(
                    onPressed: onMarkCompleted,
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('تم التنفيذ'),
                  ),
                if (onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('تعديل'),
                  ),
                const Spacer(),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'حذف المنبه',
                    icon: const Icon(Icons.delete_outline, size: 20),
                    color: colorScheme.error,
                    onPressed: onDelete,
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LatestNewsSection extends StatelessWidget {
  const _LatestNewsSection({
    required this.news,
    required this.loading,
    required this.onRefresh,
    required this.onTapItem,
  });

  final List<PlatformNewsItem> news;
  final bool loading;
  final VoidCallback onRefresh;
  final ValueChanged<PlatformNewsItem> onTapItem;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.campaign_outlined, color: colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'آخر الأخبار',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'تحديث الأخبار',
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (news.isEmpty)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'لا توجد أخبار منشورة حالياً.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            ...news.map((item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: item.isPinned
                          ? colorScheme.primary.withValues(alpha: 0.45)
                          : colorScheme.outlineVariant,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onTapItem(item),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colorScheme.secondaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  item.category.arabicLabel,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelSmall
                                      ?.copyWith(
                                        color: colorScheme.onSecondaryContainer,
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ),
                              if (item.isPinned) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.push_pin,
                                  size: 14,
                                  color: colorScheme.primary,
                                ),
                              ],
                              const Spacer(),
                              Text(
                                ReminderCalculator.formatArabicDate(
                                  item.publishedAt,
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.title,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(fontWeight: FontWeight.bold),
                          ),
                          if (item.summary.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              item.summary,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
