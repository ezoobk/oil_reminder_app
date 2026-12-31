import 'package:flutter/material.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../screens/dashboard_screen.dart';
import '../../../screens/history_screen.dart';
import '../../../services/photo_service.dart';
import '../../../services/reminder_calculator.dart';
import '../models/fleet_expense.dart';
import '../services/fleet_expense_service.dart';
import '../services/fleet_status.dart';
import '../services/vehicle_sharing_service.dart';
import 'fleet_expense_form_screen.dart';
import 'vehicle_editors_card.dart';

/// One vehicle: the same card as a car owner's home (odometer, oil change,
/// documents, QR), then its expenses and recent activity.
class FleetVehicleScreen extends StatelessWidget {
  const FleetVehicleScreen({
    super.key,
    required this.carId,
    required this.cars,
    required this.expenses,
    required this.onCarUpdated,
    required this.onEditCar,
    this.canAddExpense = true,
  });

  final String carId;

  /// The shell's cars; the page follows edits and closes if the car goes.
  final ValueNotifier<List<OilReminderConfig>> cars;
  final FleetExpenseService expenses;
  final ValueChanged<OilReminderConfig> onCarUpdated;
  final ValueChanged<OilReminderConfig> onEditCar;

  /// False while the fleet is suspended.
  final bool canAddExpense;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<OilReminderConfig>>(
      valueListenable: cars,
      builder: (context, list, _) {
        final car = list.where((c) => c.id == carId).firstOrNull;
        if (car == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
          return const Scaffold();
        }
        final plate = car.plateNumber.trim();
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(car.carName, maxLines: 1, overflow: TextOverflow.ellipsis),
                if (plate.isNotEmpty || car.makeModelYearSummary.isNotEmpty)
                  Text(
                    [
                      if (plate.isNotEmpty) 'لوحة ${plateText(plate)}',
                      if (car.makeModelYearSummary != car.carName)
                        car.makeModelYearSummary,
                    ].join(' · '),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'تعديل بيانات المركبة',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => onEditCar(car),
              ),
            ],
          ),
          body: DashboardScreen(
            cars: [car],
            username: '',
            selectedIndex: 0,
            onSelectedIndexChanged: (_) {},
            onCarUpdated: onCarUpdated,
            onEditCar: onEditCar,
            onAddCar: () {},
            showHeader: false,
            showCarChips: false,
            footer: _VehicleExpenses(
              car: car,
              expenses: expenses,
              canAdd: canAddExpense,
            ),
          ),
        );
      },
    );
  }
}

class _VehicleExpenses extends StatelessWidget {
  const _VehicleExpenses({
    required this.car,
    required this.expenses,
    required this.canAdd,
  });

  final bool canAdd;

  final OilReminderConfig car;
  final FleetExpenseService expenses;

  Future<void> _add(BuildContext context) async {
    final created = await Navigator.of(context).push<FleetExpense>(
      MaterialPageRoute(builder: (_) => FleetExpenseFormScreen(car: car)),
    );
    if (created == null) return;
    await expenses.add(created);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('حُفظ المصروف: ${formatLyd(created.amountLyd)}'),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: expenses,
      builder: (context, _) {
        final now = DateTime.now();
        final own = expenses.forVehicle(car.id);
        // Expenses and the oil changes (with their cost) in one timeline.
        final activity = <({
          DateTime at,
          String title,
          String sub,
          double? cost,
          String? expenseId,
          String? receipt
        })>[
          for (final e in own)
            (
              at: e.spentOn,
              title: e.title,
              sub: [
                ReminderCalculator.formatArabicDate(e.spentOn),
                e.category.label,
                if (e.vendor.isNotEmpty) e.vendor,
              ].join(' · '),
              cost: e.amountLyd,
              expenseId: e.id,
              receipt: e.receiptPath,
            ),
          for (final h in car.history)
            (
              at: h.changedAt,
              title: [
                'تغيير زيت',
                if (h.oilBrand.isNotEmpty || h.oilType.isNotEmpty)
                  ReminderCalculator.formatOilSummary(h.oilBrand, h.oilType),
              ].join(' · '),
              sub:
                  '${ReminderCalculator.formatArabicDate(h.changedAt)} · العداد ${ReminderCalculator.formatNumber(h.odometerKm)}',
              cost: h.costLyd,
              expenseId: null,
              receipt: h.receiptImagePath,
            ),
        ]..sort((a, b) => b.at.compareTo(a.at));
        final yearTotal = [
          for (final a in activity)
            if (a.at.year == now.year) a.cost ?? 0,
        ].fold<double>(0, (s, v) => s + v);

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (canAdd)
                OutlinedButton.icon(
                  onPressed: () => _add(context),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('مصروف أو فاتورة'),
                  style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52)),
                ),
              const SizedBox(height: 14),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 14),
                        child: Text('آخر النشاط',
                            style: TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                      if (activity.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Text(
                            'لا مصاريف ولا تغييرات زيت مسجلة لهذه المركبة بعد.',
                            style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                      for (final a in activity.take(8))
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(a.title,
                              style: const TextStyle(
                                  fontSize: 14, fontWeight: FontWeight.w500)),
                          subtitle:
                              Text(a.sub, style: const TextStyle(fontSize: 12)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (a.cost != null)
                                Text(formatLyd(a.cost!),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                              if (a.receipt case final path?
                                  when path.isNotEmpty &&
                                      PhotoService.instance.isAvailable)
                                IconButton(
                                  tooltip: 'صورة الفاتورة',
                                  icon: const Icon(Icons.image_outlined,
                                      size: 20),
                                  onPressed: () => showStoredPhoto(context,
                                      path: path, title: a.title),
                                ),
                              if (a.expenseId != null)
                                IconButton(
                                  tooltip: 'حذف المصروف',
                                  icon: const Icon(Icons.delete_outline,
                                      size: 20),
                                  onPressed: () =>
                                      _confirmDelete(context, a.expenseId!),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (const VehicleSharingService().isAvailable) ...[
                const SizedBox(height: 12),
                VehicleEditorsCard(vehicleId: car.id),
              ],
              const SizedBox(height: 12),
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text('مصاريف هذه المركبة في ${now.year}',
                            style: TextStyle(
                                color: theme.colorScheme.onSurfaceVariant)),
                      ),
                      Text(
                        formatLyd(yearTotal),
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _confirmDelete(BuildContext context, String id) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف المصروف؟'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف')),
        ],
      ),
    );
    if (ok == true) await expenses.remove(id);
  }
}
