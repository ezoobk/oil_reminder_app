import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/fleet/models/fleet_expense.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_expense_form_screen.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_summary_screen.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_vehicles_screen.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_expense_service.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_status.dart';
import 'package:oil_reminder_app/main.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 31, 10);

OilReminderConfig _car(
  String id,
  String name, {
  int current = 100000,
  int last = 99000,
  DateTime? lastChange,
  DateTime? readAt,
  DateTime? inspection,
  String plate = '',
}) =>
    OilReminderConfig.initial(id: id, now: _now).copyWith(
      carName: name,
      plateNumber: plate,
      currentKm: current,
      lastChangeKm: last,
      lastChangeDate: lastChange ?? DateTime(2026, 12, 1),
      currentKmUpdatedAt: readAt ?? _now,
      intervalKm: 5000,
      intervalMonths: 6,
      inspectionExpiryDate: inspection,
    );

class _FakeRemote implements FleetExpenseRemote {
  _FakeRemote(this.userId);

  @override
  String? userId;
  bool offline = false;
  final Set<String> refuseVehicles = {};
  final Map<String, FleetExpense> rows = {};

  void _check() {
    if (offline) throw Exception('offline');
  }

  @override
  Future<void> upsert(FleetExpense e) async {
    _check();
    if (refuseVehicles.contains(e.vehicleId)) throw Exception('fk');
    rows[e.id] = e.copyWith(synced: true);
  }

  @override
  Future<void> delete(String id) async {
    _check();
    rows.remove(id);
  }

  @override
  Future<List<FleetExpense>> fetchAll() async {
    _check();
    return rows.values.toList();
  }
}

FleetExpense _expense(String vehicle, double amount, DateTime on,
        {ExpenseCategory category = ExpenseCategory.fuel}) =>
    FleetExpense(
      id: FleetExpenseService.newId(),
      vehicleId: vehicle,
      category: category,
      amountLyd: amount,
      spentOn: on,
    );

