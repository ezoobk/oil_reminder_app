import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/customer_workshop_remote.dart';
import 'package:oil_reminder_app/features/workshop/services/loyalty_engine.dart';
import 'package:oil_reminder_app/features/workshop/screens/qr_scan_service_screen.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_outbox.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_storage_service.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/services/reminder_calculator.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _carId = '30000000-0000-0000-0000-000000000001';
const _wsId = '50000000-0000-0000-0000-000000000001';

class _FakeRemote implements WorkshopRemote {
  final logIds = <String>[];
  final kinds = <WorkshopServiceKind>[];
  final savedSettings = <LoyaltyCardSettings>[];

  @override
  Future<void> saveCardSettings(LoyaltyCardSettings settings) async =>
      savedSettings.add(settings);

  final savedProfiles = <WorkshopProfile>[];

  @override
  Future<void> saveProfile(WorkshopProfile profile) async =>
      savedProfiles.add(profile);

  ResolvedCar? resolved;
  Object? resolveError;
  List<ResolvedCar> byPhone = const [];
  final phones = <String>[];

  @override
  Future<List<ResolvedCar>> findCarsByPhone(String phone) async {
    phones.add(phone);
    if (resolveError != null) throw resolveError!;
    return byPhone;
  }

  @override
  Future<ResolvedCar> resolveCarQr(String token) async {
    if (resolveError != null) throw resolveError!;
    return resolved!;
  }

  ShopSubscription? subscription;

  @override
  Future<ShopSubscription?> fetchSubscription(String workshopId) async =>
      subscription;

  @override
  Future<String> uploadLogo(String workshopId, Uint8List jpegBytes) async =>
      'https://example.test/$workshopId/logo.jpg';
  final List<Object> answers = [];

  @override
  bool isEnabledFor(String workshopId) => true;

  @override
  Future<RemoteServiceResult> recordOilChange({
    required String logId,
    required String vehicleId,
    required int odometerKm,
    required DateTime performedOn,
    required String oilBrand,
    required String oilType,
    required bool oilFilterChanged,
    required bool airFilterChanged,
    required int nextIntervalKm,
    required int nextIntervalMonths,
    String notes = '',
    double? costLyd,
    WorkshopServiceKind kind = WorkshopServiceKind.oilChange,
  }) async {
    logIds.add(logId);
    kinds.add(kind);
    final next = answers.removeAt(0);
    if (next is Exception) throw next;
    return next as RemoteServiceResult;
  }

  @override
  Future<WorkshopRemoteData> fetch(String workshopId) async =>
      const WorkshopRemoteData(records: [], contacts: {}, rules: []);

