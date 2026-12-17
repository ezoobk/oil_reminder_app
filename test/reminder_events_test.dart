import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/services/analytics_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

OilReminderConfig _car(String id,
        {required int currentKm, DateTime? lastChange}) =>
    OilReminderConfig(
      id: id,
      carName: id,
      lastChangeDate: lastChange ?? DateTime(2026, 11, 1),
      lastChangeKm: 100000,
      currentKm: currentKm,
      currentKmUpdatedAt: DateTime(2026, 12, 15),
      intervalMonths: 6,
      intervalKm: 5000,
      earlyWarningDays: 7,
      earlyWarningKm: 500,
      reminderHour: 9,
      reminderMinute: 0,
      weeklyOdometerCheckIn: false,
      oilType: '5W-30',
      history: const [],
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  final now = DateTime(2026, 12, 17);

  test('reminder_sent: once per car and change cycle, only when due', () async {
    final sent = <Map<String, dynamic>>[];
    Future<void> send(Map<String, dynamic> p) async => sent.add(p);
    final cars = [
      _car('soon', currentKm: 104700), // 300 km left: inside the 500 km window
      _car('fine', currentKm: 101000),
    ];

    expect(
      await AnalyticsService.instance
          .logDueReminders(cars, now: now, send: send),
      1,
    );
    expect(sent.single['car_id'], 'soon');
    expect(sent.single['urgency'], 'soon');
    expect(sent.single['km_remaining'], 300);

    // The same cycle is not logged again.
    expect(
      await AnalyticsService.instance
          .logDueReminders(cars, now: now, send: send),
      0,
    );

    // After an oil change (new cycle), it can be logged again later.
    final changed = [
      _car('soon', currentKm: 109800, lastChange: DateTime(2026, 12, 16)),
    ];
    final afterChange = [
      changed.first.copyWith(lastChangeKm: 105000),
    ];
    expect(
      await AnalyticsService.instance
          .logDueReminders(afterChange, now: now, send: send),
      1,
    );
  });
}
