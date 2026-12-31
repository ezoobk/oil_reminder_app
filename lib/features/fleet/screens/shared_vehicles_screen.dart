import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../services/reminder_calculator.dart';
import '../models/fleet_expense.dart';
import '../services/fleet_status.dart';
import '../services/vehicle_sharing_service.dart';
import 'fleet_expense_form_screen.dart';

/// «مركبات مشتركة معي»: vehicles another account lets me update.
class SharedVehiclesScreen extends StatefulWidget {
  const SharedVehiclesScreen({
    super.key,
    this.service = const VehicleSharingService(),
  });

  final VehicleSharingService service;

  @override
  State<SharedVehiclesScreen> createState() => _SharedVehiclesScreenState();
}

class _SharedVehiclesScreenState extends State<SharedVehiclesScreen> {
  List<SharedVehicle>? _list;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.service.sharedWithMe();
      if (mounted) setState(() => (_list = list, _error = null));
    } catch (e) {
      if (mounted) {
        setState(() => _error = VehicleSharingService.errorMessage(e));
      }
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _reading(SharedVehicle v) async {
    final ctrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final km = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('عداد ${v.name}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: 'القراءة الحالية',
              suffixText: 'كم',
              helperText:
                  'آخر قراءة ${ReminderCalculator.formatNumber(v.odometerKm)} كم',
            ),
            validator: (t) {
              final error = OilReminderConfig.odometerError(t);
              if (error != null) return error;
              if (int.parse(t!.trim()) < v.odometerKm) {
                return 'أقل من آخر قراءة';
              }
              return null;
            },
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('إلغاء')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.pop(ctx, int.parse(ctrl.text.trim()));
              }
            },
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (km == null) return;
    try {
      await widget.service.addReading(v.id, km);
      _say('سُجّل العداد ${ReminderCalculator.formatNumber(km)} كم');
      await _load();
    } catch (e) {
      _say(VehicleSharingService.errorMessage(e));
    }
  }

  Future<void> _expense(SharedVehicle v) async {
    final car = OilReminderConfig.initial(id: v.id).copyWith(
      carName: v.name,
      currentKm: v.odometerKm,
    );
    final created = await Navigator.of(context).push<FleetExpense>(
      MaterialPageRoute(
        // The photo would sit in my own folder, where the owner cannot see it.
        builder: (_) =>
            FleetExpenseFormScreen(car: car, photosAvailable: false),
      ),
    );
    if (created == null) return;
    try {
      await widget.service.addExpense(created);
      _say('حُفظ المصروف: ${formatLyd(created.amountLyd)}');
    } catch (e) {
      _say(VehicleSharingService.errorMessage(e));
    }
  }

  Future<void> _leave(SharedVehicle v) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('ترك «${v.name}»؟'),
        content: const Text(
            'لن تظهر لك بعد الآن، ويستطيع صاحبها مشاركتها معك من جديد.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ترك')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final me = await _myId();
      if (me == null) return;
      await widget.service.remove(v.id, me);
      await _load();
    } catch (e) {
      _say(VehicleSharingService.errorMessage(e));
    }
  }

  Future<String?> _myId() async => widget.service.currentUserId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final list = _list;
    return Scaffold(
      appBar: AppBar(title: const Text('مركبات مشتركة معي')),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error))
            else if (list == null)
              const Center(child: CircularProgressIndicator())
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'لم يشارك أحد مركبة معك بعد. يشاركها صاحبها من صفحة المركبة باسم مستخدمك.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: theme.colorScheme.onSurfaceVariant, height: 1.6),
                ),
              )
            else
              for (final v in list)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(v.name,
                            style: const TextStyle(
                                fontSize: 15, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 2),
                        Text(
                          [
                            if (v.ownerName.isNotEmpty) 'من ${v.ownerName}',
                            if (v.plate.isNotEmpty)
                              'لوحة ${plateText(v.plate)}',
                            'العداد ${ReminderCalculator.formatNumber(v.odometerKm)}',
                          ].join(' · '),
                          style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => _reading(v),
                              icon: const Icon(Icons.speed, size: 18),
                              label: const Text('تحديث العداد'),
                            ),
                            OutlinedButton.icon(
                              onPressed: () => _expense(v),
                              icon: const Icon(Icons.receipt_long_outlined,
                                  size: 18),
                              label: const Text('مصروف'),
                            ),
                            TextButton(
                              onPressed: () => _leave(v),
                              child: const Text('ترك المركبة'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}
