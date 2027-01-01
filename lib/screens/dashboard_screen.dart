import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import '../models/oil_reminder_config.dart';
import '../models/platform_news_item.dart';
import '../models/user_settings.dart';
import '../services/calendar_export_service.dart';
import '../services/notification_service.dart';
import '../services/photo_service.dart';
import '../services/platform_news_service.dart';
import '../services/reminder_calculator.dart';
import '../features/workshop/services/customer_workshop.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../theme/addad_theme.dart';
import '../widgets/addad_brand.dart';
import '../widgets/car_qr_code_widget.dart';
import '../widgets/oil_combo_field.dart';
import '../widgets/photo_attach_button.dart';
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
    this.greetingName,
    this.onOpenMyWorkshop,
    this.workshopStorage,
    this.workshopViewFor,
    this.showHeader = true,
    this.showCarChips = true,
    this.footer,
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

  /// Shown as «أهلاً، …» in the header.
  final String? greetingName;

  /// Opens the «ورشتي» tab from the workshop shortcut under the car card.
  final VoidCallback? onOpenMyWorkshop;
  final WorkshopStorageService? workshopStorage;

  /// What «ورشتي» shows for a car; defaults to the car's local history.
  final CustomerWorkshopView Function(OilReminderConfig car)? workshopViewFor;

  /// The fleet's vehicle page shows one car under its own app bar: no logo
  /// header, no car chips, and [footer] in place of the news.
  final bool showHeader;
  final bool showCarChips;
  final Widget? footer;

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
      viewportFraction: 1,
    );
    if (widget.footer == null) _loadPublishedNews();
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
      _animateTo(_clampedIndex);
    }
  }

  /// True while the page is moved by code. The pages it passes on the way
  /// must not be reported as the user's choice, or each one would restart the
  /// animation towards itself.
  bool _movingByCode = false;

  Future<void> _animateTo(int index) async {
    _movingByCode = true;
    try {
      await _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } finally {
      _movingByCode = false;
    }
    if (mounted && index != widget.selectedIndex) {
      widget.onSelectedIndexChanged(index);
    }
  }

  void _onPageChanged(int index) {
    if (_movingByCode) return;
    widget.onSelectedIndexChanged(index);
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
    final result = await showModalBottomSheet<_OdometerResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _OdometerSheet(config: config),
    );

    if (result == null) return;
    final newKm = result.km;
    final photoPath = await _uploadPhoto(result.photo);

    final updated = config.copyWith(
      currentKm: newKm,
      currentKmUpdatedAt: DateTime.now(),
      odometerPhotoPath: photoPath,
      odometerPhotoKm: photoPath == null ? null : newKm,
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

  /// Uploads an attached photo; null when there is none or it failed (the
  /// record is saved without it, and the person is told).
  Future<String?> _uploadPhoto(Uint8List? bytes) async {
    if (bytes == null) return null;
    try {
      return await PhotoService.instance.upload(bytes);
    } catch (e) {
      debugPrint('Dashboard: photo not uploaded: $e');
      _showSnackBar('حُفظ السجل بدون الصورة: تعذّر رفعها. تأكد من الاتصال.');
      return null;
    }
  }

  Future<void> _openLogOilChangeDialog(OilReminderConfig config) async {
    final result = await Navigator.of(context).push<_OilChangeResult>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _OilChangePage(config: config),
      ),
    );
    if (result == null) return;

    final selectedDate = result.date;
    final changeKm = result.km;
    final receiptPath = await _uploadPhoto(result.photo);
    final oilBrand = result.oilBrand.trim();
    final oilType = result.oilType.trim();

    final entry = OilHistoryEntry(
      id: const Uuid().v4(),
      changedAt: selectedDate,
      odometerKm: changeKm,
      oilBrand: oilBrand,
      oilType: oilType,
      oilFilterChanged: result.oilFilter,
      airFilterChanged: result.airFilter,
      notes: result.notes.trim(),
      costLyd: result.costLyd,
      workshopName: result.placeName.trim(),
      receiptImagePath: receiptPath,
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
    final items = [...reminders]..sort((a, b) {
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
                                        setDialogState(() => items.removeAt(i));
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
                                        setDialogState(() => items.removeAt(i));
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
      final origin =
          box == null ? null : box.localToGlobal(Offset.zero) & box.size;
      await _calendarExport.exportAndShareCalendarAlarm(
        config,
        sharePositionOrigin: origin,
      );
    } catch (e) {
      _showSnackBar('تعذر تصدير ملف التقويم. حاول مرة أخرى.');
    } finally {
      if (mounted) {
        setState(() => _exporting = false);
      }
    }
  }

  void _goToPage(int index) {
    if (!_pageController.hasClients) return;
    _animateTo(index);
  }

  @override
  Widget build(BuildContext context) {
    final cars = widget.cars;
    final theme = Theme.of(context);
    final name = widget.greetingName?.trim() ?? '';

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          AddadLogo(
            size: 30,
            arcColor: theme.colorScheme.primary,
            dropColor: theme.colorScheme.primary,
          ),
          const SizedBox(width: 8),
          Text(
            'عدّاد',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.primary,
            ),
          ),
          const Spacer(),
          if (name.isNotEmpty)
            Text(
              'أهلاً، ${name.split(' ').first}',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );

    final news = _LatestNewsSection(
      news: _publishedNews,
      loading: _loadingNews,
      onRefresh: _loadPublishedNews,
      onTapItem: _openNewsDetailsDialog,
    );

    if (cars.isEmpty) {
      return Scaffold(
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              header,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _EmptyHome(onAddCar: widget.onAddCar),
              ),
              const SizedBox(height: 8),
              news,
            ],
          ),
        ),
      );
    }

    final hasMultiple = cars.length > 1;
    final selected = cars[_clampedIndex];
    final selectedView = widget.workshopViewFor?.call(selected) ??
        CustomerWorkshopView.resolve(selected, null);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.showHeader) header,
              if (widget.showCarChips)
                SizedBox(
                  height: 40,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: cars.length + 1,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      if (index == cars.length) {
                        return Tooltip(
                          message: 'إضافة سيارة',
                          child: InkResponse(
                            onTap: widget.onAddCar,
                            radius: 24,
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border:
                                    Border.all(color: const Color(0xFF9FB0AE)),
                              ),
                              child: Icon(Icons.add,
                                  size: 20, color: theme.colorScheme.primary),
                            ),
                          ),
                        );
                      }
                      final isSelected = index == _clampedIndex;
                      return ChoiceChip(
                        label: Text(cars[index].carName),
                        selected: isSelected,
                        showCheckmark: false,
                        selectedColor: theme.colorScheme.primary,
                        labelStyle: TextStyle(
                          color: isSelected
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurface,
                          fontWeight:
                              isSelected ? FontWeight.w500 : FontWeight.w400,
                        ),
                        side: isSelected ? BorderSide.none : null,
                        onSelected: (_) => _goToPage(index),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 14),
              _AutoHeightPageView(
                controller: _pageController,
                itemCount: cars.length,
                onPageChanged: _onPageChanged,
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
                    // Bottom room for the card's shadow inside the PageView.
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: _CarDashboardCard(
                      config: config,
                      username: widget.username,
                      exporting: _exporting,
                      customReminders: carReminders,
                      onUpdateOdometer: () => _openUpdateOdometerDialog(config),
                      onLogOilChange: () => _openLogOilChangeDialog(config),
                      onExportCalendar: (btnCtx) =>
                          _exportCalendar(btnCtx, config),
                      onEditCar: () => widget.onEditCar(config),
                      onShowCustomReminders: () =>
                          _openCustomRemindersDialog(config, carReminders),
                      onCarUpdated: widget.onCarUpdated,
                    ),
                  );
                },
              ),
              if (hasMultiple)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Semantics(
                    label: 'السيارة ${_clampedIndex + 1} من ${cars.length}',
                    excludeSemantics: true,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(cars.length, (index) {
                        final active = index == _clampedIndex;
                        return AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: active ? 20 : 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: active
                                ? theme.colorScheme.primary
                                : const Color(0xFFC3CFCD),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              for (final pending in selectedView.pending)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Material(
                    color: AddadColors.statusSoonBg,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: widget.onOpenMyWorkshop,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        child: Row(
                          children: [
                            const Icon(Icons.swap_horiz,
                                color: AddadColors.statusSoonText),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                '«${pending.workshop.shopName}» تطلب ربط سيارتك بها',
                                style: const TextStyle(
                                  color: AddadColors.statusSoonText,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const Icon(Icons.chevron_left,
                                color: AddadColors.statusSoonText),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              if (selectedView.link case final link?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: _WorkshopLinkTile(
                    key: ValueKey('ws-${selected.id}-${link.workshopId}'),
                    link: link,
                    view: selectedView,
                    storage: widget.workshopStorage,
                    onTap: widget.onOpenMyWorkshop,
                  ),
                ),
              const SizedBox(height: 4),
              widget.footer ?? news,
            ],
          ),
        ),
      ),
    );
  }
}

