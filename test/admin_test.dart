import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/admin/models/admin_models.dart';
import 'package:oil_reminder_app/features/admin/repositories/admin_repository.dart';
import 'package:oil_reminder_app/features/admin/repositories/local_admin_repository.dart';
import 'package:oil_reminder_app/main_admin.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/platform_news_item.dart';
import 'package:oil_reminder_app/screens/dashboard_screen.dart';
import 'package:oil_reminder_app/services/platform_news_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Admin RBAC & LocalAdminRepository', () {
    test('enforces permissions for superAdmin, moderator, and support',
        () async {
      final repo = LocalAdminRepository();
      final superLogin = await repo.login(
        username: 'super_admin',
        password: 'admin123',
      );
      final modLogin = await repo.login(
        username: 'moderator',
        password: 'mod123',
      );
      final supLogin = await repo.login(
        username: 'support',
        password: 'sup123',
      );

      expect(superLogin.isSuccess, isTrue);
      expect(modLogin.isSuccess, isTrue);
      expect(supLogin.isSuccess, isTrue);

      final superAdmin = superLogin.account!;
      final moderator = modLogin.account!;
      final support = supLogin.account!;

      expect(superAdmin.hasPermission(AdminPermission.manageTeamAndSettings),
          isTrue);
      expect(moderator.hasPermission(AdminPermission.manageWorkshops), isTrue);
      expect(moderator.hasPermission(AdminPermission.manageSubscriptionPlans),
          isFalse);
      expect(support.hasPermission(AdminPermission.viewSubscriptions), isTrue);
      expect(support.hasPermission(AdminPermission.manageNews), isFalse);

      // Support cannot create news.
      await expectLater(
        () => repo.saveNews(
          item: PlatformNewsItem(
            id: 'n-blocked',
            title: 'خبر غير مصرح',
            summary: 'ملخص',
            body: 'محتوى',
            publishedAt: DateTime.now(),
            updatedAt: DateTime.now(),
          ),
          actor: support,
        ),
        throwsA(isA<AdminPermissionException>()),
      );

      // Moderator cannot create subscription plans.
      await expectLater(
        () => repo.savePlan(
          plan: const SubscriptionPlan(
            id: 'p-blocked',
            name: 'باقة',
            priceLyd: 50,
            durationDays: 30,
          ),
          actor: moderator,
        ),
        throwsA(isA<AdminPermissionException>()),
      );
    });

    test('news CRUD updates published feed sorted by pinned then newest',
        () async {
      final repo = LocalAdminRepository();
      final newsService = PlatformNewsService();
      final actor = (await repo.login(
        username: 'moderator',
        password: 'mod123',
      ))
          .account!;

      final now = DateTime.now();
      await repo.saveNews(
        item: PlatformNewsItem(
          id: 'news-custom-1',
          title: 'خبر تجريبي عاجل',
          summary: 'ملخص قصير',
          body: 'تفاصيل كاملة للخبر',
          category: NewsCategory.alert,
          isPublished: true,
          isPinned: true,
          publishedAt: now,
          updatedAt: now,
        ),
        actor: actor,
      );

      await repo.saveNews(
        item: PlatformNewsItem(
          id: 'news-draft-1',
          title: 'مسودة غير منشورة',
          summary: 'مخفي',
          body: 'محتوى مخفي',
          isPublished: false,
          publishedAt: now,
          updatedAt: now,
        ),
        actor: actor,
      );

      final published = await newsService.loadPublishedNews();
      expect(published.any((n) => n.id == 'news-custom-1'), isTrue);
      expect(published.any((n) => n.id == 'news-draft-1'), isFalse);
      expect(published.first.isPinned, isTrue);

      await repo.deleteNews(newsId: 'news-custom-1', actor: actor);
      final afterDelete = await repo.loadAllNews();
      expect(afterDelete.any((n) => n.id == 'news-custom-1'), isFalse);
    });

    test('subscription assignment, renewal, and overview stats work locally',
        () async {
      final repo = LocalAdminRepository();
      final superAdmin = (await repo.login(
        username: 'super_admin',
        password: 'admin123',
      ))
          .account!;

      const customPlan = SubscriptionPlan(
        id: 'plan-gold',
        name: 'الباقة الذهبية',
        priceLyd: 250,
        durationDays: 90,
      );
      await repo.savePlan(plan: customPlan, actor: superAdmin);

      final sub = await repo.assignOrRenewSubscription(
        workshopId: 'ws-demo-1',
        plan: customPlan,
        actor: superAdmin,
        notes: 'تم الدفع نقداً',
      );
      expect(sub.planId, 'plan-gold');
      expect(sub.statusAt(), WorkshopSubscriptionStatus.active);

      await repo.setSubscriptionSuspended(
        workshopId: 'ws-demo-1',
        suspended: true,
        actor: superAdmin,
      );
      final subs = await repo.loadWorkshopSubscriptions();
      final updated = subs.firstWhere((s) => s.workshopId == 'ws-demo-1');
      expect(updated.statusAt(), WorkshopSubscriptionStatus.suspended);

      final stats = await repo.loadOverviewStats();
      expect(stats.totalWorkshops, greaterThanOrEqualTo(4));
      expect(stats.recentAuditLogs, isNotEmpty);
    });
  });

  group('Dashboard Latest News & SuperAdminWebApp UI', () {
    testWidgets(
        'DashboardScreen displays published news below car cards and opens details',
        (WidgetTester tester) async {
      final car = OilReminderConfig.initial(id: 'car-1').copyWith(
        make: 'تويوتا',
        model: 'كامري',
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: DashboardScreen(
            cars: [car],
            selectedIndex: 0,
            onSelectedIndexChanged: (_) {},
            onCarUpdated: (_) {},
            onEditCar: (_) {},
            onAddCar: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('آخر الأخبار'));
      await tester.pumpAndSettle();
      expect(find.text('آخر الأخبار'), findsOneWidget);
      expect(
        find.text('إطلاق برنامج الولاء مع الورش المعتمدة'),
        findsOneWidget,
      );

      await tester.tap(find.text('إطلاق برنامج الولاء مع الورش المعتمدة'));
      await tester.pumpAndSettle();
      expect(find.text('إغلاق'), findsOneWidget);
    });

    testWidgets(
        'SuperAdminWebApp logs in and hides superAdmin-only tabs for support',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = LocalAdminRepository();
      await tester.pumpWidget(SuperAdminWebApp(repository: repo));
      await tester.pumpAndSettle();

      // Login via quick support chip
      await tester.tap(find.text('دعم فني'));
      await tester.pumpAndSettle();

      // The petrol sidebar from the design.
      expect(find.text('لوحة الإدارة'), findsWidgets);
      expect(find.text('الاشتراكات والباقات'), findsOneWidget);
      expect(find.text('آخر الأخبار'), findsOneWidget);
      expect(find.text('الإدارة والتدقيق'), findsNothing);

      // Logout and login as super_admin
      await tester.tap(find.byIcon(Icons.logout));
      await tester.pumpAndSettle();
      await tester.tap(find.text('المسؤول الأعلى'));
      await tester.pumpAndSettle();

      expect(find.text('الإدارة والتدقيق'), findsOneWidget);
    });
  });
}
