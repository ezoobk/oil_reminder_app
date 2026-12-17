import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_storage_service.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/screens/car_form_screen.dart';
import 'package:oil_reminder_app/screens/dashboard_screen.dart';
import 'package:oil_reminder_app/widgets/addad_brand.dart';
import 'package:shared_preferences/shared_preferences.dart';

OilReminderConfig _car({List<OilHistoryEntry> history = const []}) {
  final now = DateTime.now();
  return OilReminderConfig(
    id: 'c1',
    carName: 'تويوتا كورولا 2021',
    lastChangeDate: now,
    lastChangeKm: 100000,
    currentKm: 104150,
    currentKmUpdatedAt: now,
    intervalMonths: 6,
    intervalKm: 5000,
    earlyWarningDays: 7,
    earlyWarningKm: 1000,
    reminderHour: 9,
    reminderMinute: 0,
    weeklyOdometerCheckIn: false,
    oilType: '5W-30',
    history: history,
  );
}

Widget _app(Widget child, {double textScale = 1}) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, w) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: w!,
      ),
      home: child,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('arabicDays follows Arabic number agreement', () {
    expect(arabicDays(1), 'يوم واحد');
    expect(arabicDays(2), 'يومان');
    expect(arabicDays(7), '7 أيام');
    expect(arabicDays(42), '42 يوماً');
    expect(arabicDays(-4), '4 أيام');
    expect(arabicDays(100), '100 يوم');
    expect(arabicDays(110), '110 أيام');
    expect(arabicDays(150), '150 يوماً');
  });

  testWidgets('greets the user, shows km left, and links to ورشتي',
      (tester) async {
    final storage = WorkshopStorageService();
    await storage.saveLoyaltyRules('ws-1', [
      LoyaltyRule(
        id: 'g',
        workshopId: 'ws-1',
        title: 'g',
        requiredVisits: 5,
        isRecurring: false,
        rewardType: LoyaltyRewardType.freeGift,
        giftTitle: 'فلتر مجاني',
        createdAt: DateTime(2026),
      ),
    ]);
    var opened = 0;
    final car = _car(history: [
      for (var i = 0; i < 3; i++)
        OilHistoryEntry(
          id: 'h$i',
          changedAt: DateTime(2026, 1 + i),
          odometerKm: 90000 + i * 5000,
          workshopId: 'ws-1',
          workshopName: 'مركز النخبة',
        ),
    ]);

    await tester.pumpWidget(_app(DashboardScreen(
      cars: [car],
      selectedIndex: 0,
      onSelectedIndexChanged: (_) {},
      onCarUpdated: (_) {},
      onEditCar: (_) {},
      onAddCar: () {},
      greetingName: 'أحمد محمد',
      onOpenMyWorkshop: () => opened++,
      workshopStorage: storage,
    )));
    await tester.pumpAndSettle();

    expect(find.text('أهلاً، أحمد'), findsOneWidget);
    expect(find.text('850'), findsOneWidget);
    expect(find.text('كم متبقية'), findsOneWidget);
    expect(find.text('اقترب الموعد'), findsOneWidget);

    final tile = find.text('ورشتي · مركز النخبة');
    await tester.ensureVisible(tile);
    expect(find.text('بقيت زيارتان على فلتر مجاني'), findsOneWidget);
    await tester.tap(tile);
    expect(opened, 1);
  });

  testWidgets('the gauge does not overflow with large system text',
      (tester) async {
    await tester.pumpWidget(_app(
      DashboardScreen(
        cars: [_car()],
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        onCarUpdated: (_) {},
        onEditCar: (_) {},
        onAddCar: () {},
      ),
      textScale: 1.6,
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(OdometerGauge), findsOneWidget);
  });

  testWidgets('a car is deleted from its edit form, after confirming',
      (tester) async {
    var deleted = 0;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => CarFormScreen(
                initialCar: _car(),
                onDelete: () => deleted++,
              ),
            )),
            child: const Text('open'),
          ),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final delete = find.text('حذف السيارة');
    await tester.ensureVisible(delete);
    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(deleted, 0);

    await tester.tap(delete);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.byType(CarFormScreen), findsNothing);
  });
}
