import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/customer_workshop.dart';
import 'package:oil_reminder_app/features/workshop/services/customer_workshop_remote.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_storage_service.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/screens/my_workshop_screen.dart';
import 'package:oil_reminder_app/widgets/change_workshop_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

OilHistoryEntry _visit(String id, DateTime at, int km, {String ws = 'ws-1'}) {
  return OilHistoryEntry(
    id: id,
    changedAt: at,
    odometerKm: km,
    oilType: '5W-30',
    oilFilterChanged: true,
    workshopId: ws,
    workshopName: ws == 'ws-1' ? 'مركز النخبة' : 'ورشة الأمل',
  );
}

OilReminderConfig _car({
  String id = 'car-1',
  String name = 'تويوتا كورولا 2021',
  List<OilHistoryEntry> history = const [],
}) {
  final now = DateTime(2026, 12, 1);
  return OilReminderConfig(
    id: id,
    carName: name,
    lastChangeDate: now,
    lastChangeKm: 137500,
    currentKm: 140000,
    currentKmUpdatedAt: now,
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
}

LoyaltyRule _rule(String id, int visits, {bool recurring = false}) {
  return LoyaltyRule(
    id: id,
    workshopId: 'ws-1',
    title: id,
    requiredVisits: visits,
    isRecurring: recurring,
    rewardType: id == 'gift'
        ? LoyaltyRewardType.freeGift
        : LoyaltyRewardType.percentageDiscount,
    giftTitle: 'فلتر زيت مجاني',
    discountValue: 10,
    createdAt: DateTime(2026),
  );
}

UserAccount _customer() => UserAccount(
      id: 'acc-1',
      username: 'ahmed',
      passwordHash: '',
      salt: '',
      role: AccountRole.customer,
      profile: const UserProfile(displayName: 'أحمد'),
      createdAt: DateTime(2026),
    );

Widget _app(Widget child) => MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('CustomerWorkshopLink', () {
    test('no workshop when no history entry was recorded by a workshop', () {
      final car = _car(history: [
        OilHistoryEntry(
          id: 'h1',
          changedAt: DateTime(2026, 1, 1),
          odometerKm: 1000,
        ),
      ]);
      expect(CustomerWorkshopLink.fromCar(car), isNull);
    });

    test('the workshop of the latest change wins, and only its visits count',
        () {
      final car = _car(history: [
        _visit('a', DateTime(2025, 6, 1), 120000, ws: 'ws-2'),
        _visit('b', DateTime(2026, 1, 18), 132500),
        _visit('c', DateTime(2026, 7, 16), 137500),
      ]);
      final link = CustomerWorkshopLink.fromCar(car)!;
      expect(link.workshopId, 'ws-1');
      expect(link.workshopName, 'مركز النخبة');
      expect(link.visitCount, 2);
      expect(link.lastVisit?.id, 'c');
    });
  });

  group('LoyaltyCardProgress', () {
    test('picks the nearest reward and counts stamps towards it', () {
      final p = LoyaltyCardProgress.build(
        rules: [_rule('gift', 5), _rule('discount', 10, recurring: true)],
        completedVisits: 3,
      )!;
      expect(p.rule.id, 'gift');
      expect(p.slots, 5);
      expect(p.filled, 3);
      expect(p.remaining, 2);
      expect(p.otherRule?.id, 'discount');
    });

    test('null when the workshop has no rule left to earn', () {
      expect(
        LoyaltyCardProgress.build(
            rules: [_rule('gift', 3)], completedVisits: 4),
        isNull,
      );
      expect(LoyaltyCardProgress.build(rules: [], completedVisits: 1), isNull);
    });
  });

  test('arabicVisitCount follows Arabic number agreement', () {
    expect(arabicVisitCount(1), 'زيارة واحدة');
    expect(arabicVisitCount(2), 'زيارتان');
    expect(arabicVisitCount(3), '3 زيارات');
    expect(arabicVisitCount(10), '10 زيارات');
    expect(arabicVisitCount(11), '11 زيارة');
  });

  group('MyWorkshopScreen', () {
    testWidgets('without a workshop, invites the customer to show the car QR',
        (tester) async {
      await tester.pumpWidget(_app(MyWorkshopScreen(
        cars: [_car()],
        account: _customer(),
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
      )));
      await tester.pumpAndSettle();

      expect(find.text('سيارتك غير مربوطة بورشة بعد'), findsOneWidget);
      expect(find.text('عرض رمز سيارتي'), findsOneWidget);
    });

    testWidgets('shows the loyalty card, visits, and sends a private review',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 3600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);

      final storage = WorkshopStorageService();
      await storage.saveWorkshopProfile(WorkshopProfile(
        id: 'ws-1',
        shopName: 'مركز النخبة',
        phoneNumber: '0912345678',
        city: 'طرابلس',
        address: 'حي الأندلس',
        workingHours: 'السبت – الخميس',
        createdAt: DateTime(2026),
      ));
      await storage.saveLoyaltyRules('ws-1', [
        _rule('gift', 5),
        _rule('discount', 10, recurring: true),
      ]);

      final car = _car(history: [
        _visit('a', DateTime(2025, 7, 1), 127500),
        _visit('b', DateTime(2026, 1, 18), 132500),
        _visit('c', DateTime(2026, 7, 16), 137500),
      ]);

      await tester.pumpWidget(_app(MyWorkshopScreen(
        cars: [car],
        account: _customer(),
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        workshopStorage: storage,
      )));
      await tester.pumpAndSettle();

      expect(find.text('مركز النخبة'), findsOneWidget);
      expect(find.textContaining('بقيت زيارتان على'), findsOneWidget);
      expect(find.text('فلتر زيت مجاني', findRichText: true), findsNothing);
      expect(find.textContaining('فلتر زيت مجاني', findRichText: true),
          findsOneWidget);
      expect(find.text('طرابلس · حي الأندلس'), findsOneWidget);
      expect(find.text('اتصال'), findsOneWidget);
      expect(find.text('زياراتي هنا (3)'), findsOneWidget);
      expect(find.text('الزيارة 3'), findsOneWidget);

      // A review needs a rating first.
      await tester.tap(find.text('إرسال'));
      await tester.pump();
      expect(find.text('اختر عدد النجوم أولاً.'), findsOneWidget);

      await tester.tap(find.byTooltip('4 نجوم'));
      await tester.enterText(find.byType(TextField), 'خدمة سريعة');
      await tester.tap(find.text('إرسال'));
      await tester.pumpAndSettle();

      expect(find.textContaining('وصلت ملاحظتك'), findsOneWidget);
      final reviews = await storage.loadWorkshopReviews('ws-1');
      final mine = reviews.where((r) => r.authorAccountId == 'acc-1').toList();
      expect(mine, hasLength(1));
      expect(mine.single.rating, 4);
      expect(mine.single.comment, 'خدمة سريعة');
    });
  });

  group('with server links', () {
    ServerWorkshopLink link(String id, String status, String ws, int visits) =>
        ServerWorkshopLink(
          linkId: id,
          vehicleId: 'car-1',
          status: status,
          workshop: WorkshopProfile(
            id: ws,
            shopName: ws == 'ws-1' ? 'مركز النخبة' : 'ورشة الأمل',
            phoneNumber: '0911111111',
            createdAt: DateTime(2026),
          ),
          rules: [_rule('gift', 5)],
          countedVisits: visits,
        );

    test('a pending workshop is never shown as the car\'s workshop', () {
      // ورشة الأمل recorded the latest change but is only pending.
      final car = _car(history: [
        _visit('a', DateTime(2026, 1, 1), 100000),
        _visit('b', DateTime(2026, 6, 1), 105000, ws: 'ws-2'),
      ]);
      final view = CustomerWorkshopView.resolve(car, [
        link('l1', 'active', 'ws-1', 4),
        link('l2', 'pending', 'ws-2', 0),
      ]);
      expect(view.link?.workshopId, 'ws-1');
      expect(view.link?.visits.map((v) => v.id), ['a']);
      expect(view.visitCount, 4);
      expect(view.pending.single.workshop.shopName, 'ورشة الأمل');
    });

    test('no active link means no workshop, whatever the history says', () {
      final car = _car(history: [_visit('a', DateTime(2026, 1, 1), 100000)]);
      final view = CustomerWorkshopView.resolve(car, const []);
      expect(view.link, isNull);
    });

    testWidgets('the customer approves a pending workshop from ورشتي',
        (tester) async {
      tester.view.physicalSize = const Size(1170, 3600);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final car = _car(history: [_visit('a', DateTime(2026, 1, 1), 100000)]);
      final links = [
        link('l1', 'active', 'ws-1', 3),
        link('l2', 'pending', 'ws-2', 0),
      ];
      final answers = <(String, bool, String)>[];
      await tester.pumpWidget(_app(MyWorkshopScreen(
        cars: [car],
        account: _customer(),
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        viewFor: (c) => CustomerWorkshopView.resolve(c, links),
        onRespondToChange: (pending, decision) async =>
            answers.add((pending.linkId, decision.approve, decision.reason)),
      )));
      await tester.pumpAndSettle();

      // Server data: three counted visits, rules from the server.
      expect(find.textContaining('بقيت زيارتان على'), findsOneWidget);
      expect(find.text('«ورشة الأمل» تطلب ربط سيارتك بها'), findsOneWidget);

      await tester.tap(find.text('مراجعة الطلب'));
      await tester.pumpAndSettle();
      expect(find.text('تغيير ورشتك؟'), findsOneWidget);
      expect(find.text('ستفقد تقدمك في مركز النخبة'), findsOneWidget);
      expect(find.text('3 من 5 زيارات'), findsOneWidget);

      await tester.tap(find.text('السعر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('متابعة التغيير وفقدان التقدم'));
      await tester.pumpAndSettle();
      expect(answers, [('l2', true, 'السعر')]);
    });

    testWidgets('keeping the workshop sends a refusal', (tester) async {
      final car = _car();
      final links = [link('l2', 'pending', 'ws-2', 0)];
      ChangeWorkshopDecision? got;
      await tester.pumpWidget(_app(MyWorkshopScreen(
        cars: [car],
        account: _customer(),
        selectedIndex: 0,
        onSelectedIndexChanged: (_) {},
        viewFor: (c) => CustomerWorkshopView.resolve(c, links),
        onRespondToChange: (pending, decision) async => got = decision,
      )));
      await tester.pumpAndSettle();
      await tester.tap(find.text('مراجعة الطلب'));
      await tester.pumpAndSettle();
      // No current workshop: the sheet offers a plain refusal.
      await tester.tap(find.text('رفض الطلب'));
      await tester.pumpAndSettle();
      expect(got?.approve, isFalse);
    });
  });
}
