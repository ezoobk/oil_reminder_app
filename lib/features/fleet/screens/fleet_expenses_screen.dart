import 'package:flutter/material.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../screens/history_screen.dart';
import '../../../services/photo_service.dart';
import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../models/fleet_expense.dart';
import '../services/fleet_expense_service.dart';
import '../services/fleet_status.dart';
import 'fleet_expense_form_screen.dart';
import 'fleet_report_export.dart';

/// «المصاريف»: every expense of the fleet by month, with the month's total.
class FleetExpensesScreen extends StatefulWidget {
  const FleetExpensesScreen({
    super.key,
    required this.cars,
    required this.expenses,
    this.companyName = '',
    this.canAdd = true,
  });

  final List<OilReminderConfig> cars;
  final FleetExpenseService expenses;
  final String companyName;

  /// False while the fleet is suspended.
  final bool canAdd;

  @override
  State<FleetExpensesScreen> createState() => _FleetExpensesScreenState();
}

class _FleetExpensesScreenState extends State<FleetExpensesScreen> {
  String? _vehicleId;

  static const _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  Future<void> _add() async {
    final cars = widget.cars;
    if (cars.isEmpty) return;
    var car = cars.where((c) => c.id == _vehicleId).firstOrNull;
    car ??= cars.length == 1
        ? cars.first
        : await showModalBottomSheet<OilReminderConfig>(
            context: context,
            showDragHandle: true,
            builder: (ctx) => SafeArea(
              child: ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('لأي مركبة؟',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600)),
                  ),
                  for (final c in cars)
                    ListTile(
                      leading: const Icon(Icons.directions_car_outlined),
                      title: Text(c.carName),
                      subtitle: c.plateNumber.isEmpty
                          ? null
                          : Text('لوحة ${plateText(c.plateNumber)}'),
                      onTap: () => Navigator.pop(ctx, c),
                    ),
                ],
              ),
            ),
          );
    if (car == null || !mounted) return;
    final created = await Navigator.of(context).push<FleetExpense>(
      MaterialPageRoute(builder: (_) => FleetExpenseFormScreen(car: car!)),
    );
    if (created != null) await widget.expenses.add(created);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final names = {for (final c in widget.cars) c.id: c.carName};
    return Scaffold(
      appBar: AppBar(
        title: const Text('المصاريف'),
        actions: [
          if (widget.cars.isNotEmpty)
            Builder(
              builder: (btn) => TextButton.icon(
                onPressed: () => exportFleetMonthReport(
                  btn,
                  companyName: widget.companyName,
                  cars: widget.cars,
                  expenses: widget.expenses,
                ),
                icon: const Icon(Icons.file_download_outlined),
                label: const Text('تصدير تقرير الشهر'),
              ),
            ),
        ],
      ),
      floatingActionButton: widget.cars.isEmpty || !widget.canAdd
          ? null
          : FloatingActionButton.extended(
              onPressed: _add,
              backgroundColor: AddadColors.gold,
              foregroundColor: AddadColors.petrol,
              icon: const Icon(Icons.add),
              label: const Text('مصروف جديد'),
            ),
      body: ListenableBuilder(
        listenable: widget.expenses,
        builder: (context, _) {
          final list = [
            for (final e in widget.expenses.items)
              if (names.containsKey(e.vehicleId) &&
                  (_vehicleId == null || e.vehicleId == _vehicleId))
                e,
          ];
          final byMonth = <(int, int), List<FleetExpense>>{};
          for (final e in list) {
            byMonth.putIfAbsent(
                (e.spentOn.year, e.spentOn.month), () => []).add(e);
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            children: [
              if (widget.cars.length > 1)
                DropdownButtonFormField<String?>(
                  initialValue: _vehicleId,
                  decoration: const InputDecoration(labelText: 'المركبة'),
                  items: [
                    const DropdownMenuItem(
                        value: null, child: Text('كل المركبات')),
                    for (final c in widget.cars)
                      DropdownMenuItem(value: c.id, child: Text(c.carName)),
                  ],
                  onChanged: (v) => setState(() => _vehicleId = v),
                ),
              const SizedBox(height: 12),
              if (widget.cars.isEmpty)
                _hint(theme,
                    'أضف مركبة أولاً من «المركبات»، ثم سجّل مصاريفها هنا.')
              else if (list.isEmpty)
                _hint(theme,
                    'لا مصاريف مسجلة بعد. سجّل الوقود والصيانة والإطارات والرسوم لتعرف كم تكلّف كل مركبة.'),
              for (final entry in byMonth.entries) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${_months[entry.key.$2 - 1]} ${entry.key.$1}',
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                      Text(
                        formatLyd(entry.value
                            .fold<double>(0, (s, e) => s + e.amountLyd)),
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                Card(
                  margin: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (final e in entry.value)
                        ListTile(
                          leading: Icon(e.category.icon,
                              color: theme.colorScheme.primary),
                          title: Text(e.title),
                          subtitle: Text([
                            names[e.vehicleId]!,
                            ReminderCalculator.formatArabicDate(e.spentOn),
                            if (!e.synced && widget.expenses.isOnServer)
                              'لم يُرفع بعد',
                            if (widget.expenses.hasPendingPhoto(e.id))
                              'الصورة بانتظار الرفع',
                          ].join(' · ')),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if ((e.receiptPath ?? '').isNotEmpty &&
                                  PhotoService.instance.isAvailable)
                                IconButton(
                                  tooltip: 'صورة الفاتورة',
                                  icon: const Icon(Icons.image_outlined,
                                      size: 20),
                                  onPressed: () => showStoredPhoto(context,
                                      path: e.receiptPath!, title: e.title),
                                ),
                              Text(formatLyd(e.amountLyd),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _hint(ThemeData theme, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 12),
        child: Text(text,
            textAlign: TextAlign.center,
            style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant, height: 1.6)),
      );
}