Widget _app(Widget home) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: home,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('vehicle status', () {
    test('worst first: expired document, overdue, soon, stale, fine', () {
      final cars = [
        _car('ok', 'سليمة', current: 100500, last: 100000),
        _car('stale', 'قديمة',
            current: 100500, last: 100000, readAt: DateTime(2026, 12, 1)),
        _car('soon', 'قريبة', current: 104800, last: 100000),
        _car('late', 'متأخرة', current: 106000, last: 100000),
        _car('doc', 'فحص منتهٍ',
            current: 100500, last: 100000, inspection: DateTime(2026, 12, 20)),
      ];
      final s = FleetVehicleStatus.sortedByAttention(cars, now: _now);
      expect(s.map((e) => e.car.id).take(2).toSet(), {'late', 'doc'});
      expect(s.map((e) => e.car.id).skip(2), ['soon', 'stale', 'ok']);
      final byId = {for (final e in s) e.car.id: e};
      expect(byId['doc']!.reason, 'الفحص الفني منتهٍ');
      expect(byId['late']!.reason, 'تغيير الزيت متأخر 1,000 كم');
      expect(byId['soon']!.reason, 'تغيير زيت بعد 200 كم');
      expect(byId['stale']!.reason, 'الموعد غير مؤكد');
      expect(byId['stale']!.reading, 'العداد 100,500 · آخر تحديث قبل 30 يوماً');
      expect(byId['ok']!.level, FleetVehicleLevel.ok);
    });

    test('summary counts and this month\'s spending', () {
      final cars = [
        _car('a', 'أ', current: 104800, last: 100000),
        _car('b', 'ب',
            readAt: DateTime(2026, 11, 1), inspection: DateTime(2027, 1, 10)),
      ];
      final summary = FleetSummary.of(
          cars,
          [
            _expense('a', 100, DateTime(2026, 12, 5)),
            _expense('b', 50.5, DateTime(2026, 12, 30)),
            _expense('a', 999, DateTime(2026, 11, 30)),
            _expense('gone', 1000, DateTime(2026, 12, 30)),
          ],
          now: _now);
      expect(summary.vehicleCount, 2);
      expect(summary.dueThisWeek, 1);
      expect(summary.documentsEnding, 1);
      expect(summary.staleReadings, 1);
      expect(summary.spentThisMonth, 150.5);
      expect(summary.spentThisYear, 1149.5);
    });
  });

  test('amounts typed in any form', () {
    expect(formatLyd(1250.5), '1,250.500 د.ل');
    expect(formatLyd(40), '40 د.ل');
  });

  group('expenses', () {
    test('saved on the phone first, sent when the server is back', () async {
      final remote = _FakeRemote('fleet-1')..offline = true;
      final service = FleetExpenseService(accountId: 'fleet-1', remote: remote);
      await service.load();
      final e = _expense('v1', 120, DateTime(2026, 12, 30));
      await service.add(e);
      expect(service.items.single.synced, isFalse);
      expect(await service.sync(), isFalse);

      remote.offline = false;
      expect(await service.sync(), isTrue);
      expect(remote.rows.keys, [e.id]);
      expect(service.items.single.synced, isTrue);

      // Kept across a restart.
      final again = FleetExpenseService(accountId: 'fleet-1', remote: remote);
      await again.load();
      expect(again.items.single.id, e.id);
    });

    test('an expense on a vehicle not on the server yet waits', () async {
      final remote = _FakeRemote('fleet-1')..refuseVehicles.add('new-car');
      final service = FleetExpenseService(accountId: 'fleet-1', remote: remote);
      await service.add(_expense('new-car', 10, DateTime(2026, 12, 30)));
      await service.sync();
      expect(service.items.single.synced, isFalse);
      remote.refuseVehicles.clear();
      await service.sync();
      expect(service.items.single.synced, isTrue);
    });

    test('a delete made offline reaches the server later', () async {
      final remote = _FakeRemote('fleet-1');
      final service = FleetExpenseService(accountId: 'fleet-1', remote: remote);
      final e = _expense('v1', 10, DateTime(2026, 12, 30));
      await service.add(e);
      remote.offline = true;
      await service.remove(e.id);
      expect(service.items, isEmpty);
      remote.offline = false;
      await service.sync();
      expect(remote.rows, isEmpty);
      expect(service.items, isEmpty);
    });

    test('another account on this phone does not send anything', () async {
      final remote = _FakeRemote('someone-else');
      final service = FleetExpenseService(accountId: 'fleet-1', remote: remote);
      await service.add(_expense('v1', 10, DateTime(2026, 12, 30)));
      expect(remote.rows, isEmpty);
      expect(service.items, hasLength(1));
    });
  });

  testWidgets('vehicle list: needs attention first, then all, and search',
      (tester) async {
    OilReminderConfig? opened;
    await tester.pumpWidget(_app(FleetVehiclesScreen(
      cars: [
        _car('ok', 'مركبة 4 · توسان',
            current: 100500, last: 100000, plate: '5-111'),
        _car('late', 'مركبة 3 · هايلكس',
            current: 106000, last: 100000, plate: '5-222'),
      ],
      companyName: 'مكتب النجمة',
      onOpenVehicle: (c) => opened = c,
      onAddVehicle: () {},
      now: _now,
    )));
    await tester.pumpAndSettle();
    expect(find.text('مكتب النجمة'), findsOneWidget);
    expect(find.text('2 مركبة'), findsOneWidget);
    expect(find.text('مركبة 3 · هايلكس'), findsOneWidget);
    expect(find.text('مركبة 4 · توسان'), findsNothing);
    expect(find.text('متأخر'), findsOneWidget);

    await tester.tap(find.text('الكل (2)'));
    await tester.pumpAndSettle();
    expect(find.text('مركبة 4 · توسان'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '5-111');
    await tester.pumpAndSettle();
    expect(find.text('مركبة 3 · هايلكس'), findsNothing);
    await tester.tap(find.text('مركبة 4 · توسان'));
    expect(opened?.id, 'ok');
  });

  testWidgets('expense form refuses an empty amount and pops the expense',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    FleetExpense? saved;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          saved = await Navigator.of(context).push<FleetExpense>(
            MaterialPageRoute(
              builder: (_) => FleetExpenseFormScreen(
                car: _car('v1', 'مركبة 1', current: 124772),
                now: _now,
              ),
            ),
          );
        },
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل المبلغ'), findsOneWidget);

    await tester.tap(find.text('إطارات'));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'المبلغ (د.ل) *'), '٨٥٠٫٥');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'الوصف'), 'إطارات أمامية');
    await tester.tap(find.text('حفظ المصروف'));
    await tester.pumpAndSettle();
    expect(saved?.amountLyd, 850.5);
    expect(saved?.category, ExpenseCategory.tires);
    expect(saved?.odometerKm, 124772);
    expect(saved?.title, 'إطارات أمامية');
  });

  testWidgets('summary on a computer shows the numbers and a table',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final expenses = FleetExpenseService(
        accountId: 'fleet-1', remote: _FakeRemote('fleet-1'));
    await expenses.add(_expense('late', 300, DateTime(2026, 12, 10)));
    await tester.pumpWidget(_app(FleetSummaryScreen(
      cars: [
        _car('late', 'مركبة 3', current: 106000, last: 100000),
        _car('ok', 'مركبة 4', current: 100500, last: 100000),
      ],
      expenses: expenses,
      companyName: 'مكتب النجمة',
      onOpenVehicle: (_) {},
      now: _now,
    )));
    await tester.pumpAndSettle();
    expect(find.text('ملخص الأسطول'), findsOneWidget);
    expect(find.text('300 د.ل'), findsOneWidget);
    expect(find.byType(DataTable), findsOneWidget);
    expect(find.text('مركبة 3'), findsOneWidget);
    expect(find.text('مركبة 4'), findsNothing);
  });

  testWidgets('a new fleet signs up and lands on its vehicle list',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const OilReminderApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('أسطول'));
    await tester.pumpAndSettle();
    expect(find.text('عدّاد للأساطيل'), findsOneWidget);
    await tester.tap(find.text('تسجيل أسطول جديد'));
    await tester.pumpAndSettle();

    await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم الشركة أو المكتب *'),
        'مكتب النجمة');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم المستخدم *'), 'najma_cars');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'اسم مدير الأسطول *'), 'سالم');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'كلمة المرور *'), 'secret1');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'تأكيد كلمة المرور *'), 'secret1');
    final phone = find.widgetWithText(TextFormField, 'رقم الجوال *');
    if (phone.evaluate().isNotEmpty)
      await tester.enterText(phone, '0914555666');
    final submit = find.text('إنشاء حساب الأسطول والدخول');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();

    expect(find.text('مكتب النجمة'), findsOneWidget);
    expect(find.text('أضف مركبات شركتك'), findsOneWidget);
    expect(find.text('المصاريف'), findsWidgets);
    expect(find.text('الملخص'), findsOneWidget);
    expect(find.text('سياراتي'), findsNothing);
  });
}