/// A [PageView] as tall as its current page, so the card never clips or
/// leaves a gap when one car has more rows than another.
class _AutoHeightPageView extends StatefulWidget {
  const _AutoHeightPageView({
    required this.controller,
    required this.itemCount,
    required this.itemBuilder,
    required this.onPageChanged,
  });

  final PageController controller;
  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;
  final ValueChanged<int> onPageChanged;

  @override
  State<_AutoHeightPageView> createState() => _AutoHeightPageViewState();
}

class _AutoHeightPageViewState extends State<_AutoHeightPageView> {
  final Map<int, double> _heights = {};
  late int _page = widget.controller.initialPage;

  double get _height => _heights[_page] ?? _heights.values.fold(0.0, math.max);

  @override
  Widget build(BuildContext context) {
    final height = _height;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      height: height == 0 ? 560 : height,
      child: PageView.builder(
        controller: widget.controller,
        itemCount: widget.itemCount,
        onPageChanged: (index) {
          setState(() => _page = index);
          widget.onPageChanged(index);
        },
        itemBuilder: (context, index) => OverflowBox(
          minHeight: 0,
          maxHeight: double.infinity,
          alignment: Alignment.topCenter,
          child: _SizeReporter(
            onSize: (size) {
              if (_heights[index] == size.height) return;
              setState(() => _heights[index] = size.height);
            },
            child: widget.itemBuilder(context, index),
          ),
        ),
      ),
    );
  }
}

