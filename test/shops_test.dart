import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_storage_service.dart';
import 'package:oil_reminder_app/main.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/screens/shops_screen.dart';
import 'package:oil_reminder_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapWithMaterialApp(Widget child) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar'), Locale('en')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('WorkshopStorageService Certified Shops & Reviews', () {
    test('seeds certified workshops with reviews and excludes uncertified shops',
        () async {
      final storage = StorageService();
      final workshopStorage = WorkshopStorageService(storage: storage);

      final seeded = await workshopStorage.loadCertifiedWorkshops();
      expect(seeded.length, greaterThanOrEqualTo(4));
      expect(seeded.every((w) => w.profile.isCertified), isTrue);
      expect(seeded.every((w) => w.profile.hasLocation), isTrue);
      expect(seeded.every((w) => w.reviewCount > 0), isTrue);

      // Register a certified workshop and verify it appears.
      final regCertified = await workshopStorage.registerWorkshopOwner(
        shopName: 'ورشة النجم الساطع',
        ownerName: 'فؤاد التميمي',
        username: 'bright_star_ws',
        password: 'password123',
        city: 'سبها',
        googleMapsUrl: 'https://maps.google.com/?q=27.0377,14.4283',
      );
      expect(regCertified.isSuccess, isTrue);

      // Save an uncertified workshop and verify it is filtered out.
      await workshopStorage.saveWorkshopProfile(
        WorkshopProfile(
          id: 'ws-uncertified-1',
          shopName: 'ورشة غير معتمدة',
          city: 'طرابلس',
          isCertified: false,
          createdAt: DateTime(2026, 12, 1),
        ),
      );

      final allCertified = await workshopStorage.loadCertifiedWorkshops();
      expect(
        allCertified.any((w) => w.profile.shopName == 'ورشة النجم الساطع'),
        isTrue,
      );
      expect(
        allCertified.any((w) => w.profile.id == 'ws-uncertified-1'),
        isFalse,
      );
    });

    test('submits, updates, and deletes customer reviews for a workshop',
        () async {
      final workshopStorage = WorkshopStorageService();
      final initial = await workshopStorage.loadCertifiedWorkshops();
      final target = initial.firstWhere((w) => w.profile.id == 'ws-demo-1');
      final initialCount = target.reviewCount;

      final firstSubmit = await workshopStorage.submitWorkshopReview(
        WorkshopReview(
          id: 'rev-user-1',
          workshopId: target.profile.id,
          authorAccountId: 'acc-customer-1',
          authorUsername: 'ali',
          authorName: 'علي محمد',
          rating: 2,
          comment: 'تجربة متوسطة',
          createdAt: DateTime(2026, 12, 2),
        ),
      );
      expect(firstSubmit, hasLength(initialCount + 1));

      // Updating by the same authorAccountId replaces the previous review.
      final updatedSubmit = await workshopStorage.submitWorkshopReview(
        WorkshopReview(
          id: 'rev-user-1',
          workshopId: target.profile.id,
          authorAccountId: 'acc-customer-1',
          authorUsername: 'ali',
          authorName: 'علي محمد',
          rating: 5,
          comment: 'تم تحسين الخدمة، ممتازة الآن!',
          createdAt: DateTime(2026, 12, 3),
        ),
      );
      expect(updatedSubmit, hasLength(initialCount + 1));
      expect(
        updatedSubmit.firstWhere((r) => r.authorAccountId == 'acc-customer-1').rating,
        5,
      );

      final afterDelete = await workshopStorage.deleteWorkshopReview(
        workshopId: target.profile.id,
        reviewId: 'rev-user-1',
      );
      expect(afterDelete, hasLength(initialCount));
    });
  });

  group('ShopsScreen & ShopDetailsScreen Widget Tests', () {
    testWidgets('Regular user navigates to المحلات tab and views certified shops',
        (WidgetTester tester) async {
      await tester.pumpWidget(const OilReminderApp());
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('الدخول بالحساب التجريبي'));
      await tester.tap(find.text('الدخول بالحساب التجريبي'));
      await tester.pumpAndSettle();

      final shopsTab = find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('المحلات'),
      );
      expect(shopsTab, findsOneWidget);

      await tester.tap(shopsTab);
      await tester.pumpAndSettle();

      expect(find.text('المحلات المعتمدة'), findsOneWidget);
      expect(find.text('مركز الأمانة للزيوت والصيانة السريعة'), findsOneWidget);
      expect(find.text('معتمد'), findsWidgets);
      expect(find.text('الموقع الجغرافي'), findsWidgets);

      await tester.scrollUntilVisible(
        find.text('مركز النخبة لتغيير الزيوت'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('مركز النخبة لتغيير الزيوت'), findsOneWidget);
    });

    testWidgets(
        'ShopsScreen filters by search/city, launches geographic location, and submits a review',
        (WidgetTester tester) async {
      final launchedUrls = <String>[];
      final account = UserAccount.demo();

      await tester.pumpWidget(
        _wrapWithMaterialApp(
          ShopsScreen(
            currentAccount: account,
            onLaunchMapsUrl: (url) async {
              launchedUrls.add(url);
              return true;
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Filter by city chip "بنغازي".
      await tester.tap(find.widgetWithText(ChoiceChip, 'بنغازي'));
      await tester.pumpAndSettle();
      expect(
        find.text('مركز الأمانة للزيوت والصيانة السريعة'),
        findsOneWidget,
      );
      expect(find.text('مركز النخبة لتغيير الزيوت'), findsNothing);

      // Launch geographic location directly from shop card.
      await tester.tap(find.text('الموقع الجغرافي').first);
      await tester.pumpAndSettle();
      expect(
        launchedUrls,
        contains('https://maps.google.com/?q=32.1167,20.0667'),
      );

      // Open details screen for the shop.
      await tester.tap(find.text('التفاصيل والآراء').first);
      await tester.pumpAndSettle();

      expect(
        find.text('مركز الأمانة للزيوت والصيانة السريعة'),
        findsWidgets,
      );

      // Launch geographic location from details screen too.
      await tester.tap(find.text('الوصول إلى الموقع الجغرافي (الخرائط)'));
      await tester.pumpAndSettle();
      expect(launchedUrls, hasLength(2));

      await tester.scrollUntilVisible(
        find.text('آراء العملاء (2)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('آراء العملاء (2)'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('كريم البرغثي'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('كريم البرغثي'), findsOneWidget);

      // Add a new review.
      await tester.scrollUntilVisible(
        find.text('أضف تقييمك ورأيك'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('أضف تقييمك ورأيك'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'اكتب رأيك عن المحل (اختياري)'),
        'تعامل رائع وموقع سهل الوصول',
      );
      await tester.tap(find.text('نشر التقييم'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('آراء العملاء (3)'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('آراء العملاء (3)'), findsOneWidget);
      expect(find.text('تعامل رائع وموقع سهل الوصول'), findsOneWidget);

      // Return to ShopsScreen and verify review count updated on card.
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('(3 تقييم)'), findsOneWidget);
    });
  });
}
