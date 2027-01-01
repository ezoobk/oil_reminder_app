import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/screens/workshop_profile_screen.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_storage_service.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/widgets/change_password_dialog.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  group('subscription status', () {
    final now = DateTime(2026, 12, 17);
    ShopSubscription ends(int days, {bool suspended = false}) =>
        ShopSubscription(
          planName: 'ربع سنوي',
          startsOn: DateTime(2026, 10, 1),
          expiresOn: now.add(Duration(days: days)),
          isSuspended: suspended,
        );

    test('active, ending soon, expired, suspended', () {
      expect(ends(40).status(now: now), ShopSubscriptionStatus.active);
      expect(ends(14).status(now: now), ShopSubscriptionStatus.endingSoon);
      expect(ends(0).status(now: now), ShopSubscriptionStatus.endingSoon);
      expect(ends(-1).status(now: now), ShopSubscriptionStatus.expired);
      expect(ends(40, suspended: true).status(now: now),
          ShopSubscriptionStatus.suspended);
    });

    test('read from a server row', () {
      final s = ShopSubscription.fromRow({
        'plan_name': 'تجربة مجانية',
        'starts_on': '2026-12-01',
        'expires_on': '2027-01-15',
        'is_suspended': false,
      })!;
      expect(s.planName, 'تجربة مجانية');
      expect(s.expiresOn, DateTime(2027, 1, 15));
      expect(ShopSubscription.fromRow(null), isNull);
    });
  });

  Future<void> pumpProfile(WidgetTester tester, ShopSubscription? sub) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(WorkshopProfileScreen(
      workshop: WorkshopProfile(
        id: 'w',
        shopName: 'مركز النخبة',
        createdAt: DateTime(2026),
      ),
      currentAccount: UserAccount(
        id: 'u',
        username: 'nokhba_oil',
        passwordHash: '',
        salt: '',
        role: AccountRole.workshop,
        profile: const UserProfile(),
        createdAt: DateTime(2026),
      ),
      staffAccounts: const [],
      storage: WorkshopStorageService(),
      themePreference: AppThemePreference.system,
      onWorkshopUpdated: (_) {},
      onStaffChanged: () {},
      onThemePreferenceChanged: (_) {},
      onLogout: () {},
      onServer: true,
      subscription: sub,
    )));
    await tester.pumpAndSettle();
  }

  testWidgets('the profile shows the plan, its status and end date',
      (tester) async {
    final end = DateTime.now().add(const Duration(days: 60));
    await pumpProfile(
      tester,
      ShopSubscription(
        planName: 'ربع سنوي',
        startsOn: DateTime(2026, 10, 1),
        expiresOn: end,
      ),
    );
    expect(find.text('ربع سنوي'), findsOneWidget);
    expect(find.text('نشط'), findsOneWidget);
    expect(find.text('ينتهي في'), findsOneWidget);
    expect(find.text('كلمة المرور'), findsOneWidget);
  });

  testWidgets('no subscription yet says whom to contact', (tester) async {
    await pumpProfile(tester, null);
    expect(find.text('لم يُسجَّل بعد. تواصل مع إدارة عدّاد'), findsOneWidget);
  });

  testWidgets('password dialog checks the new password, then changes it',
      (tester) async {
    final calls = <String>[];
    Future<String?> change({
      required String username,
      required String current,
      required String next,
    }) async {
      calls.add('$username:$current:$next');
      return current == 'old-pass' ? null : 'كلمة المرور الحالية غير صحيحة';
    }

    await tester.pumpWidget(_app(Scaffold(
      body: Builder(
        builder: (context) => TextButton(
          onPressed: () => showChangePasswordDialog(
            context,
            username: 'nokhba_oil',
            change: change,
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'wrong');
    await tester.enterText(fields.at(1), 'new-pass');
    await tester.enterText(fields.at(2), 'other');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.text('كلمتا المرور غير متطابقتين'), findsOneWidget);
    expect(calls, isEmpty);

    await tester.enterText(fields.at(2), 'new-pass');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(find.text('كلمة المرور الحالية غير صحيحة'), findsOneWidget);

    await tester.enterText(fields.at(0), 'old-pass');
    await tester.tap(find.text('تغيير'));
    await tester.pumpAndSettle();
    expect(calls.last, 'nokhba_oil:old-pass:new-pass');
    expect(find.text('تم تغيير كلمة المرور'), findsOneWidget);
  });
}