class _SizeReporter extends SingleChildRenderObjectWidget {
  const _SizeReporter({required this.onSize, required super.child});

  final ValueChanged<Size> onSize;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSizeReporter(onSize);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderSizeReporter renderObject,
  ) {
    renderObject.onSize = onSize;
  }
}

class _RenderSizeReporter extends RenderProxyBox {
  _RenderSizeReporter(this.onSize);

  ValueChanged<Size> onSize;
  Size? _last;

  @override
  void performLayout() {
    super.performLayout();
    if (size != _last) {
      _last = size;
      final reported = size;
      WidgetsBinding.instance.addPostFrameCallback((_) => onSize(reported));
    }
  }
}

class _EmptyHome extends StatelessWidget {
  const _EmptyHome({required this.onAddCar});

  final VoidCallback onAddCar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget benefit(IconData icon, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFFE0EBEA),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: AddadColors.petrol),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Column(
              children: [
                AddadLogo(
                  size: 64,
                  arcColor: theme.colorScheme.primary,
                  dropColor: AddadColors.gold,
                ),
                const SizedBox(height: 14),
                Text(
                  'أضف سيارتك الأولى',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'نحتاج الماركة والعداد الحالي وتاريخ آخر تغيير زيت فقط. '
                  'الباقي اختياري.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.7,
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                    ),
                    onPressed: onAddCar,
                    icon: const Icon(Icons.add),
                    label: const Text('إضافة سيارة'),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  'ماذا ستحصل عليه',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              benefit(Icons.notifications_active_outlined,
                  'تنبيه قبل موعد الزيت، بالكيلومتر أو بالتاريخ'),
              benefit(Icons.verified_user_outlined,
                  'متابعة التأمين والفحص الفني ودمغة الجول'),
              benefit(Icons.receipt_long_outlined,
                  'سجل صيانة ومصاريف كامل لسيارتك'),
            ],
          ),
        ),
      ],
    );
  }
}

class _CarDashboardCard extends StatelessWidget {
  const _CarDashboardCard({
    required this.config,
    required this.username,
    required this.exporting,
    required this.customReminders,
    required this.onUpdateOdometer,
    required this.onLogOilChange,
    required this.onExportCalendar,
    required this.onEditCar,
    required this.onShowCustomReminders,
    this.onCarUpdated,
  });

