import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/screens/dashboard_screen.dart';
import 'package:oil_reminder_app/services/reminder_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

OilReminderConfig _car({
  required DateTime lastChange,
  required int lastKm,
  required int currentKm,
  required DateTime updatedAt,
  List<OilHistoryEntry> history = const [],
}) =>
    OilReminderConfig(
      carName: 'سيارة',
      lastChangeDate: lastChange,
      lastChangeKm: lastKm,
      currentKm: currentKm,
      currentKmUpdatedAt: updatedAt,
      intervalMonths: 6,
      intervalKm: 5000,
      earlyWarningDays: 7,
      earlyWarningKm: 500,
      reminderHour: 9,
      reminderMinute: 0,
      weeklyOdometerCheckIn: false,
      oilType: '5W-30',
      history: history,
    );

void main() {
  final now = DateTime(2026, 12, 17);

  test('a reading under a week old is used as it is', () {
    final e = ReminderCalculator.estimateOdometer(
      _car(
        lastChange: DateTime(2026, 9, 1),
        lastKm: 100000,
        currentKm: 103000,
        updatedAt: DateTime(2026, 12, 14),
      ),
      now: now,
    );
    expect(e.isEstimate, isFalse);
    expect(e.km, 103000);
  });

  test('an old reading is projected with the daily average', () {
    // 3,000 km in 60 days = 50 km a day; 30 days since the reading.
    final e = ReminderCalculator.estimateOdometer(
      _car(
        lastChange: DateTime(2026, 9, 18),
        lastKm: 100000,
        currentKm: 103000,
        updatedAt: DateTime(2026, 11, 17),
      ),
      now: now,
    );
    expect(e.dailyKm, closeTo(50, 0.01));
    expect(e.isEstimate, isTrue);
    expect(e.km, 104500);
  });

  test('no driving known: no estimate', () {
    final e = ReminderCalculator.estimateOdometer(
      _car(
        lastChange: DateTime(2026, 9, 1),
        lastKm: 100000,
        currentKm: 100000,
        updatedAt: DateTime(2026, 9, 1),
      ),
      now: now,
    );
    expect(e.isEstimate, isFalse);
    expect(e.km, 100000);
  });

  test('older oil changes in the history feed the average', () {
    final e = ReminderCalculator.estimateOdometer(
      _car(
        lastChange: DateTime(2026, 11, 1),
        lastKm: 110000,
        currentKm: 110000,
        updatedAt: DateTime(2026, 11, 1),
        history: [
          OilHistoryEntry(
            id: 'h',
            changedAt: DateTime(2026, 5, 5), // 180 days earlier
            odometerKm: 101000,
          ),
        ],
      ),
      now: now,
    );
    expect(e.dailyKm, closeTo(50, 0.01));
    expect(e.km, 110000 + 50 * 46);
    expect(e.isEstimate, isTrue);
  });

  testWidgets('the home panel marks an estimate «تقريبي»', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final today = DateTime.now();
    final car = _car(
      lastChange: today.subtract(const Duration(days: 90)),
      lastKm: 100000,
      currentKm: 103000,
      updatedAt: today.subtract(const Duration(days: 30)),
    );
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: DashboardScreen(
        cars: [car],
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        onCarUpdated: (_) {},
        onEditCar: (_) {},
        onAddCar: () {},
      ),
    ));
    await tester.pumpAndSettle();
    // 50 km a day for 30 days: 104,500 now, 500 km left.
    expect(find.text('كم متبقية · تقريبي'), findsOneWidget);
    expect(find.textContaining('العداد تقريباً 104,500'), findsOneWidget);
    expect(find.text('500'), findsOneWidget);
  });
}
