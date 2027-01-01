import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/screens/workshop_customers_screen.dart';
import 'package:oil_reminder_app/features/workshop/services/due_estimator.dart';
import 'package:oil_reminder_app/features/workshop/services/loyalty_engine.dart';

WorkshopServiceRecord _r(
  String code,
  DateTime at,
  int km, {
  int intervalKm = 5000,
  int months = 6,
  int visit = 1,
}) =>
    WorkshopServiceRecord(
      id: '$code-$km',
      workshopId: 'ws-1',
      carCode: code,
      carSummary: code,
      servicedAt: at,
      odometerKm: km,
      oilType: '5W-30',
      nextIntervalKm: intervalKm,
      nextIntervalMonths: months,
      visitNumber: visit,
    );

void main() {
  final now = DateTime(2026, 12, 17);

  test('one visit: due by date, driving unknown', () {
    final e = DueEstimator.estimate(
      [_r('A', DateTime(2026, 7, 1), 100000)],
      now: now,
    )!;
    expect(e.basis, DueBasis.date);
    expect(e.dueDate, DateTime(2027, 1, 1));
    expect(e.daysUntilDue, 15);
    expect(e.drivingKnown, isFalse);
    expect(e.kmRemaining, isNull);
    expect(e.isDueThisWeek, isFalse);
  });

  test('heavy driver: mileage comes before the date limit', () {
    // 50 km a day: 5,000 km take 100 days, before the 6-month limit.
    final e = DueEstimator.estimate(
      [
        _r('A', DateTime(2026, 5, 1), 90000),
        _r('A', DateTime(2026, 9, 8), 95000, visit: 2), // 130 days later
      ],
      now: now,
    )!;
    expect(e.dailyKm, closeTo(5000 / 130, 0.001));
    expect(e.basis, DueBasis.mileage);
    // 5,000 / 38.46 = 130 days after 8 Sep = 16 Jan.
    expect(e.dueDate, DateTime(2027, 1, 16));
    expect(e.kmRemaining, 5000 - (5000 / 130 * 100).round());
  });

  test('light driver: the date limit comes first', () {
    final e = DueEstimator.estimate(
      [
        _r('A', DateTime(2025, 12, 1), 50000),
        _r('A', DateTime(2026, 6, 20), 52000, visit: 2),
      ],
      now: now,
    )!;
    expect(e.basis, DueBasis.date);
    expect(e.dueDate, DateTime(2026, 12, 20));
    expect(e.isDueThisWeek, isTrue);
    expect(e.isOverdue, isFalse);
  });

  test('overdue cars count as due this week', () {
    final e = DueEstimator.estimate(
      [_r('A', DateTime(2026, 6, 1), 100000)],
      now: now,
    )!;
    expect(e.isOverdue, isTrue);
    expect(e.daysUntilDue, -16);
    expect(e.isDueThisWeek, isTrue);
  });

  test('a reading lower than the previous one gives no driving average', () {
    final e = DueEstimator.estimate(
      [
        _r('A', DateTime(2026, 5, 1), 90000),
        _r('A', DateTime(2026, 9, 1), 89000, visit: 2),
      ],
      now: now,
    )!;
    expect(e.drivingKnown, isFalse);
    expect(e.basis, DueBasis.date);
  });

  test('dueThisWeek lists only due cars, overdue first', () {
    final records = [
      _r('LATE', DateTime(2026, 5, 1), 1000),
      _r('SOON', DateTime(2026, 6, 20), 1000),
      _r('LATER', DateTime(2026, 11, 1), 1000),
    ];
    final summaries = LoyaltyEngine.buildCustomerSummaries(
      records: records,
      rules: const [],
      scope: LoyaltyTrackingScope.perCar,
    );
    final due = DueEstimator.dueThisWeek(
      summaries: summaries,
      records: records,
      now: now,
    );
    expect(due.map((d) => d.$1.carCode), ['LATE', 'SOON']);
  });

  test('WhatsApp numbers use the international Libyan form', () {
    expect(whatsAppNumber('0912345678'), '218912345678');
    expect(whatsAppNumber('+218 91 234 5678'), '218912345678');
    expect(whatsAppNumber('00218912345678'), '218912345678');
    expect(whatsAppNumber('123'), '');
    expect(whatsAppNumber(''), '');
  });
}
