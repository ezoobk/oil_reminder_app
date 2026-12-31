import 'package:flutter/material.dart';

import '../models/oil_reminder_config.dart';
import '../services/reminder_calculator.dart';
import '../theme/addad_theme.dart';
import '../widgets/addad_brand.dart';
import '../widgets/car_qr_code_widget.dart';

/// «سياراتي»: one summary card per car. Deleting a car lives in its edit form.
class MyCarsScreen extends StatelessWidget {
  const MyCarsScreen({
    super.key,
    required this.cars,
    this.username = 'demo',
    required this.onAddCar,
    required this.onEditCar,
    required this.onSelectCar,
    this.onOpenHistory,
    this.onAddCustomReminder,
    this.onCarUpdated,
  });

  final List<OilReminderConfig> cars;
  final String username;
  final VoidCallback onAddCar;
  final ValueChanged<OilReminderConfig> onEditCar;
  final ValueChanged<int> onSelectCar;
  final VoidCallback? onOpenHistory;
  final ValueChanged<OilReminderConfig>? onAddCustomReminder;

  /// Saves a car changed here (a renewed QR code).
  final ValueChanged<OilReminderConfig>? onCarUpdated;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('سياراتي'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 12),
            child: TextButton.icon(
              onPressed: onOpenHistory,
              style: TextButton.styleFrom(
                backgroundColor: const Color(0xFFE3EAE8),
                foregroundColor: theme.colorScheme.onSurface,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.history, size: 20),
              label: const Text('السجل'),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: onAddCar,
        backgroundColor: AddadColors.gold,
        foregroundColor: AddadColors.petrol,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        icon: const Icon(Icons.add),
        label: const Text(
          'إضافة سيارة',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      body: cars.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AddadLogo(
                      size: 56,
                      arcColor: theme.colorScheme.primary,
                      dropColor: AddadColors.gold,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'لا توجد سيارات مضافة بعد',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'أضف سيارتك الأولى لمتابعة موعد تغيير الزيت والوثائق.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
              itemCount: cars.length,
              separatorBuilder: (_, __) => const SizedBox(height: 14),
              itemBuilder: (context, index) => _CarSummaryCard(
                car: cars[index],
                onOpenCard: () => onSelectCar(index),
                onAddReminder: onAddCustomReminder == null
                    ? null
                    : () => onAddCustomReminder!(cars[index]),
                onEdit: () => onEditCar(cars[index]),
                onShowQr: () => showCarQrCodeDialog(
                  context,
                  car: cars[index],
                  username: username,
                  onCarUpdated: onCarUpdated,
                ),
              ),
            ),
    );
  }
}

class _CarSummaryCard extends StatelessWidget {
  const _CarSummaryCard({
    required this.car,
    required this.onOpenCard,
    required this.onAddReminder,
    required this.onEdit,
    required this.onShowQr,
  });

  final OilReminderConfig car;
  final VoidCallback onOpenCard;
  final VoidCallback? onAddReminder;
  final VoidCallback onEdit;
  final VoidCallback onShowQr;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = ReminderCalculator.evaluate(car);
    final muted = theme.colorScheme.onSurfaceVariant;
    final subtitle = [
      if (car.makeModelYearSummary.isNotEmpty &&
          car.makeModelYearSummary != car.carName)
        car.makeModelYearSummary,
      if (car.plateNumber.isNotEmpty)
        'اللوحة \u2066${car.plateNumber.trim()}\u2069'
      else if (car.vin.isNotEmpty)
        'الشاصي ${car.vin}',
    ].join(' · ');
    final oil = ReminderCalculator.formatOilSummary(car.oilBrand, car.oilType);
    final km = status.kmRemaining;
    final kmColor = switch (status.urgency) {
      ReminderUrgency.ok => null,
      ReminderUrgency.soon => AddadColors.statusSoonText,
      ReminderUrgency.overdue => const Color(0xFF9C1F18),
    };
    final surface = theme.brightness == Brightness.light
        ? Colors.white
        : theme.colorScheme.surfaceContainerHigh;
    final tile = theme.brightness == Brightness.light
        ? const Color(0xFFF7F9F8)
        : theme.colorScheme.surfaceContainerHighest;

    Widget metric(String label, String value, {Color? color}) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tile,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

