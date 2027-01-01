import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../models/platform_news_item.dart';
import '../../../models/user_settings.dart';
import '../../../services/network_errors.dart';
import '../../../services/remote_auth_service.dart';
import '../../workshop/models/workshop_models.dart';
import '../../workshop/services/workshop_remote.dart';
import '../models/admin_models.dart';
import 'admin_repository.dart';

/// The admin panel on Supabase, for the pilot's first version: accept and
/// suspend workshops, plans, payments that activate subscriptions, and the
/// pilot metrics. The admin is a normal account whose role is `admin`.
///
/// News, team roles, platform settings and deleting accounts are deferred
/// by the launch plan; they read as empty and refuse changes here.
class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository({SupabaseClient? client}) : _injected = client;

  final SupabaseClient? _injected;
  SupabaseClient get _client => _injected ?? SupabaseConfig.clientOrNull!;

  static const _deferred = AdminPermissionException(
    'غير متاح في النسخة الأولى. يُدار من لوحة Supabase.',
  );

  // ------------------------------------------------------------------
  // Session
  // ------------------------------------------------------------------

  AdminAccount _adminFrom(Map<String, dynamic> p) => AdminAccount(
        id: p['id'] as String,
        username: p['username'] as String? ?? '',
        displayName: (p['display_name'] as String? ?? '').isEmpty
            ? p['username'] as String? ?? ''
            : p['display_name'] as String,
        passwordHash: '',
        salt: '',
        role: AdminRole.superAdmin,
        createdAt: DateTime.tryParse(p['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  Future<AdminAccount?> _currentAdmin() async {
    final id = _client.auth.currentUser?.id;
    if (id == null) return null;
    final p =
        await _client.from('profiles').select().eq('id', id).maybeSingle();
    if (p == null || p['role'] != 'admin') return null;
    return _adminFrom(p);
  }

  @override
  Future<AdminAccount?> restoreSession() => _currentAdmin();

  @override
  Future<AdminAuthResult> login({
    required String username,
    required String password,
  }) async {
    try {
      await _client.auth.signInWithPassword(
        email: RemoteAuthService.instance.emailFor(username),
        password: password,
      );
    } on AuthException {
      return const AdminAuthResult(
          error: 'اسم المستخدم أو كلمة المرور غير صحيحة.');
    } catch (_) {
      return const AdminAuthResult(error: 'تعذّر الاتصال بالخادم.');
    }
    final admin = await _currentAdmin();
    if (admin == null) {
      await _client.auth.signOut();
      return const AdminAuthResult(error: 'هذا الحساب ليس حساب مسؤول.');
    }
    return AdminAuthResult(account: admin);
  }

  @override
  Future<void> logout() => _client.auth.signOut();

  @override
  Future<List<AdminAccount>> loadAdminAccounts() async {
    final rows = await _client.from('profiles').select().eq('role', 'admin');
    return [for (final r in rows) _adminFrom(r)];
  }

  @override
  Future<void> upsertAdminAccount({
    required AdminAccount account,
    String? plainPassword,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  @override
  Future<void> toggleAdminActive({
    required String adminId,
    required bool isActive,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  // ------------------------------------------------------------------
  // Overview
  // ------------------------------------------------------------------

  @override
  Future<AdminOverviewStats> loadOverviewStats() async {
    final m =
        ((await _client.rpc('pilot_metrics')) as Map).cast<String, dynamic>();
    final cities = <String, int>{};
    for (final w in await _client.from('workshops').select('city')) {
      final c = (w['city'] as String? ?? '').trim();
      final key = c.isEmpty ? 'غير محددة' : c;
      cities[key] = (cities[key] ?? 0) + 1;
    }
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    var newsTotal = 0, newsPublished = 0;
    try {
      final news = await _client.from('platform_news').select('is_published');
      newsTotal = news.length;
      newsPublished = news.where((r) => r['is_published'] == true).length;
    } on PostgrestException {
      // 0015 not run yet.
    }
    return AdminOverviewStats(
      totalCustomers: n('customers'),
      totalWorkshopStaff: n('workshops_total'),
      totalCars: n('cars'),
      totalWorkshops: n('workshops_total'),
      certifiedWorkshops: n('workshops_active'),
      activeSubscriptions: n('active_subscriptions'),
      expiringSubscriptions: n('expiring_14_days'),
      totalServiceRecords: n('oil_changes'),
      totalRewardsApplied: n('rewards'),
      totalReviews: n('reviews'),
      averageRating: (m['average_rating'] as num?)?.toDouble() ?? 0,
      publishedNewsCount: newsPublished,
      totalNewsCount: newsTotal,
      cityWorkshopDistribution: cities,
      recentAuditLogs: const [],
      pilotMetrics: m,
    );
  }

  // ------------------------------------------------------------------
  // Workshops
  // ------------------------------------------------------------------

  static WorkshopSubscription? _latestSub(Object? rows) {
    final list = [
      for (final r in (rows as List? ?? const []))
        (r as Map).cast<String, dynamic>(),
    ]..sort((a, b) =>
        (b['expires_on'] as String).compareTo(a['expires_on'] as String));
    return list.isEmpty ? null : subscriptionFromRow(list.first);
  }

  static WorkshopSubscription subscriptionFromRow(Map<String, dynamic> r) =>
      WorkshopSubscription(
        id: r['id'] as String,
        workshopId: r['workshop_id'] as String,
        planId: r['plan_id'] as String? ?? '',
        planNameSnapshot: r['plan_name'] as String? ?? '',
        pricePaidLyd: (r['price_lyd'] as num?)?.toDouble() ?? 0,
        startedAt: DateTime.parse(r['starts_on'] as String),
        // Inclusive last day: the subscription runs out at its end.
        expiresAt: DateTime.parse(r['expires_on'] as String)
            .add(const Duration(days: 1)),
        isSuspended: r['is_suspended'] == true,
        notes: r['notes'] as String? ?? '',
        updatedAt: DateTime.tryParse(r['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  @override
  Future<List<AdminWorkshopSummary>> loadWorkshops() async {
    final rows = await _client
        .from('workshops')
        .select(
          '*, loyalty_rules(*), subscriptions(*), reviews(rating), '
          'loyalty_visits(count)',
        )
        .order('created_at', ascending: false);
    return [
      for (final w in rows)
        () {
          final ratings = [
            for (final r in (w['reviews'] as List? ?? const []))
              ((r as Map)['rating'] as num).toDouble(),
          ];
          final visits = (w['loyalty_visits'] as List? ?? const []);
          return AdminWorkshopSummary(
            profile: WorkshopProfile(
              id: w['id'] as String,
              shopName: w['shop_name'] as String? ?? '',
              phoneNumber: w['phone'] as String? ?? '',
              city: w['city'] as String? ?? '',
              address: w['address'] as String? ?? '',
              googleMapsUrl: w['maps_url'] as String? ?? '',
              // «معتمدة» in the admin screens means the workshop is active.
              isCertified: w['status'] == 'active',
              createdAt: DateTime.tryParse(w['created_at'] as String? ?? '') ??
                  DateTime.now(),
            ),
            staffAccounts: const [],
            loyaltyRules: [
              for (final r in (w['loyalty_rules'] as List? ?? const []))
                SupabaseWorkshopRemote.ruleFromRow(
                  (r as Map).cast<String, dynamic>(),
                ),
            ],
            serviceCount: visits.isEmpty
                ? 0
                : ((visits.first as Map)['count'] as num?)?.toInt() ?? 0,
            reviewsCount: ratings.length,
            averageRating: ratings.isEmpty
                ? 0
                : ratings.reduce((a, b) => a + b) / ratings.length,
            subscription: _latestSub(w['subscriptions']),
          );
        }(),
    ];
  }

  @override
  Future<List<AdminFleetSummary>> loadFleets() async {
    final rows = await _client.rpc('admin_fleets') as List;
    return [
      for (final r in rows)
        AdminFleetSummary.fromRow((r as Map).cast<String, dynamic>()),
    ];
  }

  @override
  Future<void> setFleetActive({
    required String fleetId,
    required bool isActive,
    required AdminAccount actor,
  }) async {
    await _client.rpc('admin_set_fleet_status', params: {
      'p_fleet': fleetId,
      'p_status': isActive ? 'active' : 'suspended',
    });
  }

  @override
  Future<void> setWorkshopCertified({
    required String workshopId,
    required bool isCertified,
    required AdminAccount actor,
  }) async {
    await _client.from('workshops').update(
        {'status': isCertified ? 'active' : 'suspended'}).eq('id', workshopId);
  }

  @override
  Future<void> saveWorkshopProfile({
    required WorkshopProfile profile,
    required AdminAccount actor,
  }) async {
    await _client.from('workshops').update({
      'shop_name': profile.shopName,
      'phone': profile.phoneNumber,
      'city': profile.city,
      'address': profile.address,
      'maps_url': profile.googleMapsUrl,
    }).eq('id', profile.id);
  }

  @override
  Future<void> toggleLoyaltyRuleActive({
    required String workshopId,
    required String ruleId,
    required bool isActive,
    required AdminAccount actor,
  }) =>
      // Loyalty rules belong to the workshop; the admin only reads them.
      throw const AdminPermissionException('قواعد الولاء تديرها الورشة نفسها.');

  // ------------------------------------------------------------------
  // Users
  // ------------------------------------------------------------------

  @override
  Future<List<AdminUserSummary>> loadUsers() async {
    final rows = await _client
        .from('profiles')
        .select()
        .neq('role', 'admin')
        .order('created_at', ascending: false);
    return [
      for (final p in rows)
        AdminUserSummary(
          account: UserAccount(
            id: p['id'] as String,
            username: p['username'] as String? ?? '',
            passwordHash: '',
            salt: '',
            role: AccountRole.fromName(p['role'] as String?),
            profile: UserProfile(
              displayName: p['display_name'] as String? ?? '',
              phoneNumber: p['phone'] as String? ?? '',
              city: p['city'] as String? ?? '',
            ),
            createdAt: DateTime.tryParse(p['created_at'] as String? ?? '') ??
                DateTime.now(),
          ),
          cars: const [],
          isSuspended: false,
        ),
    ];
  }

  @override
  Future<void> setUserSuspended({
    required String accountId,
    required bool suspended,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  @override
  Future<void> deleteUser({
    required String accountId,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  @override
  Future<void> setTemporaryPassword({
    required String accountId,
    required String password,
    required AdminAccount actor,
  }) async {
    try {
      await _client.rpc('admin_set_password', params: {
        'p_user_id': accountId,
        'p_password': password,
      });
    } on PostgrestException catch (e) {
      throw AdminPermissionException(switch (e.message) {
        final m when m.contains('admin_only') => 'هذه العملية للمدير فقط.',
        final m when m.contains('weak_password') =>
          'كلمة المرور 8 أحرف على الأقل.',
        final m when m.contains('user_not_found') =>
          'لم نجد هذا المستخدم، أو هو حساب مدير.',
        final m when m.contains('admin_set_password') =>
          'شغّل الترحيل 0013_admin_password_reset.sql أولاً.',
        _ => NetworkErrors.clean(e.message) == NetworkErrors.message
            ? NetworkErrors.message
            : 'تعذّر تعيين كلمة المرور.',
      });
    }
  }

  // ------------------------------------------------------------------
  // Plans, subscriptions, payments
  // ------------------------------------------------------------------

  static SubscriptionPlan planFromRow(Map<String, dynamic> r) =>
      SubscriptionPlan(
        id: r['id'] as String,
        name: r['name'] as String? ?? '',
        description: r['description'] as String? ?? '',
        priceLyd: (r['price_lyd'] as num?)?.toDouble() ?? 0,
        durationDays: (r['duration_days'] as num?)?.toInt() ?? 90,
        loyaltyEnabled: r['loyalty_enabled'] != false,
        isActive: r['is_active'] != false,
      );

  @override
  Future<List<SubscriptionPlan>> loadPlans() async {
    final rows = await _client
        .from('subscription_plans')
        .select()
        .order('price_lyd', ascending: true);
    return [for (final r in rows) planFromRow(r)];
  }

  @override
  Future<void> savePlan({
    required SubscriptionPlan plan,
    required AdminAccount actor,
  }) async {
    final row = {
      'name': plan.name,
      'description': plan.description,
      'price_lyd': plan.priceLyd,
      'duration_days': plan.durationDays,
      'loyalty_enabled': plan.loyaltyEnabled,
      'is_active': plan.isActive,
    };
    final isNew = plan.id.isEmpty || !_isUuid(plan.id);
    if (isNew) {
      await _client.from('subscription_plans').insert(row);
    } else {
      await _client.from('subscription_plans').update(row).eq('id', plan.id);
    }
  }

  static bool _isUuid(String id) => RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        caseSensitive: false,
      ).hasMatch(id);

  @override
  Future<void> deletePlan({
    required String planId,
    required AdminAccount actor,
  }) async {
    // Past subscriptions keep the plan's name; the plan just disappears.
    await _client.from('subscription_plans').delete().eq('id', planId);
  }

  @override
  Future<List<WorkshopSubscription>> loadWorkshopSubscriptions() async {
    final rows = await _client
        .from('subscriptions')
        .select()
        .order('expires_on', ascending: false);
    final latest = <String, WorkshopSubscription>{};
    for (final r in rows) {
      final s = subscriptionFromRow(r);
      latest.putIfAbsent(s.workshopId, () => s);
    }
    return latest.values.toList();
  }

  static const paymentMethods = {
    'cash': 'نقداً',
    'transfer': 'تحويل مصرفي',
    'wallet': 'محفظة إلكترونية',
    'other': 'أخرى',
  };

  @override
  Future<WorkshopSubscription> assignOrRenewSubscription({
    required String workshopId,
    required SubscriptionPlan plan,
    required AdminAccount actor,
    double? customPriceLyd,
    int? customDays,
    String notes = '',
    String paymentMethod = 'cash',
    DateTime? paidOn,
  }) async {
    final d = paidOn ?? DateTime.now();
    final row = await _client.rpc('record_subscription_payment', params: {
      'p_workshop_id': workshopId,
      'p_plan_id': plan.id,
      'p_amount_lyd': customPriceLyd ?? plan.priceLyd,
      'p_method':
          paymentMethods.containsKey(paymentMethod) ? paymentMethod : 'other',
      'p_paid_on':
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      'p_days': customDays,
      'p_notes': notes,
    });
    return subscriptionFromRow((row as Map).cast<String, dynamic>());
  }

  @override
  Future<void> setSubscriptionSuspended({
    required String workshopId,
    required bool suspended,
    required AdminAccount actor,
  }) async {
    final latest = await _client
        .from('subscriptions')
        .select('id')
        .eq('workshop_id', workshopId)
        .order('expires_on', ascending: false)
        .limit(1)
        .maybeSingle();
    if (latest != null) {
      await _client
          .from('subscriptions')
          .update({'is_suspended': suspended}).eq('id', latest['id'] as String);
    }
    await _client.from('workshops').update(
        {'status': suspended ? 'suspended' : 'active'}).eq('id', workshopId);
  }

  // ------------------------------------------------------------------
  // Deferred by the plan: news, records, settings, audit
  // ------------------------------------------------------------------

  @override
  Future<List<PlatformNewsItem>> loadAllNews() async {
    try {
      final rows = await _client
          .from('platform_news')
          .select()
          .order('is_pinned', ascending: false)
          .order('published_at', ascending: false);
      return [for (final r in rows) PlatformNewsItem.fromRow(r)];
    } on PostgrestException catch (e) {
      throw AdminPermissionException(e.message.contains('platform_news')
          ? 'شغّل الترحيل 0015_news_and_phone_lookup.sql أولاً.'
          : NetworkErrors.clean(e.message) == NetworkErrors.message
              ? NetworkErrors.message
              : 'تعذّر تحميل الأخبار.');
    }
  }

  @override
  Future<void> saveNews({
    required PlatformNewsItem item,
    required AdminAccount actor,
  }) async {
    try {
      final row = item.toRow();
      if (row.containsKey('id')) {
        await _client.from('platform_news').update(row).eq('id', row['id']);
      } else {
        await _client.from('platform_news').insert(row);
      }
    } on PostgrestException catch (e) {
      throw AdminPermissionException(
          NetworkErrors.clean(e.message) == NetworkErrors.message
              ? NetworkErrors.message
              : 'تعذّر حفظ الخبر.');
    }
  }

  @override
  Future<void> deleteNews({
    required String newsId,
    required AdminAccount actor,
  }) async {
    await _client.from('platform_news').delete().eq('id', newsId);
  }

  @override
  Future<List<AdminServiceRecordItem>> loadAllServiceRecords() async =>
      const [];

  @override
  Future<List<AdminReviewItem>> loadAllReviews() async {
    final rows = await _client
        .from('reviews')
        .select('*, workshops(shop_name), profiles(display_name, username)')
        .order('created_at', ascending: false);
    return [
      for (final r in rows)
        AdminReviewItem(
          workshopName:
              ((r['workshops'] as Map?)?['shop_name'] as String?) ?? '',
          review: WorkshopReview(
            id: r['id'] as String,
            workshopId: r['workshop_id'] as String,
            authorAccountId: r['author_id'] as String,
            authorUsername:
                ((r['profiles'] as Map?)?['username'] as String?) ?? '',
            authorName:
                ((r['profiles'] as Map?)?['display_name'] as String?) ?? '',
            rating: (r['rating'] as num).toInt(),
            comment: r['comment'] as String? ?? '',
            createdAt: DateTime.tryParse(r['created_at'] as String? ?? '') ??
                DateTime.now(),
          ),
        ),
    ];
  }

  @override
  Future<void> deleteReview({
    required String workshopId,
    required String reviewId,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  @override
  Future<PlatformSettings> loadPlatformSettings() async =>
      const PlatformSettings();

  @override
  Future<void> savePlatformSettings({
    required PlatformSettings settings,
    required AdminAccount actor,
  }) =>
      throw _deferred;

  @override
  Future<List<AdminAuditLog>> loadAuditLogs() async => const [];
}
