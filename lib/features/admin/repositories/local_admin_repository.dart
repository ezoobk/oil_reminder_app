import '../../fleet/services/fleet_expense_service.dart';
import '../../fleet/services/fleet_profile_store.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../models/platform_news_item.dart';
import '../../../models/user_settings.dart';
import '../../../services/platform_news_service.dart';
import '../../../services/storage_service.dart';
import '../../workshop/models/workshop_models.dart';
import '../../workshop/services/workshop_storage_service.dart';
import '../models/admin_models.dart';
import 'admin_repository.dart';

class LocalAdminRepository implements AdminRepository {
  LocalAdminRepository({
    StorageService? storage,
    WorkshopStorageService? workshopStorage,
    PlatformNewsService? newsService,
  })  : _storage = storage ?? StorageService(),
        _workshopStorage = workshopStorage ??
            WorkshopStorageService(storage: storage ?? StorageService()),
        _newsService = newsService ?? PlatformNewsService();

  final StorageService _storage;
  final WorkshopStorageService _workshopStorage;
  final PlatformNewsService _newsService;

  static const String _adminAccountsKey = 'oil_admin_accounts_v1';
  static const String _activeAdminIdKey = 'oil_admin_active_id_v1';
  static const String _suspendedUserIdsKey = 'oil_admin_suspended_users_v1';
  static const String _plansKey = 'oil_admin_subscription_plans_v1';
  static const String _subscriptionsKey = 'oil_admin_workshop_subs_v1';
  static const String _subscriptionsSeededKey =
      'oil_admin_workshop_subs_seeded_v1';
  static const String _auditLogsKey = 'oil_admin_audit_logs_v1';
  static const String _platformSettingsKey = 'oil_admin_platform_settings_v1';

  void _requirePermission(AdminAccount actor, AdminPermission permission) {
    if (!actor.hasPermission(permission)) {
      throw const AdminPermissionException(
        'ليس لديك الصلاحية الكافية لتنفيذ هذا الإجراء',
      );
    }
  }