  final ValueChanged<OilReminderConfig>? onCarUpdated;
  final OilReminderConfig config;
  final String username;
  final bool exporting;
  final List<CustomReminder> customReminders;
  final VoidCallback onUpdateOdometer;
  final VoidCallback onLogOilChange;
  final ValueChanged<BuildContext> onExportCalendar;
  final VoidCallback onEditCar;
  final VoidCallback onShowCustomReminders;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Shown with «تقريبي» when the owner has not updated the odometer lately.
    final estimate = ReminderCalculator.estimateOdometer(config);
    final status = ReminderCalculator.evaluate(
      estimate.isEstimate ? config.copyWith(currentKm: estimate.km) : config,
    );
    final oilSummary = ReminderCalculator.formatOilSummary(
      config.oilBrand,
      config.oilType,
    );
    final subtitle = config.makeModelYearSummary;

    Widget tag(String text, {bool gold = false, IconData? icon}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
          decoration: BoxDecoration(
            color: gold ? AddadColors.goldBg : const Color(0xFFEEF2F1),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: const Color(0xFF7A5108)),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  text,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: gold
                        ? const Color(0xFF7A5108)
                        : const Color(0xFF3E5254),
                  ),
                ),
              ),
            ],
          ),
        );

    Widget squareButton(String tooltip, IconData icon, VoidCallback onTap) =>
        Tooltip(
          message: tooltip,
          child: Material(
            color: const Color(0xFFEEF2F1),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 44,
                child: Icon(icon, size: 22, color: AddadColors.petrol),
              ),
            ),
          ),
        );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? Colors.white
            : theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(color: Color(0xFFD3DDDB), offset: Offset(0, 1)),
          BoxShadow(
            color: Color(0x0F0E3B43),
            offset: Offset(0, 8),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      config.carName,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle.isNotEmpty && subtitle != config.carName)
                      Text(
                        subtitle,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (config.plateNumber.isNotEmpty)
                          tag('اللوحة \u2066${config.plateNumber.trim()}\u2069'),
                        if (config.plateNumber.isEmpty && config.vin.isNotEmpty)
                          tag('الشاصي ${config.vin}'),
                        if (oilSummary.isNotEmpty)
                          tag(oilSummary,
                              gold: true, icon: Icons.water_drop_outlined),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              squareButton(
                'عرض رمز QR للسيارة',
                Icons.qr_code_2,
                () => showCarQrCodeDialog(
                  context,
                  car: config,
                  username: username,
                  onCarUpdated: onCarUpdated,
                ),
              ),
              const SizedBox(width: 6),
              squareButton(
                  'تعديل بيانات السيارة', Icons.edit_outlined, onEditCar),
            ],
          ),
          const SizedBox(height: 14),
          _NextChangePanel(
            config: config,
            estimate: estimate,
            status: status,
            onUpdateOdometer: onUpdateOdometer,
          ),
          if (config.hasDocumentDates) ...[
            const SizedBox(height: 14),
            _DocumentValidityRowBar(config: config),
          ],
          if (customReminders.isNotEmpty) ...[
            const SizedBox(height: 14),
            _CustomRemindersSummaryBanner(
              car: config,
              reminders: customReminders,
              onTap: onShowCustomReminders,
            ),
          ],
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onLogOilChange,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('تم تغيير الزيت الآن'),
          ),
          const SizedBox(height: 4),
          Builder(
            builder: (buttonContext) => TextButton.icon(
              onPressed:
                  exporting ? null : () => onExportCalendar(buttonContext),
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                foregroundColor: theme.colorScheme.primary,
              ),
              icon: exporting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.calendar_month_outlined, size: 20),
              label: const Text('إضافة الموعد للتقويم'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The petrol panel: odometer arc, distance and date lines, update button.
class _NextChangePanel extends StatelessWidget {
  const _NextChangePanel({
    required this.config,
    required this.estimate,
    required this.status,
    required this.onUpdateOdometer,
  });

  final OilReminderConfig config;
  final OdometerEstimate estimate;
  final ReminderStatus status;
  final VoidCallback onUpdateOdometer;

  @override
  Widget build(BuildContext context) {
    const muted = Color(0xFF9FB8B6);
    const light = AddadColors.surface;
    final km = status.kmRemaining;
    final days = status.daysRemaining;
    final dateLine = days >= 0
        ? 'باقٍ ${arabicDays(days)} · ${ReminderCalculator.formatArabicDate(status.nextDueDate)}'
        : 'متأخر ${arabicDays(days)} · ${ReminderCalculator.formatArabicDate(status.nextDueDate)}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AddadColors.petrol,
        borderRadius: BorderRadius.circular(20),
      ),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: light, fontSize: 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('تغيير الزيت القادم',
                      style: TextStyle(color: muted)),
                ),
                StatusBadge(urgency: status.urgency),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                OdometerGauge(
                  width: 118,
                  height: 100,
                  progress: status.kmProgress,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        ReminderCalculator.formatNumber(km.abs()),
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                          height: 1.1,
                        ),
                      ),
                      Text(
                        [
                          km >= 0 ? 'كم متبقية' : 'كم متأخرة',
                          if (estimate.isEstimate) 'تقريبي',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in <Widget>[
                        Text(
                          'حسب المسافة · كل ${ReminderCalculator.formatNumber(config.intervalKm)} كم',
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 2),
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: estimate.isEstimate
                                  ? 'العداد تقريباً ${ReminderCalculator.formatNumber(estimate.km)} '
                                  : 'العداد ${ReminderCalculator.formatNumber(config.currentKm)} ',
                            ),
                            // Readex Pro has no arrow glyph; arrow_forward points
                            // left in RTL, towards the target.
                            const WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Icon(Icons.arrow_forward,
                                  size: 14, color: muted),
                            ),
                            TextSpan(
                              text:
                                  ' ${ReminderCalculator.formatNumber(status.nextDueKm)}',
                            ),
                          ]),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(height: 1, color: Color(0x24F3F6F5)),
                        ),
                        Text(
                          'حسب التاريخ · كل ${config.intervalMonths} أشهر',
                          style: const TextStyle(color: muted),
                        ),
                        const SizedBox(height: 2),
                        Text(dateLine),
                      ])
                        line is Padding
                            ? line
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: line,
                              ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: onUpdateOdometer,
              style: OutlinedButton.styleFrom(
                foregroundColor: light,
                side: const BorderSide(color: Color(0x47F3F6F5)),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.speed, size: 20),
              label: const Text('تحديث قراءة العداد'),
            ),
          ],
        ),
      ),
    );
  }
}

