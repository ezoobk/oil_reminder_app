import 'package:flutter/material.dart';
import '../models/oil_reminder_config.dart';
import '../services/reminder_calculator.dart';
import '../widgets/car_qr_code_widget.dart';

class MyCarsScreen extends StatelessWidget {
  const MyCarsScreen({
    super.key,
    required this.cars,
    this.username = 'demo',
    required this.onAddCar,
    required this.onEditCar,
    required this.onDeleteCar,
    required this.onSelectCar,
    this.onOpenHistory,
    this.onAddCustomReminder,
  });

  final List<OilReminderConfig> cars;
  final String username;
  final VoidCallback onAddCar;
  final ValueChanged<OilReminderConfig> onEditCar;
  final ValueChanged<OilReminderConfig> onDeleteCar;
  final ValueChanged<int> onSelectCar;
  final VoidCallback? onOpenHistory;
  final ValueChanged<OilReminderConfig>? onAddCustomReminder;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('سياراتي'),
        actions: [
          TextButton.icon(
            onPressed: onOpenHistory,
            icon: const Icon(Icons.history),
            label: const Text('السجل'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: onAddCar,
        icon: const Icon(Icons.add),
        label: const Text('إضافة سيارة جديدة'),
      ),
      body: cars.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_car_outlined,
                      size: 64,
                      color: colorScheme.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'لا توجد سيارات مضافة بعد',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'أضف سيارتك الأولى لمتابعة موعد تغيير الزيت والتنبيهات.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onAddCar,
                      icon: const Icon(Icons.add),
                      label: const Text('إضافة سيارة جديدة'),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              itemCount: cars.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final car = cars[index];
                final status = ReminderCalculator.evaluate(car);
                final (Color badgeBg, Color badgeFg, String badgeText) =
                    switch (status.urgency) {
                  ReminderUrgency.ok => (
                      const Color(0xFFE7F6EE),
                      const Color(0xFF0F6B3D),
                      'جيد',
                    ),
                  ReminderUrgency.soon => (
                      const Color(0xFFFFF4E0),
                      const Color(0xFF9A5B00),
                      'اقترب الموعد',
                    ),
                  ReminderUrgency.overdue => (
                      const Color(0xFFFDECEC),
                      const Color(0xFFB3261E),
                      'حان التغيير',
                    ),
                };

                return Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onSelectCar(index),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                backgroundColor: colorScheme.primaryContainer,
                                foregroundColor:
                                    colorScheme.onPrimaryContainer,
                                child: const Icon(Icons.directions_car),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      car.carName,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    if (car.makeModelYearSummary.isNotEmpty &&
                                        car.makeModelYearSummary != car.carName)
                                      Text(
                                        car.makeModelYearSummary,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    if (car.plateNumber.isNotEmpty ||
                                        car.vin.isNotEmpty)
                                      Text(
                                        [
                                          if (car.plateNumber.isNotEmpty)
                                            'اللوحة: ${car.plateNumber}',
                                          if (car.vin.isNotEmpty)
                                            'الشاصي: ${car.vin}',
                                        ].join(' • '),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    Text(
                                      ReminderCalculator.formatOilSummary(
                                              car.oilBrand, car.oilType)
                                          .isEmpty
                                          ? 'العداد الحالي: ${ReminderCalculator.formatNumber(car.currentKm)} كم'
                                          : 'زيت ${ReminderCalculator.formatOilSummary(car.oilBrand, car.oilType)} • ${ReminderCalculator.formatNumber(car.currentKm)} كم',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                            color:
                                                colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  badgeText,
                                  style: TextStyle(
                                    color: badgeFg,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'الموعد القادم: ${ReminderCalculator.formatArabicDate(status.nextDueDate)} • أو ${ReminderCalculator.formatNumber(status.nextDueKm)} كم',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          if (car.hasDocumentDates) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (car.insuranceExpiryDate != null)
                                  _DocSummaryChip(
                                    label: 'التأمين',
                                    date: car.insuranceExpiryDate!,
                                  ),
                                if (car.inspectionExpiryDate != null)
                                  _DocSummaryChip(
                                    label: 'الفحص الفني',
                                    date: car.inspectionExpiryDate!,
                                  ),
                                if (car.roadStampExpiryDate != null)
                                  _DocSummaryChip(
                                    label: 'دمغة الجول',
                                    date: car.roadStampExpiryDate!,
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    FilledButton.tonalIcon(
                                      onPressed: onAddCustomReminder != null
                                          ? () => onAddCustomReminder!(car)
                                          : null,
                                      icon: const Icon(
                                        Icons.add_alarm_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('إضافة منبه مخصص'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => onEditCar(car),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('تعديل البيانات'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => onSelectCar(index),
                                      icon: const Icon(
                                        Icons.dashboard_outlined,
                                        size: 18,
                                      ),
                                      label: const Text('عرض البطاقة'),
                                    ),
                                  ],
                                ),
                              ),
                              CarQrCodeIconButton(
                                car: car,
                                username: username,
                              ),
                              IconButton(
                                tooltip: 'حذف السيارة',
                                icon: const Icon(Icons.delete_outline),
                                color: colorScheme.error,
                                onPressed: () => _confirmDelete(context, car),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _confirmDelete(
    BuildContext context,
    OilReminderConfig car,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف السيارة'),
        content: Text('هل تريد حذف "${car.carName}" وسجلها من التطبيق؟'),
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
      onDeleteCar(car);
    }
  }
}

class _DocSummaryChip extends StatelessWidget {
  const _DocSummaryChip({
    required this.label,
    required this.date,
  });

  final String label;
  final DateTime date;

  @override
  Widget build(BuildContext context) {
    final info = ReminderCalculator.evaluateDocumentValidity(date);
    final (Color bg, Color fg) = switch (info.status) {
      DocumentExpiryStatus.valid => (
          const Color(0xFFE7F6EE),
          const Color(0xFF0F6B3D),
        ),
      DocumentExpiryStatus.expiringSoon => (
          const Color(0xFFFFF4E0),
          const Color(0xFF9A5B00),
        ),
      DocumentExpiryStatus.expired => (
          const Color(0xFFFDECEC),
          const Color(0xFFB3261E),
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label: ${ReminderCalculator.formatArabicDate(date)}',
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
