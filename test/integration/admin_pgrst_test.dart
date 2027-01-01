// Runs SupabaseAdminRepository against a real PostgREST on the local test
// database. Skipped unless ADDAD_PGRST_URL and ADDAD_ADMIN_TOKEN are set
// (see supabase/README.md, «اختبار مع PostgREST»). Run it after
// workshop_remote_pgrst_test.dart, on the same database.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/admin/models/admin_models.dart';
import 'package:oil_reminder_app/features/admin/repositories/admin_repository.dart';
import 'package:oil_reminder_app/features/admin/repositories/supabase_admin_repository.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart'
    show ShopSubscriptionStatus;
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/models/platform_news_item.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  final env = Platform.environment;
  final url = env['ADDAD_PGRST_URL'];
  final token = env['ADDAD_ADMIN_TOKEN'];
  final skip = url == null || token == null ? 'no local PostgREST' : null;

  late SupabaseAdminRepository repo;
  final actor = AdminAccount(
    id: 'boss',
    username: 'boss',
    displayName: 'boss',
    passwordHash: '',
    salt: '',
    role: AdminRole.superAdmin,
    createdAt: DateTime(2026),
  );
  setUpAll(() {
    if (skip != null) return;
    repo = SupabaseAdminRepository(
      client: SupabaseClient(url!, 'anon', accessToken: () async => token),
    );
  });

  test('plans: create, edit, list', () async {
    await repo.savePlan(
      plan: const SubscriptionPlan(
        id: '',
        name: 'ثلاثة أشهر',
        priceLyd: 150,
        durationDays: 90,
      ),
      actor: actor,
    );
    await repo.savePlan(
      plan: const SubscriptionPlan(
        id: 'plan-local',
        name: 'سنة',
        priceLyd: 500,
        durationDays: 365,
      ),
      actor: actor,
    );
    var plans = await repo.loadPlans();
    expect(plans.map((p) => p.name), ['ثلاثة أشهر', 'سنة']);
    await repo.savePlan(
        plan: plans.first.copyWith(priceLyd: 140), actor: actor);
    plans = await repo.loadPlans();
    expect(plans.first.priceLyd, 140);
  }, skip: skip);

  test('workshops list with rules, reviews and visit counts', () async {
    final ws = await repo.loadWorkshops();
    expect(
        ws.map((w) => w.profile.shopName), containsAll(['ورشة أ', 'ورشة ب']));
    final a = ws.singleWhere((w) => w.profile.shopName == 'ورشة أ');
    expect(a.profile.isCertified, isTrue);
    expect(a.loyaltyRules, hasLength(1));
    expect(a.reviewsCount, 1);
    expect(a.averageRating, 5);
    expect(a.serviceCount, 2);
  }, skip: skip);

  test('a payment activates a suspended workshop and its subscription',
      () async {
    final b = (await repo.loadWorkshops())
        .singleWhere((w) => w.profile.shopName == 'ورشة ب');
    await repo.setWorkshopCertified(
      workshopId: b.profile.id,
      isCertified: false,
      actor: actor,
    );
    expect(
      (await repo.loadWorkshops())
          .singleWhere((w) => w.profile.id == b.profile.id)
          .profile
          .isCertified,
      isFalse,
    );

    final plan = (await repo.loadPlans()).first;
    final sub = await repo.assignOrRenewSubscription(
      workshopId: b.profile.id,
      plan: plan,
      actor: actor,
      paymentMethod: 'transfer',
      paidOn: DateTime.now(),
    );
    expect(sub.planNameSnapshot, 'ثلاثة أشهر');
    expect(sub.pricePaidLyd, 140);
    expect(sub.daysRemaining(), inInclusiveRange(89, 90));

    final after = (await repo.loadWorkshops())
        .singleWhere((w) => w.profile.id == b.profile.id);
    expect(after.profile.isCertified, isTrue);
    expect(after.subscription?.id, sub.id);
    expect(await repo.loadWorkshopSubscriptions(), hasLength(1));

    // Workshop B reads the same subscription for its «الورشة» tab.
    final ws2Token = env['ADDAD_WS2_TOKEN'];
    if (ws2Token != null) {
      final mine = await SupabaseWorkshopRemote(
        client: SupabaseClient(url!, 'anon', accessToken: () async => ws2Token),
      ).fetchSubscription(b.profile.id);
      expect(mine?.planName, 'ثلاثة أشهر');
      expect(mine?.status(), ShopSubscriptionStatus.active);
    }
  }, skip: skip);

  test('overview shows the pilot metrics', () async {
    final s = await repo.loadOverviewStats();
    expect(s.totalCustomers, 1);
    expect(s.totalWorkshops, 2);
    expect(s.activeSubscriptions, 1);
    expect(s.pilotMetrics?['paying_workshops'], 1);
    expect(s.totalReviews, 1);
  }, skip: skip);

  test('reviews and users are listed', () async {
    final reviews = await repo.loadAllReviews();
    expect(reviews.single.workshopName, 'ورشة أ');
    expect(reviews.single.review.authorUsername, 'cust_one');
    final users = await repo.loadUsers();
    expect(users.map((u) => u.account.username), contains('cust_one'));
    expect(users.map((u) => u.account.username), isNot(contains('boss')));
  }, skip: skip);

  test('a temporary password is set for a customer, not for nonsense',
      () async {
    final cust = (await repo.loadUsers())
        .singleWhere((u) => u.account.username == 'cust_one');
    await repo.setTemporaryPassword(
      accountId: cust.account.id,
      password: 'addad-2345-abcd',
      actor: actor,
    );
    await expectLater(
      repo.setTemporaryPassword(
        accountId: cust.account.id,
        password: 'short',
        actor: actor,
      ),
      throwsA(isA<AdminPermissionException>()),
    );
  }, skip: skip);

  test('news the admin publishes reaches customers; drafts do not', () async {
    final now = DateTime.now();
    await repo.saveNews(
      item: PlatformNewsItem(
        id: 'news-new',
        title: 'خبر من الإدارة',
        summary: 'ملخص',
        body: 'نص',
        publishedAt: now.subtract(const Duration(minutes: 1)),
        updatedAt: now,
      ),
      actor: actor,
    );
    await repo.saveNews(
      item: PlatformNewsItem(
        id: 'news-draft',
        title: 'مسودة',
        summary: '',
        body: '',
        isPublished: false,
        publishedAt: now,
        updatedAt: now,
      ),
      actor: actor,
    );
    expect(await repo.loadAllNews(), hasLength(2));
    final custToken = env['ADDAD_CUST_TOKEN'];
    if (custToken != null) {
      final rows =
          await SupabaseClient(url!, 'anon', accessToken: () async => custToken)
              .from('platform_news')
              .select('title');
      expect(rows.map((r) => r['title']), ['خبر من الإدارة']);
    }
  }, skip: skip);

  test('a phone another account uses is refused when editing the profile',
      () async {
    final custToken = env['ADDAD_CUST_TOKEN'];
    if (custToken == null) return;
    final cust =
        SupabaseClient(url!, 'anon', accessToken: () async => custToken);
    const me = '00000000-0000-0000-0000-0000000000a1';
    final taken = (await repo.loadUsers())
        .firstWhere((u) => u.account.username != 'cust_one')
        .account
        .profile
        .phoneNumber;
    await expectLater(
      cust.from('profiles').update({'phone': taken}).eq('id', me),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', '23505')),
    );
  }, skip: skip);

  // Last of both files: it deletes the seeded customer.
  test('the customer deletes their account; nobody else is touched', () async {
    final custToken = env['ADDAD_CUST_TOKEN'];
    if (custToken == null) return;
    final usersBefore = await repo.loadUsers();
    final res =
        await SupabaseClient(url!, 'anon', accessToken: () async => custToken)
            .rpc('delete_my_account');
    expect((res as Map)['deleted'], isTrue);
    final usersAfter = await repo.loadUsers();
    expect(usersAfter, hasLength(usersBefore.length - 1));
    expect(
        usersAfter.map((u) => u.account.username), isNot(contains('cust_one')));
    // Both workshops are still there.
    expect(await repo.loadWorkshops(), hasLength(2));
  }, skip: skip);
}