  @override
  Future<List<LoyaltyRule>> saveRules(String id, List<LoyaltyRule> r) async =>
      r;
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
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('parsing server answers', () {
    test('record_oil_change result', () {
      final r = SupabaseWorkshopRemote.parseRecordResult({
        'log_id': 'x',
        'link_status': 'active',
        'visit_number': 5,
        'rewards': ['خصم 10%'],
      });
      expect(r.visitNumber, 5);
      expect(r.rewards, ['خصم 10%']);
      expect(r.isPending, isFalse);

      final p = SupabaseWorkshopRemote.parseRecordResult({
        'link_status': 'pending',
        'visit_number': null,
        'rewards': [],
      });
      expect(p.isPending, isTrue);
      expect(p.visitNumber, isNull);
    });

    test('a loyalty rule survives the round trip to a row', () {
      final rule = LoyaltyRule(
        id: '60000000-0000-0000-0000-000000000001',
        workshopId: _wsId,
        title: 'خصم',
        requiredVisits: 5,
        rewardType: LoyaltyRewardType.percentageDiscount,
        discountValue: 10,
        createdAt: DateTime(2026),
      );
      final row = SupabaseWorkshopRemote.ruleRow(rule, _wsId);
      expect(row['reward_type'], 'percentage_discount');
      final back = SupabaseWorkshopRemote.ruleFromRow({
        ...row,
        'created_at': '2026-01-01T00:00:00Z',
      });
      expect(back.rewardSummary, rule.rewardSummary);
      expect(back.requiredVisits, 5);
    });

    test('a car that moved away still shows its past changes', () {
      final data = SupabaseWorkshopRemote.parseFetch(_wsId, [
        {
          'id': 'log-1',
          'vehicle_id': _carId,
          'performed_on': '2026-07-16',
          'odometer_km': 137500,
          'vehicles': null,
          'loyalty_visits': [
            {'visit_number': 3, 'counted': true, 'reward_redemptions': []},
          ],
        },
        {
          'id': 'log-2',
          'vehicle_id': _carId,
          'performed_on': '2026-12-01',
          'odometer_km': 142000,
          'vehicles': {
            'make': 'تويوتا',
            'model': 'كورولا',
            'manufacture_year': 2021,
            'nickname': '',
            'profiles': {
              'username': 'Ahmed',
              'display_name': 'أحمد',
              'phone': '091',
            },
          },
          // Waiting for the customer's approval.
          'loyalty_visits': {
            'visit_number': null,
            'counted': false,
            'reward_redemptions': [],
          },
        },
      ], const []);
      expect(data.records[0].carSummary, 'سيارة انتقلت إلى ورشة أخرى');
      expect(data.records[0].visitNumber, 3);
      expect(data.records[1].carSummary, 'تويوتا كورولا 2021');
      expect(data.records[1].visitNumber, 0);
      expect(data.contacts['ahmed']?.name, 'أحمد');
    });
  });

