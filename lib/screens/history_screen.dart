import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/oil_reminder_config.dart';
import '../services/photo_service.dart';
import '../services/reminder_calculator.dart';
import '../theme/addad_theme.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.cars,
    required this.onDeleteEntry,
  });

  final List<OilReminderConfig> cars;
  final void Function(String carId, String entryId) onDeleteEntry;

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _selectedCarId;
  final Set<String> _deletedEntryIds = {};

  @override
  void didUpdateWidget(covariant HistoryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cars != widget.cars) {
      _deletedEntryIds.clear();
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    String carId,
    OilHistoryEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السجل'),
        content: const Text('هل تريد حذف هذا السجل من تاريخ تغييرات الزيت؟'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _deletedEntryIds.add(entry.id));
      widget.onDeleteEntry(carId, entry.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final activeFilterId =
        widget.cars.any((c) => c.id == _selectedCarId) ? _selectedCarId : null;

    final entries = <({OilReminderConfig car, OilHistoryEntry entry})>[];
    for (final car in widget.cars) {
      if (activeFilterId != null && car.id != activeFilterId) continue;
      for (final entry in car.history) {
        if (_deletedEntryIds.contains(entry.id)) continue;
        entries.add((car: car, entry: entry));
      }
    }
    entries.sort((a, b) => b.entry.changedAt.compareTo(a.entry.changedAt));

    return Scaffold(
      appBar: AppBar(title: const Text('سجل الصيانة')),
      body: Column(
        children: [
          if (widget.cars.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    ChoiceChip(
                      label: Text(
                          'الكل (${widget.cars.fold<int>(0, (n, c) => n + c.history.length)})'),
                      selected: activeFilterId == null,
                      showCheckmark: false,
                      selectedColor: colorScheme.primary,
                      labelStyle: TextStyle(
                        color: activeFilterId == null
                            ? colorScheme.onPrimary
                            : colorScheme.onSurface,
                      ),
                      side: activeFilterId == null ? BorderSide.none : null,
                      onSelected: (_) => setState(() => _selectedCarId = null),
                    ),
                    const SizedBox(width: 8),
                    ...widget.cars.map(
                      (car) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(car.carName),
                          selected: activeFilterId == car.id,
                          showCheckmark: false,
                          selectedColor: colorScheme.primary,
                          labelStyle: TextStyle(
                            color: activeFilterId == car.id
                                ? colorScheme.onPrimary
                                : colorScheme.onSurface,
                          ),
                          side:
                              activeFilterId == car.id ? BorderSide.none : null,
                          onSelected: (_) =>
                              setState(() => _selectedCarId = car.id),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: entries.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.history,
                            size: 56,
                            color: colorScheme.outline,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'لا توجد تغييرات مسجلة بعد.\nاضغط "تم تغيير الزيت الآن" من بطاقة السيارة في الرئيسية عند أول تغيير.',
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                    itemCount: entries.length,
                    itemBuilder: (context, index) => _TimelineItem(
                      car: entries[index].car,
                      entry: entries[index].entry,
                      isLast: index == entries.length - 1,
                      showCar: widget.cars.length > 1,
                      onDelete: () => _confirmDelete(
                        context,
                        entries[index].car.id,
                        entries[index].entry,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// One change on the timeline: a dot and line, then the card.
class _TimelineItem extends StatelessWidget {
  const _TimelineItem({
    required this.car,
    required this.entry,
    required this.isLast,
    required this.showCar,
    required this.onDelete,
  });

  final OilReminderConfig car;
  final OilHistoryEntry entry;
  final bool isLast;
  final bool showCar;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final oil =
        ReminderCalculator.formatOilSummary(entry.oilBrand, entry.oilType);
    final filters = [
      if (entry.oilFilterChanged) 'فلتر الزيت',
      if (entry.airFilterChanged) 'فلتر الهواء',
    ].join(' · ');
    final cost = entry.costLyd;
    final rows = <(String, String)>[
      if (oil.isNotEmpty) ('الزيت', oil),
      if (filters.isNotEmpty) ('الفلاتر', filters),
      if (cost != null)
        (
          'التكلفة',
          '${cost == cost.roundToDouble() ? cost.toInt() : cost} د.ل'
        ),
    ];

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 20,
            child: Column(
              children: [
                const SizedBox(height: 20),
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
                decoration: BoxDecoration(
                  color: theme.brightness == Brightness.light
                      ? Colors.white
                      : theme.colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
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
                                '${ReminderCalculator.formatNumber(entry.odometerKm)} كم',
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                [
                                  ReminderCalculator.formatArabicDate(
                                      entry.changedAt),
                                  if (showCar) car.carName,
                                ].join(' · '),
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'حذف السجل',
                          icon: Icon(Icons.delete_outline, color: muted),
                          onPressed: onDelete,
                        ),
                      ],
                    ),
                    if (entry.appliedRewardLabel.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AddadColors.goldBg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            'مكافأة ولاء: ${entry.appliedRewardLabel}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Color(0xFF7A5108),
                            ),
                          ),
                        ),
                      ),
                    ],
                    for (final (label, value) in rows)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 64,
                              child: Text(
                                label,
                                style: TextStyle(fontSize: 13, color: muted),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                value,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (entry.notes.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'ملاحظة: ${entry.notes}',
                          style: TextStyle(fontSize: 13, color: muted),
                        ),
                      ),
                    if ((entry.receiptImagePath ?? '').isNotEmpty &&
                        PhotoService.instance.isAvailable)
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => showStoredPhoto(
                            context,
                            path: entry.receiptImagePath!,
                            title: 'صورة الفاتورة',
                          ),
                          icon:
                              const Icon(Icons.receipt_long_outlined, size: 18),
                          label: const Text('عرض صورة الفاتورة'),
                        ),
                      ),
                    if (entry.workshopName.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Divider(
                          height: 1, color: theme.colorScheme.outlineVariant),
                      Row(
                        children: [
                          Icon(Icons.storefront_outlined,
                              size: 16, color: muted),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              entry.workshopName,
                              style: TextStyle(
                                fontSize: 13,
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          if (entry.workshopMapsUrl.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                final uri = Uri.tryParse(entry.workshopMapsUrl);
                                if (uri != null) {
                                  launchUrl(
                                    uri,
                                    mode: LaunchMode.externalApplication,
                                  );
                                }
                              },
                              icon: const Icon(Icons.location_on_outlined,
                                  size: 16),
                              label: const Text('الخريطة'),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Opens a photo from the private bucket through a short-lived link.
Future<void> showStoredPhoto(
  BuildContext context, {
  required String path,
  required String title,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      contentPadding: const EdgeInsets.all(12),
      content: SizedBox(
        width: 360,
        child: FutureBuilder<String>(
          future: PhotoService.instance.signedUrl(path),
          builder: (context, snap) {
            if (snap.hasError) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Text('تعذّر تحميل الصورة. تأكد من الاتصال.'),
              );
            }
            final url = snap.data;
            if (url == null) {
              return const SizedBox(
                height: 160,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            return ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: InteractiveViewer(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('تعذّر تحميل الصورة. تأكد من الاتصال.'),
                  ),
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('إغلاق'),
        ),
      ],
    ),
  );
}
