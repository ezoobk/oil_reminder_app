import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/services/car_outbox.dart';
import 'package:oil_reminder_app/services/car_qr_service.dart';
import 'package:oil_reminder_app/services/reminder_calculator.dart';
import 'package:oil_reminder_app/widgets/car_qr_code_widget.dart';

class _FakeQrService extends CarQrService {
  _FakeQrService(this.next);
  final String next;
  int rotations = 0;
  @override
  bool get isAvailable => true;
  @override
  Future<String> rotate(String vehicleId) async {
    rotations++;
    return next;
  }
}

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
  final car =
      OilReminderConfig.initial(id: '34000000-0000-0000-0000-000000000001')
          .copyWith(
    make: 'تويوتا',
    model: 'كورولا',
    manufactureYear: 2021,
    plateNumber: '4821 أ',
    vin: 'JTDBR32E720012345',
    qrToken: 'ADD-7KQ4-M2XP',
  );

  group('the code', () {
    test('a token is read in any case and spacing; anything else is not', () {
      expect(ReminderCalculator.parseCarQrPayload(' add-7kq4-m2xp ')?.token,
          'ADD-7KQ4-M2XP');
      expect(ReminderCalculator.normalizeCarQrToken('ADD-7KQ4-M2X'), isNull);
      expect(ReminderCalculator.parseCarQrPayload('hello'), isNull);
    });

    test('the server answer has no VIN or account, only what the form needs',
        () {
      final r = SupabaseWorkshopRemote.resolvedFromJson('ADD-7KQ4-M2XP', {
        'vehicle_id': car.id,
        'make': 'تويوتا',
        'model': 'كورولا',
        'year': 2021,
        'nickname': '',
        'plate': '4821 أ',
        'oil_brand': 'Total',
        'oil_viscosity': '5W-30',
        'interval_km': 5000,
        'interval_months': 6,
        'linked_here': true,
      });
      expect(r.data.carId, car.id);
      expect(r.data.displayCarName, 'تويوتا كورولا 2021');
      expect(r.data.vin, isEmpty);
      expect(r.data.username, isEmpty);
      expect(r.oilType, '5W-30');
      expect(r.linkedHere, isTrue);
    });

    test('the token comes from the server and is never sent back', () {
      final row = CarOutbox.vehicleRow(car, ownerId: 'u');
      expect(row.containsKey('qr_token'), isFalse);
      final back = CarOutbox.carFromRow({
        ...row,
        'qr_token': 'ADD-AAAA-BBBB',
        'maintenance_logs': const [],
      }, local: car);
      expect(back.qrToken, 'ADD-AAAA-BBBB');
      expect(
          OilReminderConfig.fromJson(jsonDecode(jsonEncode(back.toJson())))
              .qrToken,
          'ADD-AAAA-BBBB');
    });
  });

  testWidgets(
      'the dialog shows the code, not the account or the VIN; renewing replaces it',
      (tester) async {
    tester.view.physicalSize = const Size(420, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = _FakeQrService('ADD-NEW2-CODE');
    OilReminderConfig? saved;
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showCarQrCodeDialog(
            context,
            car: car,
            username: 'ahmed',
            onCarUpdated: (c) => saved = c,
            service: service,
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('ADD-7KQ4-M2XP'), findsOneWidget);
    expect(find.text('اللوحة \u20664821 أ\u2069'), findsOneWidget);
    expect(find.textContaining('ahmed'), findsNothing);
    expect(find.textContaining('JTDBR32E720012345'), findsNothing);
    expect(find.textContaining(car.id), findsNothing);

    await tester.tap(find.text('تجديد الرمز'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تجديد'));
    await tester.pumpAndSettle();
    expect(service.rotations, 1);
    expect(find.text('ADD-NEW2-CODE'), findsOneWidget);
    expect(saved?.qrToken, 'ADD-NEW2-CODE');
  });

  testWidgets('a server account without a synced code sees no QR yet',
      (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showCarQrCodeDialog(
            context,
            car: OilReminderConfig.initial(id: 'x').copyWith(make: 'كيا'),
            username: 'ahmed',
            service: _FakeQrService('ADD-AAAA-AAAA'),
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(
        find.textContaining('يظهر الرمز بعد أن تُحفظ السيارة'), findsOneWidget);
  });
}