  testWidgets('a retry after a lost connection reuses the same change id',
      (tester) async {
    final remote = _FakeRemote()
      ..answers.addAll([
        Exception('offline'),
        const RemoteServiceResult(linkStatus: 'pending'),
      ]);
    RecordServiceResult? result;
    final workshop = WorkshopProfile(
      id: _wsId,
      shopName: 'ورشة أ',
      createdAt: DateTime(2026),
    );
    final staff = UserAccount(
      id: 'u',
      username: 'shop',
      passwordHash: '',
      salt: '',
      role: AccountRole.workshop,
      profile: const UserProfile(),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<RecordServiceResult>(
              MaterialPageRoute(
                builder: (_) => QrScanServiceScreen(
                  workshop: workshop,
                  staffAccount: staff,
                  rules: const [],
                  existingRecords: const [],
                  storage: WorkshopStorageService(),
                  remote: remote,
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextField, 'كود السيارة أو محتوى QR'),
      jsonEncode({
        'username': 'ahmed',
        'carId': _carId,
        'make': 'تويوتا',
        'model': 'كورولا',
        'code': 'CAR-1',
      }),
    );
    await tester.tap(find.text('قراءة بيانات السيارة'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'قراءة العداد الحالية (كم) *'),
      '142000',
    );

    final save = find.text('اعتماد وحفظ تغييرة الزيت');
    await tester.scrollUntilVisible(
      save,
      300,
      scrollable: find
          .descendant(
            of: find.byType(Form),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.textContaining('لا اتصال بالخادم'), findsOneWidget);
    expect(result, isNull);

    // Let the message close so it does not cover the button.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(remote.logIds, hasLength(2));
    expect(remote.logIds.toSet(), hasLength(1));
    expect(result?.pendingApproval, isTrue);
    expect(result?.record.carId, _carId);
  });

  testWidgets('another service hides the oil fields and is sent with its kind',
      (tester) async {
    final remote = _FakeRemote()
      ..answers.add(const RemoteServiceResult(linkStatus: 'active'));
    RecordServiceResult? result;
    final workshop = WorkshopProfile(
      id: _wsId,
      shopName: 'ورشة أ',
      createdAt: DateTime(2026),
    );
    final staff = UserAccount(
      id: 'u',
      username: 'shop',
      passwordHash: '',
      salt: '',
      role: AccountRole.workshop,
      profile: const UserProfile(),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await Navigator.of(context).push<RecordServiceResult>(
              MaterialPageRoute(
                builder: (_) => QrScanServiceScreen(
                  workshop: workshop,
                  staffAccount: staff,
                  rules: const [],
                  existingRecords: const [],
                  storage: WorkshopStorageService(),
                  remote: remote,
                ),
              ),
            );
          },
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'كود السيارة أو محتوى QR'),
      jsonEncode({'username': 'ahmed', 'carId': _carId, 'code': 'CAR-1'}),
    );
    await tester.tap(find.text('قراءة بيانات السيارة'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('إطارات'));
    await tester.pumpAndSettle();
    expect(find.text('نوع / لزوجة الزيت *'), findsNothing);
    expect(find.textContaining('لا تُحتسب على بطاقة الولاء'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'قراءة العداد الحالية (كم) *'),
      '142000',
    );
    final save = find.text('اعتماد وحفظ الخدمة');
    await tester.scrollUntilVisible(
      save,
      300,
      scrollable: find
          .descendant(of: find.byType(Form), matching: find.byType(Scrollable))
          .first,
    );
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(remote.kinds, [WorkshopServiceKind.tires]);
    expect(result?.record.serviceKind, WorkshopServiceKind.tires);
    expect(result?.record.oilType, '');
  });

  Future<void> openScan(WidgetTester tester, _FakeRemote remote) async {
    final workshop = WorkshopProfile(
      id: _wsId,
      shopName: 'ورشة أ',
      createdAt: DateTime(2026),
    );
    final staff = UserAccount(
      id: 'u',
      username: 'shop',
      passwordHash: '',
      salt: '',
      role: AccountRole.workshop,
      profile: const UserProfile(),
      createdAt: DateTime(2026),
    );
    await tester.pumpWidget(_app(Scaffold(
      body: QrScanServiceScreen(
        workshop: workshop,
        staffAccount: staff,
        rules: const [],
        existingRecords: const [],
        storage: WorkshopStorageService(),
        remote: remote,
      ),
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('a typed car code is resolved by the server into the form',
      (tester) async {
    final remote = _FakeRemote()
      ..resolved = const ResolvedCar(
        data: CarQrData(
          code: 'ADD-7KQ4-M2XP',
          token: 'ADD-7KQ4-M2XP',
          carId: _carId,
          make: 'تويوتا',
          model: 'كورولا',
          year: 2021,
          plate: '4821 أ',
        ),
        oilType: '0W-20',
      );
    await openScan(tester, remote);
    await tester.enterText(
      find.widgetWithText(TextField, 'كود السيارة أو محتوى QR'),
      'add-7kq4-m2xp',
    );
    await tester.tap(find.text('قراءة بيانات السيارة'));
    await tester.pumpAndSettle();
    expect(find.text('تويوتا كورولا 2021'), findsOneWidget);
    expect(
      find.widgetWithText(TextFormField, 'قراءة العداد الحالية (كم) *'),
      findsOneWidget,
    );
  });

  testWidgets('an unknown or renewed code says so', (tester) async {
    final remote = _FakeRemote()
      ..resolveError = const WorkshopRemoteRejected('qr_not_found', 'x');
    await openScan(tester, remote);
    await tester.enterText(
      find.widgetWithText(TextField, 'كود السيارة أو محتوى QR'),
      'ADD-ZZZZ-ZZZZ',
    );
    await tester.tap(find.text('قراءة بيانات السيارة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لم نجد سيارة بهذا الرمز'), findsOneWidget);
  });

  ResolvedCar phoneCar(String id, String model, String plate) => ResolvedCar(
        data: CarQrData(
          code: '',
          carId: id,
          make: 'كيا',
          model: model,
          plate: plate,
        ),
      );

  Future<void> searchPhone(WidgetTester tester, String phone) async {
    final field = find.widgetWithText(TextField, 'رقم هاتف الزبون');
    await tester.scrollUntilVisible(field, 200,
        scrollable: find.byType(Scrollable).first);
    await tester.enterText(field, phone);
    await tester.tap(find.text('بحث'));
    await tester.pumpAndSettle();
  }

  testWidgets('a phone number with one car opens its form', (tester) async {
    final remote = _FakeRemote()
      ..byPhone = [phoneCar(_carId, 'سيراتو', '777 ب')];
    await openScan(tester, remote);
    await searchPhone(tester, '0912345678');
    expect(remote.phones, ['0912345678']);
    expect(find.text('كيا سيراتو'), findsOneWidget);
  });

  testWidgets('a phone number with two cars asks which one', (tester) async {
    final remote = _FakeRemote()
      ..byPhone = [
        phoneCar(_carId, 'سيراتو', '777 ب'),
        phoneCar('30000000-0000-0000-0000-000000000009', 'سبورتاج', '888 ج'),
      ];
    await openScan(tester, remote);
    await searchPhone(tester, '0912345678');
    expect(find.text('أي سيارة؟'), findsOneWidget);
    await tester.tap(find.text('كيا سبورتاج'));
    await tester.pumpAndSettle();
    expect(find.text('كيا سبورتاج'), findsOneWidget);
    expect(find.text('أي سيارة؟'), findsNothing);
  });

  testWidgets('no customer with that number says so', (tester) async {
    final remote = _FakeRemote();
    await openScan(tester, remote);
    await searchPhone(tester, '0912345678');
    expect(
        find.textContaining('لا يوجد زبون مسجّل بهذا الرقم'), findsOneWidget);
  });

  group('loyalty card rules', () {
    WorkshopServiceRecord rec(int daysAgo, WorkshopServiceKind kind) =>
        WorkshopServiceRecord(
          id: 'r$daysAgo',
          workshopId: _wsId,
          carCode: 'CAR-1',
          carSummary: 'كورولا',
          servicedAt: DateTime(2026, 12, 17).subtract(Duration(days: daysAgo)),
          odometerKm: 1,
          oilType: '',
          visitNumber: 1,
          serviceKind: kind,
        );
    final now = DateTime(2026, 12, 17);
    final records = [
      rec(10, WorkshopServiceKind.oilChange),
      rec(20, WorkshopServiceKind.tires),
      rec(250, WorkshopServiceKind.oilChange),
    ];
    int count({bool any = false, int? months}) =>
        LoyaltyEngine.countCompletedVisits(
          records: records,
          scope: LoyaltyTrackingScope.perCar,
          carCode: 'CAR-1',
          carId: '',
          customerUsername: '',
          anyService: any,
          expiryMonths: months,
          now: now,
        );

    test('oil changes only, never expiring', () => expect(count(), 2));
    test('any service counts the tyres too', () => expect(count(any: true), 3));
    test('visits older than 6 months drop off', () {
      expect(count(months: 6), 1);
      expect(count(months: 12), 2);
    });

    test('settings and kinds come back from the server rows', () {
      final s = SupabaseWorkshopRemote.settingsFromRow({
        'loyalty_scope': 'per_customer',
        'loyalty_counts': 'any_service',
        'loyalty_expiry_months': 12,
      })!;
      expect(s.scope, LoyaltyTrackingScope.perCustomer);
      expect(s.anyService, isTrue);
      expect(s.expiryMonths, 12);
      expect(SupabaseWorkshopRemote.settingsFromRow(null), isNull);
      expect(
          WorkshopServiceKind.fromServer('tires'), WorkshopServiceKind.tires);
      expect(
          WorkshopServiceKind.fromServer(null), WorkshopServiceKind.oilChange);
    });

    test('the customer card count comes from my_loyalty_cards', () {
      final rows = SupabaseCustomerWorkshopRemote.cardRowsToVisits([
        {'vehicle_id': 'v1', 'workshop_id': 'w1', 'visits': 3},
        {'vehicle_id': 'v2', 'workshop_id': 'w1', 'visits': 0},
      ]);
      expect(rows, hasLength(3));
      expect(rows.first, {'vehicle_id': 'v1', 'workshop_id': 'w1'});
    });

    test('a queued service keeps its kind', () {
      final c = QueuedChange(
        logId: 'l',
        vehicleId: _carId,
        carSummary: '',
        odometerKm: 1,
        performedOn: DateTime(2026),
        oilBrand: '',
        oilType: '',
        oilFilterChanged: false,
        airFilterChanged: true,
        nextIntervalKm: 5000,
        nextIntervalMonths: 6,
        kind: WorkshopServiceKind.maintenance,
      );
      expect(QueuedChange.fromJson(c.toJson()).kind,
          WorkshopServiceKind.maintenance);
    });
  });

  group('workshop profile on the server', () {
    final local = WorkshopProfile(
      id: _wsId,
      shopName: 'ورشة أ',
      phoneNumber: '091',
      workingHours: 'قديم',
      logoBase64: 'abc',
      createdAt: DateTime(2026),
    );

    test('the server copy wins and keeps the logo on the device', () {
      final p = WorkshopRemoteData.applyProfileRow(local, {
        'shop_name': 'ورشة أ',
        'phone': '0921111111',
        'city': 'طرابلس',
        'address': 'شارع عمر المختار',
        'maps_url': '',
        'latitude': null,
        'longitude': null,
        'working_hours': 'يومياً 9 ص - 9 م',
        'description': 'زيوت أصلية',
        'logo_url': 'https://example.test/logo.jpg',
      });
      expect(p.phoneNumber, '0921111111');
      expect(p.workingHours, 'يومياً 9 ص - 9 م');
      expect(p.logoUrl, 'https://example.test/logo.jpg');
      expect(p.logoBase64, 'abc');
    });

    test('columns the server does not have yet leave the device copy', () {
      final p = WorkshopRemoteData.applyProfileRow(
          local, {'shop_name': 'ورشة أ', 'phone': '092'});
      expect(p.phoneNumber, '092');
      expect(p.workingHours, 'قديم');
      expect(WorkshopRemoteData.applyProfileRow(local, null), same(local));
    });

    test('the row sent holds what customers see, not the status', () {
      final row = SupabaseWorkshopRemote.profileRow(
          local.copyWith(description: '  زيوت  '));
      expect(row['description'], 'زيوت');
      expect(row.containsKey('status'), isFalse);
      expect(row.containsKey('logo_base64'), isFalse);
    });
  });

  group('offline queue', () {
    QueuedChange change(String id) => QueuedChange(
          logId: id,
          vehicleId: _carId,
          carSummary: 'كورولا',
          odometerKm: 1000,
          performedOn: DateTime(2026, 12, 17),
          oilBrand: '',
          oilType: '5W-30',
          oilFilterChanged: true,
          airFilterChanged: false,
          nextIntervalKm: 5000,
          nextIntervalMonths: 6,
        );

    test('sends in order, stops when offline, drops a refused change',
        () async {
      const outbox = WorkshopOutbox();
      await outbox.add(_wsId, change('a'));
      await outbox.add(_wsId, change('a')); // same id: kept once
      await outbox.add(_wsId, change('b'));
      await outbox.add(_wsId, change('c'));
      expect(await outbox.read(_wsId), hasLength(3));

      // Still offline: nothing is lost.
      final offline = _FakeRemote()..answers.add(Exception('offline'));
      var r = await outbox.flush(_wsId, offline);
      expect(r.sent, 0);
      expect(r.remaining, 3);

      final online = _FakeRemote()
        ..answers.addAll([
          const RemoteServiceResult(linkStatus: 'active', visitNumber: 1),
          const WorkshopRemoteRejected('vehicle_not_found', 'x'),
          const RemoteServiceResult(linkStatus: 'active', visitNumber: 2),
        ]);
      r = await outbox.flush(_wsId, online);
      expect(online.logIds, ['a', 'b', 'c']);
      expect(r.sent, 2);
      expect(r.refused.single.$1.logId, 'b');
      expect(r.remaining, 0);
      expect(await outbox.read(_wsId), isEmpty);
    });
  });
}
