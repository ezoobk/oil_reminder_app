import 'dart:convert';
import 'dart:typed_data';

import '../../../models/oil_reminder_config.dart';
import '../models/fleet_expense.dart';
import 'fleet_status.dart';

/// One month's report as a CSV file that Excel and Google Sheets open in
/// Arabic: a row per vehicle with its totals, then every expense.
class FleetMonthReport {
  const FleetMonthReport({
    required this.companyName,
    required this.year,
    required this.month,
    required this.cars,
    required this.expenses,
  });

  final String companyName;
  final int year;
  final int month;
  final List<OilReminderConfig> cars;
  final List<FleetExpense> expenses;

  static const months = [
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

  String get monthLabel => '${months[month - 1]} $year';

  String get fileName =>
      'addad-fleet-$year-${month.toString().padLeft(2, '0')}.csv';

  bool _inMonth(DateTime d) => d.year == year && d.month == month;

  /// Expenses and oil changes (with their cost) of the month, oldest first.
  List<_Line> get lines {
    final byId = {for (final c in cars) c.id: c};
    return [
      for (final e in expenses)
        if (_inMonth(e.spentOn) && byId.containsKey(e.vehicleId))
          _Line(
            date: e.spentOn,
            car: byId[e.vehicleId]!,
            kind: e.category.label,
            description: e.description,
            vendor: e.vendor,
            odometer: e.odometerKm,
            amount: e.amountLyd,
          ),
      for (final c in cars)
        for (final h in c.history)
          if (_inMonth(h.changedAt))
            _Line(
              date: h.changedAt,
              car: c,
              kind: 'تغيير زيت',
              description: [h.oilBrand, h.oilType]
                  .where((s) => s.trim().isNotEmpty)
                  .join(' '),
              vendor: h.workshopName,
              odometer: h.odometerKm,
              amount: h.costLyd,
            ),
    ]..sort((a, b) => a.date.compareTo(b.date));
  }

  double get total => lines.fold(0, (s, l) => s + (l.amount ?? 0));

  static String _cell(Object? v) {
    final t = (v ?? '').toString();
    // Formulas typed in a description must not run in a spreadsheet.
    final safe = RegExp(r'^[=+\-@]').hasMatch(t) ? "'$t" : t;
    return '"${safe.replaceAll('"', '""')}"';
  }

  static String _amount(double? v) => v == null ? '' : v.toStringAsFixed(3);

  static String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String toCsv({DateTime? now}) {
    final all = lines;
    final rows = <List<Object?>>[
      ['تقرير الأسطول', companyName],
      ['الشهر', monthLabel],
      ['عدد المركبات', cars.length],
      ['مجموع المصاريف (د.ل)', _amount(total)],
      [],
      [
        'المركبة',
        'اللوحة',
        'القسم',
        'العداد الحالي',
        'الحالة',
        'عدد العمليات',
        'المجموع (د.ل)'
      ],
      for (final s in FleetVehicleStatus.sortedByAttention(cars, now: now))
        () {
          final own = all.where((l) => l.car.id == s.car.id);
          return [
            s.car.carName,
            s.car.plateNumber,
            (s.car.groupLabel ?? '').trim(),
            s.car.currentKm,
            '${s.level.label}: ${s.reason}',
            own.length,
            _amount(own.fold<double>(0, (t, l) => t + (l.amount ?? 0))),
          ];
        }(),
      [],
      [
        'التاريخ',
        'المركبة',
        'اللوحة',
        'النوع',
        'الوصف',
        'الورشة أو المورّد',
        'العداد',
        'المبلغ (د.ل)'
      ],
      for (final l in all)
        [
          _date(l.date),
          l.car.carName,
          l.car.plateNumber,
          l.kind,
          l.description,
          l.vendor,
          l.odometer ?? '',
          _amount(l.amount),
        ],
    ];
    return rows.map((r) => r.map(_cell).join(',')).join('\r\n');
  }

  /// UTF-8 with a BOM, so Excel reads the Arabic correctly.
  Uint8List toBytes({DateTime? now}) =>
      Uint8List.fromList([0xEF, 0xBB, 0xBF, ...utf8.encode(toCsv(now: now))]);
}

class _Line {
  const _Line({
    required this.date,
    required this.car,
    required this.kind,
    required this.description,
    required this.vendor,
    required this.odometer,
    required this.amount,
  });

  final DateTime date;
  final OilReminderConfig car;
  final String kind;
  final String description;
  final String vendor;
  final int? odometer;
  final double? amount;
}
