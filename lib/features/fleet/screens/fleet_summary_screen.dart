import 'package:flutter/material.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../models/fleet_expense.dart';
import '../models/fleet_pricing.dart';
import '../services/fleet_expense_service.dart';
import '../services/fleet_status.dart';
import 'fleet_report_export.dart';
import 'fleet_vehicles_screen.dart';

/// «ملخص الأسطول»: the numbers, then the vehicles that need attention.
/// On a computer the list is a table, as in the web design.
class FleetSummaryScreen extends StatelessWidget {
  const FleetSummaryScreen({
    super.key,
    required this.cars,
    required this.expenses,
    required this.companyName,
    required this.onOpenVehicle,
    this.onShowAllVehicles,
    this.pricing = const FleetPricing(),
    this.now,
  });

  final List<OilReminderConfig> cars;
  final FleetExpenseService expenses;
  final String companyName;
  final ValueChanged<OilReminderConfig> onOpenVehicle;
  final VoidCallback? onShowAllVehicles;

  /// The plan's price from the admin; empty until decided.
  final FleetPricing pricing;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: ListenableBuilder(
        listenable: expenses,
        builder: (context, _) {
          final summary = FleetSummary.of(cars, expenses.items, now: now);
          final attention = FleetVehicleStatus.sortedByAttention(cars, now: now)
              .where((s) => s.level.needsAttention)
              .toList();
          return LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 720;
            return ListView(
              padding: EdgeInsets.fromLTRB(
                wide ? 32 : 16,
                MediaQuery.paddingOf(context).top + (wide ? 28 : 16),
                wide ? 32 : 16,
                32,
              ),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('ملخص الأسطول',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          )),
                    ),
                    if (cars.isNotEmpty)
                      Builder(
                        builder: (btn) {
                          void export() => exportFleetMonthReport(
                                btn,
                                companyName: companyName,
                                cars: cars,
                                expenses: expenses,
                                now: now,
                              );
                          return wide
                              ? OutlinedButton.icon(
                                  onPressed: export,
                                  icon:
                                      const Icon(Icons.file_download_outlined),
                                  label: const Text('تصدير تقرير الشهر'),
                                )
                              : IconButton.outlined(
                                  tooltip: 'تصدير تقرير الشهر',
                                  onPressed: export,
                                  icon:
                                      const Icon(Icons.file_download_outlined),
                                );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text('$companyName · ${summary.vehicleCount} مركبة',
                    style:
                        TextStyle(color: theme.colorScheme.onSurfaceVariant)),
                const SizedBox(height: 18),
                GridView.count(
                  crossAxisCount: wide ? 4 : 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: wide ? 1.9 : 1.45,
                  children: [
                    _Kpi('تحتاج تغيير زيت خلال ٧ أيام',
                        '${summary.dueThisWeek}', AddadColors.statusSoon),
                    _Kpi('وثائق تنتهي خلال ٣٠ يوماً أو منتهية',
                        '${summary.documentsEnding}', AddadColors.statusLate),
                    _Kpi('مصاريف هذا الشهر', formatLyd(summary.spentThisMonth),
                        theme.colorScheme.primary,
                        small: true),
                    _Kpi('عدادات لم تُحدَّث منذ أسبوعين',
                        '${summary.staleReadings}', AddadColors.goldText),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    leading: const Icon(Icons.sell_outlined),
                    title: const Text('باقة الأسطول'),
                    subtitle:
                        Text(switch (pricing.monthlyFor(summary.vehicleCount)) {
                      final due? =>
                        'هذا الشهر ${formatLyd(due)} لـ ${summary.vehicleCount} مركبة (${pricing.label})'
                            '${pricing.note.trim().isEmpty ? '' : ' · ${pricing.note.trim()}'}',
                      null =>
                        'يُحدَّد سعر الباقة مع إدارة عدّاد، ولا تدفع شيئاً داخل التطبيق.',
                    }),
                  ),
                ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                      child: Text('مركبات تحتاج انتباهاً',
                          style: theme.textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600)),
                    ),
                    if (onShowAllVehicles != null)
                      TextButton(
                          onPressed: onShowAllVehicles,
                          child: const Text('كل المركبات')),
                  ],
                ),
                const SizedBox(height: 8),
                if (cars.isEmpty)
                  _note(theme, 'لا مركبات بعد. أضفها من «المركبات».')
                else if (attention.isEmpty)
                  _note(theme, 'كل المركبات سليمة الآن.')
                else if (wide)
                  _AttentionTable(rows: attention, onOpen: onOpenVehicle)
                else
                  for (final s in attention)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: FleetVehicleRow(
                          status: s, onTap: () => onOpenVehicle(s.car)),
                    ),
                const SizedBox(height: 16),
                Text(
                  'مصاريف ${(now ?? DateTime.now()).year} حتى الآن: ${formatLyd(summary.spentThisYear)}'
                  ' (المصاريف المسجلة وتكلفة تغييرات الزيت).',
                  style: TextStyle(
                      fontSize: 13, color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            );
          });
        },
      ),
    );
  }

  Widget _note(ThemeData theme, String text) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(text,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant)),
        ),
      );
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.color, {this.small = false});

  final String label;
  final String value;
  final Color color;
  final bool small;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label,
                  maxLines: 2,
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  )),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value,
                    style: TextStyle(
                      fontSize: small ? 22 : 30,
                      fontWeight: FontWeight.w700,
                      color: color,
                    )),
              ),
            ],
          ),
        ),
      );
}

class _AttentionTable extends StatelessWidget {
  const _AttentionTable({required this.rows, required this.onOpen});

  final List<FleetVehicleStatus> rows;
  final ValueChanged<OilReminderConfig> onOpen;

  @override
  Widget build(BuildContext context) {
    String next(FleetVehicleStatus s) {
      if (s.expiredDocuments.isNotEmpty)
        return '${s.expiredDocuments.first} منتهٍ';
      if (s.level == FleetVehicleLevel.stale) return 'غير مؤكد';
      return s.oil.kmRemaining <= 0
          ? 'متأخر ${ReminderCalculator.formatNumber(-s.oil.kmRemaining)} كم'
          : 'بعد ${ReminderCalculator.formatNumber(s.oil.kmRemaining)} كم';
    }

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          showCheckboxColumn: false,
          columns: const [
            DataColumn(label: Text('المركبة')),
            DataColumn(label: Text('اللوحة')),
            DataColumn(label: Text('آخر قراءة')),
            DataColumn(label: Text('الموعد القادم')),
            DataColumn(label: Text('الحالة')),
          ],
          rows: [
            for (final s in rows)
              DataRow(
                onSelectChanged: (_) => onOpen(s.car),
                cells: [
                  DataCell(Text(s.car.carName,
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(s.car.plateNumber.isEmpty
                      ? '—'
                      : plateText(s.car.plateNumber))),
                  DataCell(
                      Text(FleetVehicleStatus.agoLabel(s.daysSinceReading))),
                  DataCell(Text(next(s))),
                  DataCell(FleetLevelChip(level: s.level)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
