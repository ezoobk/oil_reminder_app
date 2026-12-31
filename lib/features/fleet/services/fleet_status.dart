import 'package:flutter/material.dart';

import '../../../models/oil_reminder_config.dart';
import '../../../services/reminder_calculator.dart';
import '../../../theme/addad_theme.dart';
import '../models/fleet_expense.dart';

/// A plate such as «5-2210» kept left to right inside Arabic text.
String plateText(String plate) => '\u2066${plate.trim()}\u2069';

/// How urgently a vehicle needs the manager, worst first.
enum FleetVehicleLevel {
  late('متأخر', AddadColors.statusLate, AddadColors.statusLateBg),
  soon('اقترب', AddadColors.statusSoon, AddadColors.statusSoonBg),
  stale('عداد قديم', AddadColors.goldText, AddadColors.goldBg),
  ok('سليم', AddadColors.statusGood, AddadColors.statusGoodBg);

  const FleetVehicleLevel(this.label, this.color, this.background);

  final String label;
  final Color color;
  final Color background;

  bool get needsAttention => this != FleetVehicleLevel.ok;
}

/// What the vehicle list and the summary say about one vehicle.
class FleetVehicleStatus {
  const FleetVehicleStatus({
    required this.car,
    required this.level,
    required this.reason,
    required this.reading,
    required this.daysSinceReading,
    required this.oil,
    required this.expiringDocuments,
    required this.expiredDocuments,
  });

  /// A reading older than this makes the mileage date uncertain.
  static const int staleAfterDays = 14;

  final OilReminderConfig car;
  final FleetVehicleLevel level;

  /// «الفحص الفني منتهٍ»، «تغيير زيت بعد 320 كم»...
  final String reason;

  /// «العداد 124,772 · حُدّث قبل يومين».
  final String reading;
  final int daysSinceReading;
  final ReminderStatus oil;

  /// Documents ending within 30 days, and those already ended.
  final List<String> expiringDocuments;
  final List<String> expiredDocuments;

  /// Oil change due within [days] days or 300 km.
  bool dueWithin(int days) =>
      oil.urgency == ReminderUrgency.overdue ||
      oil.daysRemaining <= days ||
      oil.kmRemaining <= 300;

  static String agoLabel(int days) => switch (days) {
        <= 0 => 'اليوم',
        1 => 'أمس',
        2 => 'قبل يومين',
        <= 10 => 'قبل $days أيام',
        _ => 'قبل $days يوماً',
      };

  static FleetVehicleStatus of(OilReminderConfig car, {DateTime? now}) {
    final today = now ?? DateTime.now();
    final oil = ReminderCalculator.evaluate(car, now: today);
    final days = DateTime(today.year, today.month, today.day)
        .difference(DateTime(car.currentKmUpdatedAt.year,
            car.currentKmUpdatedAt.month, car.currentKmUpdatedAt.day))
        .inDays;

    final expiring = <String>[];
    final expired = <String>[];
    for (final (label, date) in [
      ('التأمين', car.insuranceExpiryDate),
      ('الفحص الفني', car.inspectionExpiryDate),
      ('دمغة الجول', car.roadStampExpiryDate),
    ]) {
      if (date == null) continue;
      final info =
          ReminderCalculator.evaluateDocumentValidity(date, now: today);
      switch (info.status) {
        case DocumentExpiryStatus.expired:
          expired.add(label);
        case DocumentExpiryStatus.expiringSoon:
          expiring.add(label);
        case DocumentExpiryStatus.valid:
          break;
      }
    }

    final km = ReminderCalculator.formatNumber;
    final FleetVehicleLevel level;
    final String reason;
    if (expired.isNotEmpty) {
      level = FleetVehicleLevel.late;
      reason = '${expired.first} منتهٍ';
    } else if (oil.urgency == ReminderUrgency.overdue) {
      level = FleetVehicleLevel.late;
      reason = oil.kmRemaining < 0
          ? 'تغيير الزيت متأخر ${km(-oil.kmRemaining)} كم'
          : 'موعد تغيير الزيت فات';
    } else if (oil.urgency == ReminderUrgency.soon) {
      level = FleetVehicleLevel.soon;
      reason = oil.trigger == DueTrigger.date
          ? 'تغيير زيت بعد ${oil.daysRemaining} يوماً'
          : 'تغيير زيت بعد ${km(oil.kmRemaining)} كم';
    } else if (expiring.isNotEmpty) {
      level = FleetVehicleLevel.soon;
      reason = '${expiring.first} ينتهي قريباً';
    } else if (days > staleAfterDays) {
      level = FleetVehicleLevel.stale;
      reason = 'الموعد غير مؤكد';
    } else {
      level = FleetVehicleLevel.ok;
      reason = 'تغيير زيت بعد ${km(oil.kmRemaining)} كم';
    }

    return FleetVehicleStatus(
      car: car,
      level: level,
      reason: reason,
      reading: days > staleAfterDays
          ? 'العداد ${km(car.currentKm)} · آخر تحديث ${agoLabel(days)}'
          : 'العداد ${km(car.currentKm)} · حُدّث ${agoLabel(days)}',
      daysSinceReading: days,
      oil: oil,
      expiringDocuments: expiring,
      expiredDocuments: expired,
    );
  }

  /// Worst first, then the closest oil change.
  static List<FleetVehicleStatus> sortedByAttention(
    List<OilReminderConfig> cars, {
    DateTime? now,
  }) =>
      [for (final c in cars) of(c, now: now)]..sort((a, b) {
          final byLevel = a.level.index.compareTo(b.level.index);
          if (byLevel != 0) return byLevel;
          return a.oil.kmRemaining.compareTo(b.oil.kmRemaining);
        });
}

/// The numbers at the top of the summary.
class FleetSummary {
  const FleetSummary({
    required this.vehicleCount,
    required this.dueThisWeek,
    required this.documentsEnding,
    required this.staleReadings,
    required this.spentThisMonth,
    required this.spentThisYear,
  });

  final int vehicleCount;
  final int dueThisWeek;
  final int documentsEnding;
  final int staleReadings;
  final double spentThisMonth;
  final double spentThisYear;

  static FleetSummary of(
    List<OilReminderConfig> cars,
    List<FleetExpense> expenses, {
    DateTime? now,
  }) {
    final today = now ?? DateTime.now();
    final statuses = [
      for (final c in cars) FleetVehicleStatus.of(c, now: today)
    ];
    final ids = {for (final c in cars) c.id};
    double month = 0, year = 0;
    void addSpend(DateTime when, double amount) {
      if (when.year != today.year) return;
      year += amount;
      if (when.month == today.month) month += amount;
    }

    for (final e in expenses) {
      if (ids.contains(e.vehicleId)) addSpend(e.spentOn, e.amountLyd);
    }
    // Oil changes keep their cost in the car's history.
    for (final c in cars) {
      for (final h in c.history) {
        if (h.costLyd != null) addSpend(h.changedAt, h.costLyd!);
      }
    }

    return FleetSummary(
      vehicleCount: cars.length,
      dueThisWeek: statuses.where((s) => s.dueWithin(7)).length,
      documentsEnding: statuses
          .where((s) =>
              s.expiringDocuments.isNotEmpty || s.expiredDocuments.isNotEmpty)
          .length,
      staleReadings: statuses
          .where((s) => s.daysSinceReading > FleetVehicleStatus.staleAfterDays)
          .length,
      spentThisMonth: month,
      spentThisYear: year,
    );
  }
}