    return Material(
      color: surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onOpenCard,
            child: Padding(
              padding: const EdgeInsets.all(16),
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
                              car.carName,
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (subtitle.isNotEmpty)
                              Text(
                                subtitle,
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusBadge(urgency: status.urgency),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      metric(
                        'بالمسافة',
                        km >= 0
                            ? 'باقٍ ${ReminderCalculator.formatNumber(km)} كم'
                            : 'تجاوز ${ReminderCalculator.formatNumber(-km)} كم',
                        color: kmColor,
                      ),
                      const SizedBox(width: 8),
                      metric(
                        'بالتاريخ',
                        ReminderCalculator.formatArabicDate(status.nextDueDate),
                        color: status.daysRemaining < 0
                            ? const Color(0xFF9C1F18)
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (oil.isNotEmpty) _Tag(oil, kind: _TagKind.gold),
                      _Tag(
                        'العداد ${ReminderCalculator.formatNumber(car.currentKm)}',
                      ),
                      ..._documentTags(car),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: theme.colorScheme.outlineVariant),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _FooterAction(
                  icon: Icons.dashboard_outlined,
                  label: 'البطاقة',
                  tooltip: 'عرض البطاقة',
                  onTap: onOpenCard,
                ),
                _FooterAction(
                  icon: Icons.add_alarm_outlined,
                  label: 'منبه',
                  tooltip: 'إضافة منبه مخصص',
                  onTap: onAddReminder,
                ),
                _FooterAction(
                  icon: Icons.edit_outlined,
                  label: 'تعديل',
                  tooltip: 'تعديل بيانات السيارة',
                  onTap: onEdit,
                ),
                _FooterAction(
                  icon: Icons.qr_code_2,
                  label: 'رمز QR',
                  tooltip: 'عرض رمز QR للسيارة',
                  onTap: onShowQr,
                  last: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One tag per document, or a single «الوثائق سارية» when all are valid.
  static List<Widget> _documentTags(OilReminderConfig car) {
    final docs = <(String, DateTime)>[
      if (car.insuranceExpiryDate != null)
        ('التأمين', car.insuranceExpiryDate!),
      if (car.inspectionExpiryDate != null)
        ('الفحص', car.inspectionExpiryDate!),
      if (car.roadStampExpiryDate != null) ('الجول', car.roadStampExpiryDate!),
    ];
    if (docs.isEmpty) return const [];
    final infos = [
      for (final (label, date) in docs)
        (label, ReminderCalculator.evaluateDocumentValidity(date)),
    ];
    if (infos.every((d) => d.$2.status == DocumentExpiryStatus.valid)) {
      return const [_Tag('الوثائق سارية', kind: _TagKind.good)];
    }
    return [
      for (final (label, info) in infos)
        switch (info.status) {
          DocumentExpiryStatus.valid =>
            _Tag(label, kind: _TagKind.good, icon: Icons.check),
          DocumentExpiryStatus.expiringSoon => _Tag(
              info.daysRemaining == 0
                  ? '$label ينتهي اليوم'
                  : '$label ${arabicDays(info.daysRemaining)}',
              kind: _TagKind.soon,
            ),
          DocumentExpiryStatus.expired =>
            _Tag('$label منتهية', kind: _TagKind.late),
        },
    ];
  }
}

enum _TagKind { neutral, gold, good, soon, late }

class _Tag extends StatelessWidget {
  const _Tag(this.text, {this.kind = _TagKind.neutral, this.icon});

  final String text;
  final _TagKind kind;

  /// Readex Pro has no ✓ glyph, so marks are icons.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (kind) {
      _TagKind.neutral => (const Color(0xFFEEF2F1), const Color(0xFF3E5254)),
      _TagKind.gold => (AddadColors.goldBg, const Color(0xFF7A5108)),
      _TagKind.good => (AddadColors.statusGoodBg, const Color(0xFF165E3A)),
      _TagKind.soon => (AddadColors.statusSoonBg, AddadColors.statusSoonText),
      _TagKind.late => (AddadColors.statusLateBg, const Color(0xFF9C1F18)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: TextStyle(fontSize: 12, color: fg)),
          if (icon != null) ...[
            const SizedBox(width: 3),
            Icon(icon, size: 13, color: fg),
          ],
        ],
      ),
    );
  }
}

class _FooterAction extends StatelessWidget {
  const _FooterAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color =
        onTap == null ? theme.disabledColor : theme.colorScheme.primary;
    return Expanded(
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: last
              ? null
              : BorderDirectional(
                  end: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
        ),
        child: Tooltip(
          message: tooltip,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: color),
                  const SizedBox(height: 2),
                  Text(label, style: TextStyle(fontSize: 11, color: color)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
