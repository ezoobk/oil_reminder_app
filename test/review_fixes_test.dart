import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/screens/workshop_dashboard_screen.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/screens/car_form_screen.dart';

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
  group('car names keep only the Arabic make', () {
    test('composed and stored names', () {
      expect(
        OilReminderConfig.composeCarName(
            make: 'هيونداي (Hyundai)', model: 'إلنترا', manufactureYear: 2019),
        'هيونداي إلنترا 2019',
      );
      expect(
          OilReminderConfig.cleanCarName('كيا (Kia) ريو 2018'), 'كيا ريو 2018');
      expect(OilReminderConfig.cleanCarName('مرسيدس بنز (Mercedes-Benz) C200'),
          'مرسيدس بنز C200');
      expect(OilReminderConfig.cleanCarName('سيارة العائلة'), 'سيارة العائلة');
      final fromOld = OilReminderConfig.fromJson({
        ...OilReminderConfig.initial(id: 'x').toJson(),
        'carName': 'تويوتا (Toyota) كامري 2023',
      });
      expect(fromOld.carName, 'تويوتا كامري 2023');
    });
  });

  test('odometer readings have a sensible ceiling', () {
    expect(OilReminderConfig.odometerError('120500'), isNull);
    expect(OilReminderConfig.odometerError('-1'), 'أدخل رقماً صحيحاً');
    expect(
        OilReminderConfig.odometerError('117000100000'), contains('كبير جداً'));
  });

  testWidgets('the car form refuses a last change above the current reading',
      (tester) async {
    tester.view.physicalSize = const Size(800, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(CarFormScreen(
      initialCar: OilReminderConfig.initial(id: 'c1').copyWith(
        make: 'كيا (Kia)',
        model: 'ريو',
        manufactureYear: 2018,
        plateNumber: '5-777',
      ),
    )));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'العداد الحالي (كم) *'), '90000');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'عداد آخر تغيير (كم)'), '95000');
    final save = find.textContaining(RegExp('حفظ|إضافة السيارة')).last;
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('لا يتجاوز العداد الحالي'), findsOneWidget);
  });

  test('the workshop row says whether the admin activated it', () {
    final local =
        WorkshopProfile(id: 'w', shopName: 'ورشة', createdAt: DateTime(2026));
    expect(
        WorkshopRemoteData.applyProfileRow(local, {'status': 'pending'})
            .isCertified,
        isFalse);
    expect(
        WorkshopRemoteData.applyProfileRow(local, {'status': 'active'})
            .isCertified,
        isTrue);
    expect(
        WorkshopRemoteData.applyProfileRow(local, {'phone': '091'}).isCertified,
        isTrue);
  });

  testWidgets('a pending workshop sees why it cannot record yet',
      (tester) async {
    Future<void> pump(bool active) =>
        tester.pumpWidget(_app(WorkshopDashboardScreen(
          workshop: WorkshopProfile(
            id: 'w',
            shopName: 'ورشة التجربة',
            isCertified: active,
            createdAt: DateTime(2026),
          ),
          staffAccount: UserAccount(
            id: 'u',
            username: 'shop',
            passwordHash: '',
            salt: '',
            role: AccountRole.workshop,
            profile: const UserProfile(),
            createdAt: DateTime(2026),
          ),
          rules: const [],
          records: const [],
          onOpenQrScanner: () {},
          onOpenCustomers: () {},
          onOpenLoyalty: () {},
        )));
    await pump(false);
    expect(find.text('حسابك بانتظار التفعيل'), findsOneWidget);
    await pump(true);
    expect(find.text('حسابك بانتظار التفعيل'), findsNothing);
  });
}
