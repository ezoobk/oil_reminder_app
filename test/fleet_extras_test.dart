import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/admin/models/admin_models.dart';
import 'package:oil_reminder_app/features/admin/repositories/local_admin_repository.dart';
import 'package:oil_reminder_app/features/admin/screens/admin_fleets_screen.dart';
import 'package:oil_reminder_app/features/fleet/models/fleet_expense.dart';
import 'package:oil_reminder_app/features/fleet/models/fleet_pricing.dart';
import 'package:oil_reminder_app/features/fleet/screens/fleet_vehicles_screen.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_expense_service.dart';
import 'package:oil_reminder_app/features/fleet/services/fleet_profile_store.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/screens/car_form_screen.dart';
import 'package:oil_reminder_app/services/car_outbox.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _now = DateTime(2026, 12, 31, 10);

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

class _Remote implements FleetExpenseRemote {
  @override
  String? userId = 'f1';
  final rows = <String, FleetExpense>{};
  @override
  Future<void> upsert(FleetExpense e) async => rows[e.id] = e;
  @override
  Future<void> delete(String id) async => rows.remove(id);
  @override
  Future<List<FleetExpense>> fetchAll() async =>
      [for (final e in rows.values) e.copyWith(synced: true)];
}

OilReminderConfig _car(String id, String name, {String? group}) =>
    OilReminderConfig.initial(id: id, now: _now).copyWith(
      carName: name,
      currentKm: 100500,
      lastChangeKm: 100000,
      lastChangeDate: DateTime(2026, 12, 1),
      currentKmUpdatedAt: _now,
      groupLabel: group,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('pricing', () {
    test('nothing is priced until the admin sets a price', () {
      const empty = FleetPricing();
      expect(empty.isSet, isFalse);
      expect(empty.monthlyFor(12), isNull);
      expect(empty.label, 'لم يُحدَّد السعر بعد');
    });

    test('per vehicle, with a monthly minimum', () {
      const p = FleetPricing(pricePerVehicle: 10, monthlyMinimum: 50);
      expect(p.monthlyFor(3), 50);
      expect(p.monthlyFor(8), 80);
      expect(p.label, '10 د.ل لكل مركبة شهرياً، بحد أدنى 50 د.ل');
    });

    test('kept on the device in local mode', () async {
      await FleetPricingStore.save(
          const FleetPricing(pricePerVehicle: 12.5, note: 'نقداً'));
      final p = await FleetPricingStore.load();
      expect(p.pricePerVehicle, 12.5);
      expect(p.monthlyMinimum, isNull);
      expect(p.note, 'نقداً');
    });
  });

  test('a department is sent only once it is set', () {
    final plain = CarOutbox.vehicleRow(_car('a', 'أ'), ownerId: 'u');
    expect(plain.containsKey('group_label'), isFalse);
    final fleet = CarOutbox.vehicleRow(_car('b', 'ب', group: ' فرع بنغازي '),
        ownerId: 'u');
    expect(fleet['group_label'], 'فرع بنغازي');
    final back =
        OilReminderConfig.fromJson(_car('c', 'ج', group: 'التوزيع').toJson());
    expect(back.groupLabel, 'التوزيع');
  });

  testWidgets('the fleet form says «مركبة» and saves the department',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    OilReminderConfig? saved;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          saved = await Navigator.of(context).push<OilReminderConfig>(
            MaterialPageRoute(
              builder: (_) => CarFormScreen(
                fleetMode: true,
                initialCar: _car('v1', 'مركبة 1').copyWith(
                  make: 'تويوتا (Toyota)',
                  model: 'هايلكس',
                  manufactureYear: 2020,
                  plateNumber: '5-2210',
                ),
              ),
            ),
          );
        },
        child: const Text('open'),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('تعديل بيانات المركبة'), findsOneWidget);
    expect(find.text('حذف المركبة'), findsNothing);
    expect(find.textContaining('السيارة'), findsNothing);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'القسم أو الفرع (اختياري)'),
        'فرع بنغازي');
    final save = find.text('حفظ التعديلات');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saved?.groupLabel, 'فرع بنغازي');
  });

  testWidgets('the vehicle list shows the department and filters by it',
      (tester) async {
    await tester.pumpWidget(_app(FleetVehiclesScreen(
      cars: [
        _car('a', 'مركبة 1', group: 'فرع بنغازي'),
        _car('b', 'مركبة 2', group: 'التوزيع'),
      ],
      companyName: 'مكتب',
      onOpenVehicle: (_) {},
      onAddVehicle: () {},
      now: _now,
    )));
    await tester.pumpAndSettle();
    expect(find.textContaining('فرع بنغازي · '), findsOneWidget);
    await tester.tap(find.text('كل الأقسام').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('التوزيع').last);
    await tester.pumpAndSettle();
    expect(find.text('مركبة 1'), findsNothing);
    expect(find.text('مركبة 2'), findsOneWidget);
  });

  test('an invoice photo taken offline is sent with the next sync', () async {
    var online = false;
    final uploaded = <int>[];
    final remote = _Remote();
    final service = FleetExpenseService(
      accountId: 'f1',
      remote: remote,
      uploadPhoto: (bytes) async {
        if (!online) throw Exception('offline');
        uploaded.add(bytes.length);
        return 'f1/receipt.jpg';
      },
    );
    await service.load();
    await service.add(FleetExpense(
      id: 'e1',
      vehicleId: 'v1',
      category: ExpenseCategory.tires,
      amountLyd: 850,
      spentOn: _now,
      pendingPhoto: Uint8List.fromList([1, 2, 3]),
    ));
    expect(service.hasPendingPhoto('e1'), isTrue);
    await service.sync();
    expect(service.hasPendingPhoto('e1'), isTrue);

    // Kept across a restart.
    final again = FleetExpenseService(
      accountId: 'f1',
      remote: remote,
      uploadPhoto: (bytes) async {
        uploaded.add(bytes.length);
        return 'f1/receipt.jpg';
      },
    );
    await again.load();
    expect(again.hasPendingPhoto('e1'), isTrue);
    online = true;
    await again.sync();
    expect(uploaded, [3]);
    expect(again.hasPendingPhoto('e1'), isFalse);
    expect(remote.rows['e1']?.receiptPath, 'f1/receipt.jpg');
    expect(again.items.single.receiptPath, 'f1/receipt.jpg');
  });

  test('the suspension notice is shown once per suspension', () async {
    expect(await FleetProfileStore.suspensionNoticeShown('f1'), isFalse);
    await FleetProfileStore.setSuspensionNoticeShown('f1', true);
    expect(await FleetProfileStore.suspensionNoticeShown('f1'), isTrue);
    await FleetProfileStore.setSuspensionNoticeShown('f1', false);
    expect(await FleetProfileStore.suspensionNoticeShown('f1'), isFalse);
  });

  testWidgets('the admin sets the fleet price', (tester) async {
    var stored = const FleetPricing();
    await tester.pumpWidget(_app(AdminFleetsScreen(
      repository: LocalAdminRepository(),
      actor: AdminAccount(
        id: 'a',
        username: 'boss',
        displayName: 'المدير',
        passwordHash: '',
        salt: '',
        role: AdminRole.superAdmin,
        createdAt: DateTime(2026),
      ),
      loadPricing: () async => stored,
      savePricing: (p) async => stored = p,
    )));
    await tester.pumpAndSettle();
    expect(find.text('لم يُحدَّد السعر بعد'), findsOneWidget);
    await tester.tap(find.text('تعديل'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextField, 'السعر لكل مركبة شهرياً'), '12.5');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(stored.pricePerVehicle, 12.5);
    expect(find.text('12.500 د.ل لكل مركبة شهرياً'), findsOneWidget);
  });
}
