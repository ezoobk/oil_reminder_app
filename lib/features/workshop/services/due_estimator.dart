import 'dart:math' as math;

import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';

/// What decided a car's estimated due date.
enum DueBasis {
  /// Average daily driving reaches the next change's mileage first.
  mileage,

  /// The oil's time limit comes first, or the car's driving is unknown.
  date,
}

/// When a workshop customer's next oil change is due, estimated on the
/// workshop's side from the car's own service records.
class DueEstimate {
  const DueEstimate({
    required this.dueDate,
    required this.basis,
    required this.daysUntilDue,
    this.dailyKm,
    this.kmRemaining,
  });

  /// The earlier of the date limit and the mileage estimate.
  final DateTime dueDate;
  final DueBasis basis;

  /// Negative when overdue.
  final int daysUntilDue;

  /// Average km per day between this car's visits; null with a single visit
  /// or no distance driven between visits.
  final double? dailyKm;

  /// Estimated km left today; null when [dailyKm] is unknown.
  final int? kmRemaining;

  bool get isOverdue => daysUntilDue < 0;

  /// «مستحقون هذا الأسبوع»: due within the next 7 days, or already overdue.
  bool get isDueThisWeek => daysUntilDue <= 7;

  bool get drivingKnown => dailyKm != null;
}

class DueEstimator {
  const DueEstimator._();

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _daysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays;

  /// Estimates the next change from one car's [records] (any order).
  /// Returns null when there are none.
  static DueEstimate? estimate(
    List<WorkshopServiceRecord> records, {
    DateTime? now,
  }) {
    if (records.isEmpty) return null;
    final today = _day(now ?? DateTime.now());
    final sorted = [...records]
      ..sort((a, b) => b.servicedAt.compareTo(a.servicedAt));
    final last = sorted.first;
    final lastDay = _day(last.servicedAt);

    final byDate =
        ReminderCalculator.addMonths(lastDay, last.nextIntervalMonths);

    // Average driving between the oldest and newest visit of this car.
    double? daily;
    final first = sorted.last;
    final spanDays = _daysBetween(first.servicedAt, last.servicedAt);
    final spanKm = last.odometerKm - first.odometerKm;
    if (sorted.length >= 2 && spanDays > 0 && spanKm > 0) {
      daily = spanKm / spanDays;
    }

    var dueDate = byDate;
    var basis = DueBasis.date;
    int? kmRemaining;
    if (daily != null) {
      final sinceLast = math.max(0, _daysBetween(lastDay, today));
      final estimatedNow = last.odometerKm + daily * sinceLast;
      final dueKm = last.odometerKm + last.nextIntervalKm;
      kmRemaining = (dueKm - estimatedNow).round();
      final byKm = lastDay.add(
        Duration(days: (last.nextIntervalKm / daily).floor()),
      );
      if (byKm.isBefore(byDate)) {
        dueDate = byKm;
        basis = DueBasis.mileage;
      }
    }

    return DueEstimate(
      dueDate: dueDate,
      basis: basis,
      daysUntilDue: _daysBetween(today, dueDate),
      dailyKm: daily,
      kmRemaining: kmRemaining,
    );
  }

  /// The records of the car a customer summary stands for.
  static List<WorkshopServiceRecord> recordsForCar(
    List<WorkshopServiceRecord> records,
    WorkshopCustomerSummary summary,
  ) {
    final code = summary.carCode.trim().toUpperCase();
    final id = summary.carId.trim();
    return records.where((r) {
      final rc = r.carCode.trim().toUpperCase();
      if (code.isNotEmpty && rc.isNotEmpty) return rc == code;
      return id.isNotEmpty && r.carId.trim() == id;
    }).toList();
  }

  /// Customers due this week, nearest first (overdue at the top).
  static List<(WorkshopCustomerSummary, DueEstimate)> dueThisWeek({
    required List<WorkshopCustomerSummary> summaries,
    required List<WorkshopServiceRecord> records,
    DateTime? now,
  }) {
    final due = <(WorkshopCustomerSummary, DueEstimate)>[];
    for (final s in summaries) {
      final e = estimate(recordsForCar(records, s), now: now);
      if (e != null && e.isDueThisWeek) due.add((s, e));
    }
    due.sort((a, b) => a.$2.dueDate.compareTo(b.$2.dueDate));
    return due;
  }
}