  Future<void> _recordAudit({
    required AdminAccount actor,
    required String action,
    required String targetType,
    required String targetId,
    required String details,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final logs = await loadAuditLogs();
    final now = DateTime.now();
    final entry = AdminAuditLog(
      id: 'audit-${now.microsecondsSinceEpoch}',
      adminId: actor.id,
      adminUsername: actor.username,
      adminRole: actor.role,
      action: action,
      targetType: targetType,
      targetId: targetId,
      details: details,
      createdAt: now,
    );
    final next = [entry, ...logs].take(300).toList();
    await prefs.setString(
      _auditLogsKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
  }

  Future<Set<String>> _loadSuspendedUserIds(SharedPreferences prefs) async {
    final raw = prefs.getString(_suspendedUserIdsKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toSet();
      }
    } catch (_) {}
    return <String>{};
  }

  @override
  Future<List<AdminAccount>> loadAdminAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_adminAccountsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map<String, dynamic>>()
              .map(AdminAccount.fromJson)
              .where((a) => a.username.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) return parsed;
        }
      } catch (_) {}
    }

    final defaults = AdminAccount.defaultSamples();
    await prefs.setString(
      _adminAccountsKey,
      jsonEncode(defaults.map((e) => e.toJson()).toList()),
    );
    return defaults;
  }

  @override
  Future<AdminAccount?> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final activeId = prefs.getString(_activeAdminIdKey);
    if (activeId == null || activeId.isEmpty) return null;
    final accounts = await loadAdminAccounts();
    for (final account in accounts) {
      if (account.id == activeId && account.isActive) return account;
    }
    return null;
  }

  @override
  Future<AdminAuthResult> login({
    required String username,
    required String password,
  }) async {
    final normalized = UserAccount.normalizeUsername(username);
    if (normalized.isEmpty || password.isEmpty) {
      return const AdminAuthResult(
        error: 'يرجى إدخال اسم المستخدم وكلمة المرور',
      );
    }

    final accounts = await loadAdminAccounts();
    for (final account in accounts) {
      if (account.username == normalized) {
        if (!account.isActive) {
          return const AdminAuthResult(
            error: 'هذا الحساب الإداري موقوف حالياً',
          );
        }
        if (PasswordHasher.verify(
            password, account.salt, account.passwordHash)) {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(_activeAdminIdKey, account.id);
          return AdminAuthResult(account: account);
        }
        return const AdminAuthResult(
          error: 'اسم المستخدم أو كلمة المرور غير صحيحة',
        );
      }
    }
    return const AdminAuthResult(
      error: 'اسم المستخدم أو كلمة المرور غير صحيحة',
    );
  }

  @override
  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_activeAdminIdKey);
  }

  @override
  Future<void> upsertAdminAccount({
    required AdminAccount account,
    String? plainPassword,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageTeamAndSettings);
    final accounts = await loadAdminAccounts();
    final normalized = UserAccount.normalizeUsername(account.username);
    final index = accounts.indexWhere((a) => a.id == account.id);

    AdminAccount toSave = account.copyWith(username: normalized);
    if (plainPassword != null && plainPassword.trim().isNotEmpty) {
      final salt =
          'adm-salt-${DateTime.now().microsecondsSinceEpoch}-$normalized';
      toSave = toSave.copyWith(
        salt: salt,
        passwordHash: PasswordHasher.hash(plainPassword.trim(), salt),
      );
    }

    final next = [...accounts];
    if (index >= 0) {
      next[index] = toSave;
    } else {
      next.add(toSave);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _adminAccountsKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    await _recordAudit(
      actor: actor,
      action: index >= 0 ? 'تعديل مشرف' : 'إضافة مشرف',
      targetType: 'admin_account',
      targetId: toSave.id,
      details: '${toSave.displayName} (${toSave.role.arabicLabel})',
    );
  }

  @override
  Future<void> toggleAdminActive({
    required String adminId,
    required bool isActive,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageTeamAndSettings);
    if (adminId == actor.id && !isActive) {
      throw const AdminPermissionException('لا يمكنك تعطيل حسابك النشط حالياً');
    }
    final accounts = await loadAdminAccounts();
    final next = [
      for (final a in accounts)
        a.id == adminId ? a.copyWith(isActive: isActive) : a,
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _adminAccountsKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    await _recordAudit(
      actor: actor,
      action: isActive ? 'تفعيل مشرف' : 'إيقاف مشرف',
      targetType: 'admin_account',
      targetId: adminId,
      details: isActive ? 'تم تفعيل الحساب الإداري' : 'تم إيقاف الحساب الإداري',
    );
  }

  static String _fleetActiveKey(String id) => 'fleet_admin_active_$id';

  @override
  Future<List<AdminFleetSummary>> loadFleets() async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now();
    final result = <AdminFleetSummary>[];
    for (final a in await _storage.loadAccounts()) {
      if (!a.isFleet) continue;
      final fleet = await FleetProfileStore.load(a.id);
      final cars = await _storage.loadCars(accountId: a.id);
      final expenses = FleetExpenseService(accountId: a.id);
      await expenses.load();
      result.add(AdminFleetSummary(
        id: a.id,
        companyName: fleet.displayName,
        username: a.username,
        managerName: a.profile.displayName,
        phone: a.profile.phoneNumber,
        city: fleet.city.isNotEmpty ? fleet.city : a.profile.city,
        isActive: prefs.getBool(_fleetActiveKey(a.id)) ?? true,
        createdAt: a.createdAt,
        vehicleCount: cars.length,
        spentThisMonth: expenses.items
            .where((e) =>
                e.spentOn.year == now.year && e.spentOn.month == now.month)
            .fold(0, (s, e) => s + e.amountLyd),
      ));
    }
    result.sort((x, y) => y.createdAt.compareTo(x.createdAt));
    return result;
  }

  @override
  Future<void> setFleetActive({
    required String fleetId,
    required bool isActive,
    required AdminAccount actor,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_fleetActiveKey(fleetId), isActive);
  }

  @override
  Future<List<AdminWorkshopSummary>> loadWorkshops() async {
    final ids = await _workshopStorage.loadAllWorkshopIds();
    final accounts = await _storage.loadAccounts();
    final subscriptions = await loadWorkshopSubscriptions();
    final subByWorkshop = {
      for (final s in subscriptions) s.workshopId: s,
    };

    final result = <AdminWorkshopSummary>[];
    for (final id in ids) {
      final profile = await _workshopStorage.loadWorkshopProfile(id);
      final staff =
          accounts.where((a) => a.isWorkshop && a.workshopId == id).toList();
      final rules = await _workshopStorage.loadLoyaltyRules(id);
      final records = await _workshopStorage.loadServiceRecords(id);
      final reviews = await _workshopStorage.loadWorkshopReviews(id);
      final avg = reviews.isEmpty
          ? 0.0
          : reviews.map((r) => r.rating).reduce((a, b) => a + b) /
              reviews.length;
      result.add(
        AdminWorkshopSummary(
          profile: profile,
          staffAccounts: staff,
          loyaltyRules: rules,
          serviceCount: records.length,
          reviewsCount: reviews.length,
          averageRating: avg,
          subscription: subByWorkshop[id],
        ),
      );
    }
    return result;
  }

  @override
  Future<void> setWorkshopCertified({
    required String workshopId,
    required bool isCertified,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageWorkshops);
    final profile = await _workshopStorage.loadWorkshopProfile(workshopId);
    final updated = profile.copyWith(isCertified: isCertified);
    await _workshopStorage.saveWorkshopProfile(updated);
    await _recordAudit(
      actor: actor,
      action: isCertified ? 'اعتماد ورشة' : 'إلغاء اعتماد ورشة',
      targetType: 'workshop',
      targetId: workshopId,
      details: updated.shopName,
    );
  }

  @override
  Future<void> saveWorkshopProfile({
    required WorkshopProfile profile,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageWorkshops);
    await _workshopStorage.saveWorkshopProfile(profile);
    await _recordAudit(
      actor: actor,
      action: 'حفظ بيانات ورشة',
      targetType: 'workshop',
      targetId: profile.id,
      details: '${profile.shopName} - ${profile.city}',
    );
  }

  @override
  Future<void> toggleLoyaltyRuleActive({
    required String workshopId,
    required String ruleId,
    required bool isActive,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageWorkshops);
    final rules = await _workshopStorage.loadLoyaltyRules(workshopId);
    final next = [
      for (final r in rules)
        r.id == ruleId ? r.copyWith(isActive: isActive) : r,
    ];
    await _workshopStorage.saveLoyaltyRules(workshopId, next);
    await _recordAudit(
      actor: actor,
      action: isActive ? 'تفعيل قاعدة ولاء' : 'تعطيل قاعدة ولاء',
      targetType: 'loyalty_rule',
      targetId: ruleId,
      details: 'ورشة: $workshopId',
    );
  }

  @override
  Future<List<AdminUserSummary>> loadUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final accounts = await _storage.loadAccounts();
    final suspendedIds = await _loadSuspendedUserIds(prefs);

    final summaries = <AdminUserSummary>[];
    for (final account in accounts) {
      final cars = account.isCustomer
          ? await _storage.loadCars(accountId: account.id)
          : const <OilReminderConfig>[];
      summaries.add(
        AdminUserSummary(
          account: account,
          cars: cars,
          isSuspended: suspendedIds.contains(account.id),
        ),
      );
    }
    return summaries;
  }

  @override
  Future<void> setUserSuspended({
    required String accountId,
    required bool suspended,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.suspendUsers);
    final prefs = await SharedPreferences.getInstance();
    final ids = await _loadSuspendedUserIds(prefs);
    if (suspended) {
      ids.add(accountId);
    } else {
      ids.remove(accountId);
    }
    await prefs.setString(_suspendedUserIdsKey, jsonEncode(ids.toList()));
    await _recordAudit(
      actor: actor,
      action: suspended ? 'تجميد حساب' : 'فك تجميد حساب',
      targetType: 'user_account',
      targetId: accountId,
      details: suspended ? 'تم تجميد الحساب' : 'تم إعادة تفعيل الحساب',
    );
  }

  @override
  Future<void> setTemporaryPassword({
    required String accountId,
    required String password,
    required AdminAccount actor,
  }) async =>
      throw const AdminPermissionException(
        'كلمة المرور المؤقتة تعمل مع الحسابات على الخادم فقط.',
      );

  @override
  Future<void> deleteUser({
    required String accountId,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.deleteUsers);
    await _storage.deleteAccount(accountId);
    await _recordAudit(
      actor: actor,
      action: 'حذف حساب مستخدم',
      targetType: 'user_account',
      targetId: accountId,
      details: 'تم حذف الحساب نهائياً من السجل المحلي',
    );
  }

  @override
  Future<List<SubscriptionPlan>> loadPlans() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_plansKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map<String, dynamic>>()
              .map(SubscriptionPlan.fromJson)
              .where((p) => p.name.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) return parsed;
        }
      } catch (_) {}
    }

    final defaults = SubscriptionPlan.defaultPlans();
    await prefs.setString(
      _plansKey,
      jsonEncode(defaults.map((e) => e.toJson()).toList()),
    );
    return defaults;
  }

  @override
  Future<void> savePlan({
    required SubscriptionPlan plan,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageSubscriptionPlans);
    final plans = await loadPlans();
    final index = plans.indexWhere((p) => p.id == plan.id);
    final next = [...plans];
    if (index >= 0) {
      next[index] = plan;
    } else {
      next.add(plan);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _plansKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    await _recordAudit(
      actor: actor,
      action: index >= 0 ? 'تعديل باقة اشتراك' : 'إضافة باقة اشتراك',
      targetType: 'subscription_plan',
      targetId: plan.id,
      details: '${plan.name} (${plan.priceLyd.toStringAsFixed(0)} د.ل)',
    );
  }

  @override
  Future<void> deletePlan({
    required String planId,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageSubscriptionPlans);
    final plans = await loadPlans();
    final next = plans.where((p) => p.id != planId).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _plansKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    await _recordAudit(
      actor: actor,
      action: 'حذف باقة اشتراك',
      targetType: 'subscription_plan',
      targetId: planId,
      details: 'تم حذف الباقة',
    );
  }

  @override
  Future<List<WorkshopSubscription>> loadWorkshopSubscriptions() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_subscriptionsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(WorkshopSubscription.fromJson)
              .toList();
        }
      } catch (_) {}
    }

    if (prefs.getBool(_subscriptionsSeededKey) != true) {
      final ids = await _workshopStorage.loadAllWorkshopIds();
      final plans = await loadPlans();
      final now = DateTime.now();
      final seeded = <WorkshopSubscription>[];
      for (int i = 0; i < ids.length; i++) {
        final plan = plans[i % plans.length];
        final expiresAt = i == 1
            ? now.add(const Duration(days: 4))
            : now.add(Duration(days: plan.durationDays));
        seeded.add(
          WorkshopSubscription(
            id: 'sub-seed-${ids[i]}',
            workshopId: ids[i],
            planId: plan.id,
            planNameSnapshot: plan.name,
            pricePaidLyd: plan.priceLyd,
            startedAt: now.subtract(const Duration(days: 10)),
            expiresAt: expiresAt,
            notes: 'اشتراك مبدئي تجريبي',
            updatedAt: now,
          ),
        );
      }
      await prefs.setString(
        _subscriptionsKey,
        jsonEncode(seeded.map((e) => e.toJson()).toList()),
      );
      await prefs.setBool(_subscriptionsSeededKey, true);
      return seeded;
    }

    return [];
  }

  @override
  Future<WorkshopSubscription> assignOrRenewSubscription({
    required String workshopId,
    required SubscriptionPlan plan,
    required AdminAccount actor,
    double? customPriceLyd,
    int? customDays,
    String notes = '',
    // Recorded on the server only (SupabaseAdminRepository).
    String paymentMethod = 'cash',
    DateTime? paidOn,
  }) async {
    _requirePermission(actor, AdminPermission.manageWorkshopSubscriptions);
    final existing = await loadWorkshopSubscriptions();
    final now = DateTime.now();
    final durationDays = (customDays ?? plan.durationDays).clamp(1, 3650);
    final price = customPriceLyd ?? plan.priceLyd;

    final currentIdx = existing.indexWhere((s) => s.workshopId == workshopId);
    final current = currentIdx >= 0 ? existing[currentIdx] : null;
    final baseStart = current != null && current.expiresAt.isAfter(now)
        ? current.expiresAt
        : now;

    final nextSub = WorkshopSubscription(
      id: current?.id ?? 'sub-${now.microsecondsSinceEpoch}',
      workshopId: workshopId,
      planId: plan.id,
      planNameSnapshot: plan.name,
      pricePaidLyd: price,
      startedAt: current != null && current.expiresAt.isAfter(now)
          ? current.startedAt
          : now,
      expiresAt: baseStart.add(Duration(days: durationDays)),
      isSuspended: false,
      notes: notes.trim(),
      updatedAt: now,
    );

    final nextList = [...existing];
    if (currentIdx >= 0) {
      nextList[currentIdx] = nextSub;
    } else {
      nextList.add(nextSub);
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _subscriptionsKey,
      jsonEncode(nextList.map((e) => e.toJson()).toList()),
    );
    await prefs.setBool(_subscriptionsSeededKey, true);
    await _recordAudit(
      actor: actor,
      action: current != null ? 'تجديد/تعديل اشتراك ورشة' : 'تفعيل اشتراك ورشة',
      targetType: 'workshop_subscription',
      targetId: workshopId,
      details: '${plan.name} لمدة $durationDays يوم',
    );
    return nextSub;
  }

  @override
  Future<void> setSubscriptionSuspended({
    required String workshopId,
    required bool suspended,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageWorkshopSubscriptions);
    final existing = await loadWorkshopSubscriptions();
    final next = [
      for (final s in existing)
        if (s.workshopId == workshopId)
          s.copyWith(isSuspended: suspended, updatedAt: DateTime.now())
        else
          s,
    ];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _subscriptionsKey,
      jsonEncode(next.map((e) => e.toJson()).toList()),
    );
    await _recordAudit(
      actor: actor,
      action: suspended ? 'إيقاف اشتراك ورشة' : 'استئناف اشتراك ورشة',
      targetType: 'workshop_subscription',
      targetId: workshopId,
      details:
          suspended ? 'تم إيقاف الاشتراك مؤقتاً' : 'تم إعادة تفعيل الاشتراك',
    );
  }

  @override
  Future<List<PlatformNewsItem>> loadAllNews() => _newsService.loadAllNews();

  @override
  Future<void> saveNews({
    required PlatformNewsItem item,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageNews);
    final existing = await _newsService.loadAllNews();
    final isEdit = existing.any((n) => n.id == item.id);
    await _newsService.upsertNews(
      item.copyWith(
        updatedAt: DateTime.now(),
        createdByAdminId:
            item.createdByAdminId.isEmpty ? actor.id : item.createdByAdminId,
      ),
    );
    await _recordAudit(
      actor: actor,
      action: isEdit ? 'تعديل خبر' : 'إنشاء خبر جديد',
      targetType: 'platform_news',
      targetId: item.id,
      details: item.title,
    );
  }

  @override
  Future<void> deleteNews({
    required String newsId,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageNews);
    await _newsService.deleteNews(newsId);
    await _recordAudit(
      actor: actor,
      action: 'حذف خبر',
      targetType: 'platform_news',
      targetId: newsId,
      details: 'تم حذف الخبر من المنصة',
    );
  }

  @override
  Future<List<AdminServiceRecordItem>> loadAllServiceRecords() async {
    final ids = await _workshopStorage.loadAllWorkshopIds();
    final items = <AdminServiceRecordItem>[];
    for (final id in ids) {
      final profile = await _workshopStorage.loadWorkshopProfile(id);
      final records = await _workshopStorage.loadServiceRecords(id);
      for (final r in records) {
        items.add(
            AdminServiceRecordItem(record: r, workshopName: profile.shopName));
      }
    }
    items.sort((a, b) => b.record.servicedAt.compareTo(a.record.servicedAt));
    return items;
  }

  @override
  Future<List<AdminReviewItem>> loadAllReviews() async {
    final ids = await _workshopStorage.loadAllWorkshopIds();
    final items = <AdminReviewItem>[];
    for (final id in ids) {
      final profile = await _workshopStorage.loadWorkshopProfile(id);
      final reviews = await _workshopStorage.loadWorkshopReviews(id);
      for (final rev in reviews) {
        items.add(AdminReviewItem(review: rev, workshopName: profile.shopName));
      }
    }
    items.sort((a, b) => b.review.createdAt.compareTo(a.review.createdAt));
    return items;
  }

  @override
  Future<void> deleteReview({
    required String workshopId,
    required String reviewId,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.moderateReviews);
    await _workshopStorage.deleteWorkshopReview(
      workshopId: workshopId,
      reviewId: reviewId,
    );
    await _recordAudit(
      actor: actor,
      action: 'حذف تقييم ورشة',
      targetType: 'workshop_review',
      targetId: reviewId,
      details: 'ورشة: $workshopId',
    );
  }

  @override
  Future<PlatformSettings> loadPlatformSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_platformSettingsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return PlatformSettings.fromJson(decoded);
        }
      } catch (_) {}
    }
    return const PlatformSettings();
  }

  @override
  Future<void> savePlatformSettings({
    required PlatformSettings settings,
    required AdminAccount actor,
  }) async {
    _requirePermission(actor, AdminPermission.manageTeamAndSettings);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_platformSettingsKey, jsonEncode(settings.toJson()));
    await _recordAudit(
      actor: actor,
      action: 'تحديث إعدادات المنصة',
      targetType: 'platform_settings',
      targetId: 'global',
      details:
          'المدن: ${settings.supportedCities.length} | وضع الصيانة: ${settings.maintenanceMode ? 'مفعل' : 'متوقف'}',
    );
  }

  @override
  Future<List<AdminAuditLog>> loadAuditLogs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_auditLogsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(AdminAuditLog.fromJson)
            .toList();
      }
    } catch (_) {}
    return [];
  }

  @override
  Future<AdminOverviewStats> loadOverviewStats() async {
    final users = await loadUsers();
    final workshops = await loadWorkshops();
    final news = await _newsService.loadAllNews();
    final logs = await loadAuditLogs();

    int totalCustomers = 0;
    int totalWorkshopStaff = 0;
    int totalCars = 0;
    for (final u in users) {
      if (u.account.isCustomer) {
        totalCustomers++;
        totalCars += u.cars.length;
      } else {
        totalWorkshopStaff++;
      }
    }

    int certifiedWorkshops = 0;
    int activeSubs = 0;
    int expiringSubs = 0;
    int totalServices = 0;
    int totalReviews = 0;
    double ratingWeightedSum = 0;
    final cityDistribution = <String, int>{};

    for (final w in workshops) {
      if (w.profile.isCertified) certifiedWorkshops++;
      final city =
          w.profile.city.trim().isEmpty ? 'غير محدد' : w.profile.city.trim();
      cityDistribution[city] = (cityDistribution[city] ?? 0) + 1;
      totalServices += w.serviceCount;
      totalReviews += w.reviewsCount;
      ratingWeightedSum += w.averageRating * w.reviewsCount;

      final subStatus = w.subscription?.statusAt();
      if (subStatus == WorkshopSubscriptionStatus.active) {
        activeSubs++;
      } else if (subStatus == WorkshopSubscriptionStatus.expiringSoon) {
        activeSubs++;
        expiringSubs++;
      }
    }

    final records = await loadAllServiceRecords();
    final rewardsApplied = records
        .where((item) => item.record.appliedRewardLabel.trim().isNotEmpty)
        .length;

    return AdminOverviewStats(
      totalCustomers: totalCustomers,
      totalWorkshopStaff: totalWorkshopStaff,
      totalCars: totalCars,
      totalWorkshops: workshops.length,
      certifiedWorkshops: certifiedWorkshops,
      activeSubscriptions: activeSubs,
      expiringSubscriptions: expiringSubs,
      totalServiceRecords: totalServices,
      totalRewardsApplied: rewardsApplied,
      totalReviews: totalReviews,
      averageRating: totalReviews == 0 ? 0.0 : ratingWeightedSum / totalReviews,
      publishedNewsCount: news.where((n) => n.isPublished).length,
      totalNewsCount: news.length,
      cityWorkshopDistribution: cityDistribution,
      recentAuditLogs: logs.take(8).toList(),
    );
  }
}