/// «ورشتي» shortcut under the car card, with loyalty progress.
class _WorkshopLinkTile extends StatefulWidget {
  const _WorkshopLinkTile({
    super.key,
    required this.link,
    required this.view,
    this.storage,
    this.onTap,
  });

  final CustomerWorkshopLink link;
  final CustomerWorkshopView view;
  final WorkshopStorageService? storage;
  final VoidCallback? onTap;

  @override
  State<_WorkshopLinkTile> createState() => _WorkshopLinkTileState();
}

class _WorkshopLinkTileState extends State<_WorkshopLinkTile> {
  LoyaltyCardProgress? _progress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rules = widget.view.rules ??
        await (widget.storage ?? WorkshopStorageService())
            .loadLoyaltyRules(widget.link.workshopId);
    if (!mounted) return;
    setState(() {
      _progress = LoyaltyCardProgress.build(
        rules: rules,
        completedVisits: widget.view.visitCount,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = _progress;
    final name = widget.link.workshopName;
    return Material(
      color: theme.brightness == Brightness.light
          ? Colors.white
          : theme.colorScheme.surfaceContainerHigh,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AddadColors.petrol,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  name.characters.first,
                  style: const TextStyle(
                    color: AddadColors.gold,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ورشتي · $name',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (p != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          for (var i = 0; i < math.min(p.slots, 8); i++)
                            Container(
                              width: 10,
                              height: 10,
                              margin: const EdgeInsetsDirectional.only(end: 4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: i < p.filled ? AddadColors.gold : null,
                                border: i < p.filled
                                    ? null
                                    : Border.all(
                                        color: const Color(0xFFC9A65A),
                                        width: 1.5,
                                      ),
                              ),
                            ),
                          const SizedBox(width: 2),
                          Flexible(
                            child: Text(
                              'بقيت ${arabicVisitCount(p.remaining)} على ${p.rule.rewardSummary}',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF7A5108),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.chevron_left,
                  color: theme.colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentValidityRowBar extends StatelessWidget {
  const _DocumentValidityRowBar({required this.config});

  final OilReminderConfig config;

  @override
  Widget build(BuildContext context) {
    final items = <({String title, DateTime date})>[
      if (config.insuranceExpiryDate != null)
        (
          title: 'التأمين',
          date: config.insuranceExpiryDate!,
        ),
      if (config.inspectionExpiryDate != null)
        (
          title: 'الفحص الفني',
          date: config.inspectionExpiryDate!,
        ),
      if (config.roadStampExpiryDate != null)
        (
          title: 'دمغة الجول',
          date: config.roadStampExpiryDate!,
        ),
    ];

    return Semantics(
      label: 'صلاحية الوثائق',
      container: true,
      child: Row(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: _DocumentValidityPill(
                title: items[i].title,
                date: items[i].date,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DocumentValidityPill extends StatelessWidget {
  const _DocumentValidityPill({
    required this.title,
    required this.date,
  });

  final String title;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final info = ReminderCalculator.evaluateDocumentValidity(date);
    final days = info.daysRemaining;
    final (Color bg, Color fg, String daysText) = switch (info.status) {
      DocumentExpiryStatus.valid => (
          AddadColors.statusGoodBg,
          const Color(0xFF165E3A),
          'باقٍ ${arabicDays(days)}',
        ),
      DocumentExpiryStatus.expiringSoon => (
          AddadColors.statusSoonBg,
          AddadColors.statusSoonText,
          days == 0 ? 'تنتهي اليوم' : 'باقٍ ${arabicDays(days)}',
        ),
      DocumentExpiryStatus.expired => (
          AddadColors.statusLateBg,
          const Color(0xFF9C1F18),
          'منتهية منذ ${arabicDays(days)}',
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg, fontSize: 12),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              daysText,
              maxLines: 1,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: fg,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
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
            if (onTap != null) Icon(Icons.chevron_right, size: 18, color: fg),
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
          if (onMarkCompleted != null ||
              onEdit != null ||
              onDelete != null) ...[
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

/// «تحديث قراءة العداد»: the new reading with a live view of what it means.
class _OdometerSheet extends StatefulWidget {
  const _OdometerSheet({required this.config});

  final OilReminderConfig config;

  @override
  State<_OdometerSheet> createState() => _OdometerSheetState();
}

class _OdometerSheetState extends State<_OdometerSheet> {
  late final TextEditingController _ctrl =
      TextEditingController(text: widget.config.currentKm.toString());
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _add(int delta) {
    final current = int.tryParse(_ctrl.text) ?? widget.config.currentKm;
    _ctrl.text = (current + delta).toString();
  }

  Uint8List? _photo;

  void _save() {
    if (_formKey.currentState?.validate() ?? false) {
      Navigator.of(context)
          .pop(_OdometerResult(km: int.parse(_ctrl.text), photo: _photo));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = widget.config;
    final muted = theme.colorScheme.onSurfaceVariant;
    final entered = int.tryParse(_ctrl.text);
    final daysAgo = DateTime.now().difference(config.currentKmUpdatedAt).inDays;
    final lastLine = daysAgo <= 0 ? 'اليوم' : 'قبل ${arabicDays(daysAgo)}';
    final preview = entered == null || entered < config.lastChangeKm
        ? null
        : ReminderCalculator.evaluate(config.copyWith(currentKm: entered));
    final delta = entered == null ? 0 : entered - config.currentKm;
    final entersWarning = preview != null &&
        preview.kmRemaining > 0 &&
        preview.kmRemaining <= config.earlyWarningKm &&
        (config.lastChangeKm + config.intervalKm - config.currentKm) >
            config.earlyWarningKm;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'تحديث قراءة العداد',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                          Text(
                            '${config.carName} · آخر قراءة '
                            '${ReminderCalculator.formatNumber(config.currentKm)} كم $lastLine',
                            style: TextStyle(fontSize: 13, color: muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _ctrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofocus: true,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 28, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(
                    labelText: 'القراءة الحالية (كم)',
                    suffixText: 'كم',
                  ),
                  onFieldSubmitted: (_) => _save(),
                  validator: (value) {
                    final error = OilReminderConfig.odometerError(value);
                    if (error != null) return error;
                    final parsed = int.parse(value!.trim());
                    if (parsed < config.lastChangeKm) {
                      return 'يجب أن يكون أكبر من أو يساوي ${ReminderCalculator.formatNumber(config.lastChangeKm)}';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    for (final d in const [100, 500, 1000]) ...[
                      if (d != 100) const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 44),
                          ),
                          onPressed: () => _add(d),
                          child: Text(
                            '+${ReminderCalculator.formatNumber(d)}',
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                if (preview != null) ...[
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: true,
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: theme.brightness == Brightness.light
                            ? const Color(0xFFF7F9F8)
                            : theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'مسافة منذ آخر قراءة',
                                  style: TextStyle(fontSize: 13, color: muted),
                                ),
                              ),
                              Text(
                                '${delta >= 0 ? '+' : '−'}${ReminderCalculator.formatNumber(delta.abs())} كم',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  preview.kmRemaining >= 0
                                      ? 'باقٍ على تغيير الزيت'
                                      : 'تجاوزت موعد التغيير بـ',
                                  style: TextStyle(fontSize: 13, color: muted),
                                ),
                              ),
                              Text(
                                '${ReminderCalculator.formatNumber(preview.kmRemaining.abs())} كم',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: switch (preview.urgency) {
                                    ReminderUrgency.ok => null,
                                    ReminderUrgency.soon =>
                                      AddadColors.statusSoonText,
                                    ReminderUrgency.overdue =>
                                      const Color(0xFF9C1F18),
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(3),
                            child: LinearProgressIndicator(
                              value: preview.kmProgress,
                              minHeight: 6,
                              color: preview.urgency == ReminderUrgency.ok
                                  ? theme.colorScheme.primary
                                  : AddadColors.gold,
                              backgroundColor: const Color(0xFFE3EAE8),
                            ),
                          ),
                          if (entersWarning) ...[
                            const SizedBox(height: 10),
                            Text(
                              'ستصلك ملاحظة الآن لأنك دخلت فترة التنبيه '
                              '(${ReminderCalculator.formatNumber(config.earlyWarningKm)} كم).',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AddadColors.statusSoonText,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
                if (PhotoService.instance.isAvailable) ...[
                  const SizedBox(height: 16),
                  PhotoAttachButton(
                    label: 'إرفاق صورة العداد (اختياري)',
                    onChanged: (b) => _photo = b,
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  onPressed: _save,
                  child: const Text('حفظ القراءة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OdometerResult {
  const _OdometerResult({required this.km, this.photo});

  final int km;
  final Uint8List? photo;
}

class _OilChangeResult {
  const _OilChangeResult({
    required this.date,
    required this.km,
    required this.oilBrand,
    required this.oilType,
    required this.oilFilter,
    required this.airFilter,
    required this.placeName,
    required this.costLyd,
    required this.notes,
    this.photo,
  });

  final Uint8List? photo;
  final DateTime date;
  final int km;
  final String oilBrand;
  final String oilType;
  final bool oilFilter;
  final bool airFilter;
  final String placeName;
  final double? costLyd;
  final String notes;
}

/// «تم تغيير الزيت»: the change, what else was changed, where and how much,
/// and the next due date it sets.
class _OilChangePage extends StatefulWidget {
  const _OilChangePage({required this.config});

  final OilReminderConfig config;

  @override
  State<_OilChangePage> createState() => _OilChangePageState();
}

class _OilChangePageState extends State<_OilChangePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _km =
      TextEditingController(text: widget.config.currentKm.toString());
  final _place = TextEditingController();
  final _cost = TextEditingController();
  final _notes = TextEditingController();
  DateTime _date = DateTime.now();
  late String _brand = widget.config.lastFilledOilBrand;
  late String _type = widget.config.lastFilledOilType;
  bool _oilFilter = false;
  bool _airFilter = false;
  Uint8List? _photo;

  @override
  void initState() {
    super.initState();
    _km.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _km.dispose();
    _place.dispose();
    _cost.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _date = picked);
  }

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_OilChangeResult(
      date: _date,
      km: int.parse(_km.text),
      oilBrand: _brand,
      oilType: _type,
      oilFilter: _oilFilter,
      airFilter: _airFilter,
      placeName: _place.text,
      costLyd: double.tryParse(_cost.text.trim()),
      notes: _notes.text,
      photo: _photo,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final config = widget.config;
    final muted = theme.colorScheme.onSurfaceVariant;
    final km = int.tryParse(_km.text);
    final today = DateTime.now();
    final isToday = _date.year == today.year &&
        _date.month == today.month &&
        _date.day == today.day;
    final nextDate = ReminderCalculator.addMonths(_date, config.intervalMonths);
    final hasLast = config.lastFilledOilType.isNotEmpty ||
        config.lastFilledOilBrand.isNotEmpty;

    Widget section(List<Widget> children, {String? title, String? hint}) =>
        Padding(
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
                      if (title != null) ...[
                        Text.rich(
                          TextSpan(children: [
                            TextSpan(
                              text: title,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (hint != null)
                              TextSpan(
                                text: '  $hint',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                          ]),
                        ),
                        const SizedBox(height: 10),
                      ],
                      ...children,
                    ],
                  ),
                )));

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('تم تغيير الزيت'),
            Text(
              config.carName,
              style: TextStyle(fontSize: 13, color: muted),
            ),
          ],
        ),
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              section([
                InkWell(
                  onTap: _pickDate,
                  borderRadius: BorderRadius.circular(14),
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'التاريخ',
                      prefixIcon: Icon(Icons.event),
                    ),
                    child: Text(
                      isToday
                          ? 'اليوم، ${ReminderCalculator.formatArabicDate(_date)}'
                          : ReminderCalculator.formatArabicDate(_date),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _km,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'قراءة العداد عند التغيير (كم)',
                    suffixText: 'كم',
                  ),
                  validator: (value) {
                    return OilReminderConfig.odometerError(value);
                  },
                ),
                const SizedBox(height: 12),
                OilComboField(
                  labelText: 'نوع الزيت (الماركة)',
                  hintText: 'اختر ماركة الزيت',
                  options: OilOptions.brands,
                  initialValue: _brand,
                  customHintText: 'أدخل ماركة الزيت',
                  onChanged: (value) => _brand = value,
                ),
                const SizedBox(height: 12),
                OilComboField(
                  labelText: 'نوع / لزوجة الزيت *',
                  hintText: 'اختر نوع / لزوجة الزيت',
                  options: OilOptions.viscosities,
                  initialValue: _type,
                  isRequired: true,
                  requiredMessage: 'يرجى اختيار نوع / لزوجة الزيت',
                  customHintText: 'أدخل نوع / لزوجة الزيت',
                  onChanged: (value) => _type = value,
                ),
                if (hasLast) ...[
                  const SizedBox(height: 8),
                  Text(
                    'عبّأنا الزيت من آخر تغيير. عدّل إن اختلف.',
                    style: TextStyle(fontSize: 12, color: muted),
                  ),
                ],
              ]),
              section(title: 'ما الذي تغيّر أيضاً؟', [
                Row(
                  children: [
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text('فلتر الزيت'),
                        value: _oilFilter,
                        onChanged: (v) =>
                            setState(() => _oilFilter = v ?? false),
                      ),
                    ),
                    Expanded(
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        dense: true,
                        title: const Text('فلتر الهواء'),
                        value: _airFilter,
                        onChanged: (v) =>
                            setState(() => _airFilter = v ?? false),
                      ),
                    ),
                  ],
                ),
              ]),
              section(
                title: 'أين وكم؟',
                hint: 'اختياري، يبني لك سجل المصاريف',
                [
                  TextFormField(
                    controller: _place,
                    decoration: const InputDecoration(
                      labelText: 'الورشة أو المحل',
                      hintText: 'مثال: مركز النخبة',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _cost,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'التكلفة (د.ل)',
                      hintText: '0.000',
                    ),
                    validator: (value) {
                      final t = (value ?? '').trim();
                      if (t.isEmpty) return null;
                      final v = double.tryParse(t);
                      return v == null || v < 0 ? 'أدخل مبلغاً صحيحاً' : null;
                    },
                  ),
                  if (PhotoService.instance.isAvailable) ...[
                    const SizedBox(height: 12),
                    PhotoAttachButton(
                      label: 'صورة الفاتورة',
                      onChanged: (b) => _photo = b,
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _notes,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'ملاحظات'),
                  ),
                ],
              ),
              section(title: 'الموعد القادم — أيهما أقرب', [
                Row(
                  children: [
                    Expanded(
                      child: _NextDueTile(
                        label: 'عند العداد',
                        value: km == null
                            ? '—'
                            : ReminderCalculator.formatNumber(
                                km + config.intervalKm,
                              ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _NextDueTile(
                        label: 'أو في تاريخ',
                        value: ReminderCalculator.formatArabicDate(nextDate),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'كل ${ReminderCalculator.formatNumber(config.intervalKm)} كم '
                  'أو ${config.intervalMonths} أشهر. تغيّرها من تعديل السيارة.',
                  style: TextStyle(fontSize: 12, color: muted),
                ),
              ]),
            ],
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(54),
            ),
            onPressed: _save,
            child: const Text('حفظ وإعادة ضبط المنبه'),
          ),
        ),
      ),
    );
  }
}

class _NextDueTile extends StatelessWidget {
  const _NextDueTile({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: theme.brightness == Brightness.light
            ? const Color(0xFFF7F9F8)
            : theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
