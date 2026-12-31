import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/admin/models/admin_models.dart';
import 'package:oil_reminder_app/features/admin/repositories/local_admin_repository.dart';
import 'package:oil_reminder_app/features/admin/screens/admin_fleets_screen.dart';
import 'package:oil_reminder_app/features/fleet/models/fleet_expense.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_expense_form_screen.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_vehicles_screen.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_profile_store.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_report.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 31, 10);

OilReminderConfig _car(String id, String name, {String plate = ''}) =>
    OilReminderConfig.initial(id: id, now: _now).copyWith(
      carName: name,
      plateNumber: plate,
      currentKm: 120000,
      lastChangeKm: 118000,
      lastChangeDate: DateTime(2026, 12, 1),
      currentKmUpdatedAt: _now,
      history: [
        OilHistoryEntry(
          id: 'h-$id',
          changedAt: DateTime(2026, 12, 1),
          odometerKm: 118000,
          oilBrand: 'Castrol',
          oilType: '5W-30',
          costLyd: 150,
        ),
      ],
    );

FleetExpense _e(String vehicle, double amount, DateTime on,
        {String description = '', String? receipt}) =>
    FleetExpense(
      id: '$vehicle-$amount-${on.day}',
      vehicleId: vehicle,
      category: ExpenseCategory.fuel,
      amountLyd: amount,
      spentOn: on,
      description: description,
      receiptPath: receipt,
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

  group('month report', () {
    final report = FleetMonthReport(
      companyName: 'مكتب النجمة',
      year: 2026,
      month: 12,
      cars: [_car('a', 'مركبة 1', plate: '5-2210'), _car('b', 'مركبة 2')],
      expenses: [
        _e('a', 100, DateTime(2026, 12, 5), description: 'وقود "ممتاز"'),
        _e('b', 40.25, DateTime(2026, 12, 20), description: '=HYPERLINK("x")'),
        _e('a', 999, DateTime(2026, 11, 30)),
        _e('gone', 5, DateTime(2026, 12, 6)),
      ],
    );

    test('only the month, oil changes included, oldest first', () {
      final lines = report.lines;
      expect(lines, hasLength(4));
      expect(report.total, 100 + 40.25 + 150 + 150);
      expect(report.fileName, 'addad-fleet-2026-12.csv');
      expect(report.monthLabel, 'ديسمبر 2026');
    });

    test('a CSV Excel opens in Arabic, safe from formulas', () {
      final bytes = report.toBytes(now: _now);
      expect(bytes.take(3), [0xEF, 0xBB, 0xBF]);
      final csv = utf8.decode(bytes.skip(3).toList());
      expect(csv, contains('"تقرير الأسطول","مكتب النجمة"'));
      expect(csv, contains('"مجموع المصاريف (د.ل)","440.250"'));
      expect(csv,
          contains('"2026-12-05","مركبة 1","5-2210","وقود","وقود ""ممتاز"""'));
      expect(csv, contains('"\'=HYPERLINK(""x"")"'));
      expect(
          csv,
          contains(
              '"2026-12-01","مركبة 1","5-2210","تغيير زيت","Castrol 5W-30"'));
      expect(csv, isNot(contains('999')));
    });
  });

  test('the receipt photo path goes to the server and back', () {
    final e = _e('a', 10, DateTime(2026, 12, 5), receipt: 'uid/r.jpg');
    expect(e.toRow()['receipt_path'], 'uid/r.jpg');
    expect(FleetExpense.fromRow(e.toRow()).receiptPath, 'uid/r.jpg');
    expect(FleetExpense.fromJson(e.toJson()).receiptPath, 'uid/r.jpg');
  });

  testWidgets('the invoice photo button shows only with a server account',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final available in [true, false]) {
      await tester.pumpWidget(_app(FleetExpenseFormScreen(
        key: ValueKey(available),
        car: _car('a', 'مركبة 1'),
        now: _now,
        photosAvailable: available,
      )));
      await tester.pumpAndSettle();
      expect(find.text('إرفاق صورة الفاتورة'),
          available ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('a suspended fleet has no add buttons', (tester) async {
    await tester.pumpWidget(_app(FleetVehiclesScreen(
      cars: [_car('a', 'مركبة 1')],
      companyName: 'مكتب',
      onOpenVehicle: (_) {},
      onAddVehicle: null,
      now: _now,
    )));
    await tester.pumpAndSettle();
    expect(find.text('إضافة مركبة'), findsNothing);
  });

  test('the fleet status is kept on the phone', () async {
    await FleetProfileStore.save(
        'f1', const FleetProfile(companyName: 'مكتب', isActive: false));
    expect((await FleetProfileStore.load('f1')).isActive, isFalse);
    expect((await FleetProfileStore.load('other')).isActive, isTrue);
  });

  testWidgets('admin lists fleets and suspends one', (tester) async {
    final storage = StorageService();
    final reg = await storage.registerAccount(
      username: 'najma',
      displayName: 'سالم',
      password: 'secret1',
      phoneNumber: '0914555666',
      city: 'طرابلس',
      role: AccountRole.fleet,
      setAsActive: false,
    );
    await FleetProfileStore.save(
        reg.account!.id, const FleetProfile(companyName: 'مكتب النجمة'));
    final repo = LocalAdminRepository(storage: storage);
    final actor = AdminAccount(
      id: 'admin-1',
      username: 'boss',
      displayName: 'المدير',
      passwordHash: '',
      salt: '',
      role: AdminRole.superAdmin,
      createdAt: DateTime(2026),
    );
    await tester
        .pumpWidget(_app(AdminFleetsScreen(repository: repo, actor: actor)));
    await tester.pumpAndSettle();
    expect(find.text('مكتب النجمة'), findsOneWidget);
    expect(find.textContaining('@najma'), findsOneWidget);
    expect(find.text('نشط'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'إيقاف'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'إيقاف'));
    await tester.pumpAndSettle();
    expect(find.text('موقوف'), findsOneWidget);
    expect((await repo.loadFleets()).single.isActive, isFalse);
  });
}
