import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/oil_reminder_config.dart';
import '../services/reminder_calculator.dart';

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
    final activeFilterId = widget.cars.any((c) => c.id == _selectedCarId)
        ? _selectedCarId
        : null;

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
      appBar: AppBar(title: const Text('سجل تغييرات الزيت')),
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
                      label: const Text('الكل'),
                      selected: activeFilterId == null,
                      onSelected: (_) => setState(() => _selectedCarId = null),
                    ),
                    const SizedBox(width: 8),
                    ...widget.cars.map(
                      (car) => Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(car.carName),
                          selected: activeFilterId == car.id,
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
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: entries.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final record = entries[index];
                      final car = record.car;
                      final item = record.entry;
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(color: colorScheme.outlineVariant),
                        ),
                        child: ListTile(
                          leading: const CircleAvatar(
                            child: Icon(Icons.oil_barrel_outlined),
                          ),
                          title: Row(
                            children: [
                              Text(
                                '${ReminderCalculator.formatNumber(item.odometerKm)} كم',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colorScheme.secondaryContainer,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    car.carName,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                          color:
                                              colorScheme.onSecondaryContainer,
                                        ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const SizedBox(height: 2),
                              Text(
                                ReminderCalculator.formatArabicDate(
                                  item.changedAt,
                                ),
                              ),
                              if (ReminderCalculator.formatOilSummary(
                                      item.oilBrand, item.oilType)
                                  .isNotEmpty)
                                Text(
                                  'الزيت: ${ReminderCalculator.formatOilSummary(item.oilBrand, item.oilType)}',
                                ),
                              if (item.oilFilterChanged || item.airFilterChanged)
                                Text(
                                  'الفلاتر: ${[
                                    if (item.oilFilterChanged) 'فلتر الزيت',
                                    if (item.airFilterChanged) 'فلتر الهواء',
                                  ].join(' • ')}',
                                ),
                              if (item.workshopName.isNotEmpty)
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'الورشة: ${item.workshopName}',
                                        style: TextStyle(
                                          color: colorScheme.primary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (item.workshopMapsUrl.isNotEmpty)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                        onPressed: () {
                                          final uri = Uri.tryParse(
                                            item.workshopMapsUrl,
                                          );
                                          if (uri != null) {
                                            launchUrl(
                                              uri,
                                              mode: LaunchMode
                                                  .externalApplication,
                                            );
                                          }
                                        },
                                        icon: const Icon(
                                          Icons.location_on_outlined,
                                          size: 16,
                                        ),
                                        label: const Text('الخريطة'),
                                      ),
                                  ],
                                ),
                              if (item.appliedRewardLabel.isNotEmpty)
                                Text(
                                  'مكافأة ولاء: ${item.appliedRewardLabel}',
                                  style: TextStyle(
                                    color: Colors.amber.shade900,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              if (item.notes.isNotEmpty) Text(item.notes),
                            ],
                          ),
                          trailing: IconButton(
                            tooltip: 'حذف',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () =>
                                _confirmDelete(context, car.id, item),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
