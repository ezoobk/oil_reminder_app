import 'dart:math';

import '../../../config/feature_flags.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../models/user_settings.dart';
import '../../workshop/models/workshop_models.dart';

enum AdminPermission {
  viewOverview,
  viewWorkshops,
  manageWorkshops,
  viewUsers,
  suspendUsers,
  deleteUsers,
  viewSubscriptions,
  manageWorkshopSubscriptions,
  manageSubscriptionPlans,
  viewNews,
  manageNews,
  viewOperations,
  moderateReviews,
  manageTeamAndSettings,
  viewAuditLog,
}

enum AdminRole {
  superAdmin,
  moderator,
  support;

  String get arabicLabel => switch (this) {
        AdminRole.superAdmin => 'المسؤول الأعلى',
        AdminRole.moderator => 'مشرف عمليات ومحتوى',
        AdminRole.support => 'دعم فني',
      };

  String get description => switch (this) {
        AdminRole.superAdmin =>
          'صلاحيات كاملة لإدارة المنصة، الباقات، المشرفين، والإعدادات.',
        AdminRole.moderator =>
          'اعتماد الورش، تجميد الحسابات، تجديد الاشتراكات، وإدارة الأخبار والتقييمات.',
        AdminRole.support =>
          'عرض ومراجعة بيانات المستخدمين والورش والاشتراكات والعمليات فقط.',
      };

  Set<AdminPermission> get permissions => switch (this) {
        AdminRole.superAdmin => AdminPermission.values.toSet(),
        AdminRole.moderator => {
            AdminPermission.viewOverview,
            AdminPermission.viewWorkshops,
            AdminPermission.manageWorkshops,
            AdminPermission.viewUsers,
            AdminPermission.suspendUsers,
            AdminPermission.viewSubscriptions,
            AdminPermission.manageWorkshopSubscriptions,
            AdminPermission.viewNews,
            AdminPermission.manageNews,
            AdminPermission.viewOperations,
            AdminPermission.moderateReviews,
          },
        AdminRole.support => {
            AdminPermission.viewOverview,
            AdminPermission.viewWorkshops,
            AdminPermission.viewUsers,
            AdminPermission.viewSubscriptions,
            AdminPermission.viewNews,
            AdminPermission.viewOperations,
          },
      };

  bool hasPermission(AdminPermission permission) =>
      permissions.contains(permission);

  static AdminRole fromName(String? value) {
    return AdminRole.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AdminRole.support,
    );
  }
}

class AdminAccount {
  const AdminAccount({
    required this.id,
    required this.username,
    required this.displayName,
    required this.passwordHash,
    required this.salt,
    required this.role,
    this.isActive = true,
    required this.createdAt,
  });

  final String id;
  final String username;
  final String displayName;
  final String passwordHash;
  final String salt;
  final AdminRole role;
  final bool isActive;
  final DateTime createdAt;

  bool hasPermission(AdminPermission permission) =>
      isActive && role.hasPermission(permission);

  AdminAccount copyWith({
    String? id,
    String? username,
    String? displayName,
    String? passwordHash,
    String? salt,
    AdminRole? role,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return AdminAccount(
      id: id ?? this.id,
      username: username ?? this.username,
      displayName: displayName ?? this.displayName,
      passwordHash: passwordHash ?? this.passwordHash,
      salt: salt ?? this.salt,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'displayName': displayName,
        'passwordHash': passwordHash,
        'salt': salt,
        'role': role.name,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AdminAccount.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return AdminAccount(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'adm-${now.microsecondsSinceEpoch}',
      username:
          UserAccount.normalizeUsername((json['username'] as String?) ?? ''),
      displayName: ((json['displayName'] as String?) ?? '').trim(),
      passwordHash: ((json['passwordHash'] as String?) ?? '').trim(),
      salt: ((json['salt'] as String?) ?? '').trim(),
      role: AdminRole.fromName(json['role'] as String?),
      isActive: (json['isActive'] as bool?) ?? true,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }

  /// Demo admin passwords exist only in demo builds; elsewhere the local
  /// sample accounts get a random password nobody knows.
  static String _demoPassword(String demo) => FeatureFlags.enableDemoShortcuts
      ? demo
      : List.generate(4, (_) => Random.secure().nextInt(1 << 32)).join('-');

  static List<AdminAccount> defaultSamples({DateTime? now}) {
    final ref = now ?? DateTime.now();
    const superSalt = 'oil-admin-super-salt-v1';
    const modSalt = 'oil-admin-mod-salt-v1';
    const supSalt = 'oil-admin-sup-salt-v1';
    return [
      AdminAccount(
        id: 'admin-super-1',
        username: 'super_admin',
        displayName: 'المسؤول الأعلى',
        passwordHash: PasswordHasher.hash(_demoPassword('admin123'), superSalt),
        salt: superSalt,
        role: AdminRole.superAdmin,
        isActive: true,
        createdAt: ref.subtract(const Duration(days: 90)),
      ),
      AdminAccount(
        id: 'admin-mod-1',
        username: 'moderator',
        displayName: 'مشرف العمليات',
        passwordHash: PasswordHasher.hash(_demoPassword('mod123'), modSalt),
        salt: modSalt,
        role: AdminRole.moderator,
        isActive: true,
        createdAt: ref.subtract(const Duration(days: 30)),
      ),
      AdminAccount(
        id: 'admin-sup-1',
        username: 'support',
        displayName: 'فريق الدعم الفني',
        passwordHash: PasswordHasher.hash(_demoPassword('sup123'), supSalt),
        salt: supSalt,
        role: AdminRole.support,
        isActive: true,
        createdAt: ref.subtract(const Duration(days: 15)),
      ),
    ];
  }
}

class SubscriptionPlan {
  const SubscriptionPlan({
    required this.id,
    required this.name,
    this.description = '',
    required this.priceLyd,
    required this.durationDays,
    this.maxStaff = 3,
    this.featuredInDirectory = false,
    this.loyaltyEnabled = true,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String description;
  final double priceLyd;
  final int durationDays;
  final int maxStaff;
  final bool featuredInDirectory;
  final bool loyaltyEnabled;
  final bool isActive;

  SubscriptionPlan copyWith({
    String? id,
    String? name,
    String? description,
    double? priceLyd,
    int? durationDays,
    int? maxStaff,
    bool? featuredInDirectory,
    bool? loyaltyEnabled,
    bool? isActive,
  }) {
    return SubscriptionPlan(
      id: id ?? this.id,
      name: name ?? this.name,
      description: description ?? this.description,
      priceLyd: priceLyd ?? this.priceLyd,
      durationDays: durationDays ?? this.durationDays,
      maxStaff: maxStaff ?? this.maxStaff,
      featuredInDirectory: featuredInDirectory ?? this.featuredInDirectory,
      loyaltyEnabled: loyaltyEnabled ?? this.loyaltyEnabled,
      isActive: isActive ?? this.isActive,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'description': description,
        'priceLyd': priceLyd,
        'durationDays': durationDays,
        'maxStaff': maxStaff,
        'featuredInDirectory': featuredInDirectory,
        'loyaltyEnabled': loyaltyEnabled,
        'isActive': isActive,
      };

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) {
    return SubscriptionPlan(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'plan-${DateTime.now().microsecondsSinceEpoch}',
      name: ((json['name'] as String?) ?? '').trim(),
      description: ((json['description'] as String?) ?? '').trim(),
      priceLyd: (json['priceLyd'] as num?)?.toDouble() ?? 0,
      durationDays:
          ((json['durationDays'] as num?)?.toInt() ?? 30).clamp(1, 3650),
      maxStaff: ((json['maxStaff'] as num?)?.toInt() ?? 3).clamp(1, 500),
      featuredInDirectory: (json['featuredInDirectory'] as bool?) ?? false,
      loyaltyEnabled: (json['loyaltyEnabled'] as bool?) ?? true,
      isActive: (json['isActive'] as bool?) ?? true,
    );
  }

  static List<SubscriptionPlan> defaultPlans() => const [
        SubscriptionPlan(
          id: 'plan-trial',
          name: 'الباقة التجريبية',
          description: 'تأسيس حساب الورشة والظهور في الدليل لمدة شهر',
          priceLyd: 0,
          durationDays: 30,
          maxStaff: 2,
          featuredInDirectory: false,
          loyaltyEnabled: true,
        ),
        SubscriptionPlan(
          id: 'plan-pro-monthly',
          name: 'الباقة الاحترافية (شهري)',
          description:
              'ظهور مميز في الدليل، قواعد ولاء غير محدودة، حتى 5 موظفين',
          priceLyd: 95,
          durationDays: 30,
          maxStaff: 5,
          featuredInDirectory: true,
          loyaltyEnabled: true,
        ),
        SubscriptionPlan(
          id: 'plan-enterprise-yearly',
          name: 'باقة المراكز الكبرى (سنوي)',
          description: 'اشتراك سنوي متكامل للمراكز ذات الفروع والطاقم الكبير',
          priceLyd: 900,
          durationDays: 365,
          maxStaff: 20,
          featuredInDirectory: true,
          loyaltyEnabled: true,
        ),
      ];
}

enum WorkshopSubscriptionStatus {
  active,
  expiringSoon,
  expired,
  suspended;

  String get arabicLabel => switch (this) {
        WorkshopSubscriptionStatus.active => 'نشط',
        WorkshopSubscriptionStatus.expiringSoon => 'ينتهي قريباً',
        WorkshopSubscriptionStatus.expired => 'منتهي',
        WorkshopSubscriptionStatus.suspended => 'موقوف',
      };
}

class WorkshopSubscription {
  const WorkshopSubscription({
    required this.id,
    required this.workshopId,
    required this.planId,
    required this.planNameSnapshot,
    required this.pricePaidLyd,
    required this.startedAt,
    required this.expiresAt,
    this.isSuspended = false,
    this.notes = '',
    required this.updatedAt,
  });

  final String id;
  final String workshopId;
  final String planId;
  final String planNameSnapshot;
  final double pricePaidLyd;
  final DateTime startedAt;
  final DateTime expiresAt;
  final bool isSuspended;
  final String notes;
  final DateTime updatedAt;

  WorkshopSubscriptionStatus statusAt([DateTime? now]) {
    if (isSuspended) return WorkshopSubscriptionStatus.suspended;
    final ref = now ?? DateTime.now();
    if (!expiresAt.isAfter(ref)) return WorkshopSubscriptionStatus.expired;
    if (expiresAt.difference(ref).inDays <= 7) {
      return WorkshopSubscriptionStatus.expiringSoon;
    }
    return WorkshopSubscriptionStatus.active;
  }

  int daysRemaining([DateTime? now]) {
    final ref = now ?? DateTime.now();
    final diff = expiresAt.difference(ref).inDays;
    return diff < 0 ? 0 : diff;
  }

  WorkshopSubscription copyWith({
    String? id,
    String? workshopId,
    String? planId,
    String? planNameSnapshot,
    double? pricePaidLyd,
    DateTime? startedAt,
    DateTime? expiresAt,
    bool? isSuspended,
    String? notes,
    DateTime? updatedAt,
  }) {
    return WorkshopSubscription(
      id: id ?? this.id,
      workshopId: workshopId ?? this.workshopId,
      planId: planId ?? this.planId,
      planNameSnapshot: planNameSnapshot ?? this.planNameSnapshot,
      pricePaidLyd: pricePaidLyd ?? this.pricePaidLyd,
      startedAt: startedAt ?? this.startedAt,
      expiresAt: expiresAt ?? this.expiresAt,
      isSuspended: isSuspended ?? this.isSuspended,
      notes: notes ?? this.notes,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'workshopId': workshopId,
        'planId': planId,
        'planNameSnapshot': planNameSnapshot,
        'pricePaidLyd': pricePaidLyd,
        'startedAt': startedAt.toIso8601String(),
        'expiresAt': expiresAt.toIso8601String(),
        'isSuspended': isSuspended,
        'notes': notes,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory WorkshopSubscription.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return WorkshopSubscription(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'sub-${now.microsecondsSinceEpoch}',
      workshopId: ((json['workshopId'] as String?) ?? '').trim(),
      planId: ((json['planId'] as String?) ?? '').trim(),
      planNameSnapshot: ((json['planNameSnapshot'] as String?) ?? '').trim(),
      pricePaidLyd: (json['pricePaidLyd'] as num?)?.toDouble() ?? 0,
      startedAt: DateTime.tryParse((json['startedAt'] as String?) ?? '') ?? now,
      expiresAt: DateTime.tryParse((json['expiresAt'] as String?) ?? '') ??
          now.add(const Duration(days: 30)),
      isSuspended: (json['isSuspended'] as bool?) ?? false,
      notes: ((json['notes'] as String?) ?? '').trim(),
      updatedAt: DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? now,
    );
  }
}

class AdminAuditLog {
  const AdminAuditLog({
    required this.id,
    required this.adminId,
    required this.adminUsername,
    required this.adminRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String adminId;
  final String adminUsername;
  final AdminRole adminRole;
  final String action;
  final String targetType;
  final String targetId;
  final String details;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'adminId': adminId,
        'adminUsername': adminUsername,
        'adminRole': adminRole.name,
        'action': action,
        'targetType': targetType,
        'targetId': targetId,
        'details': details,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AdminAuditLog.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return AdminAuditLog(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'audit-${now.microsecondsSinceEpoch}',
      adminId: ((json['adminId'] as String?) ?? '').trim(),
      adminUsername: ((json['adminUsername'] as String?) ?? '').trim(),
      adminRole: AdminRole.fromName(json['adminRole'] as String?),
      action: ((json['action'] as String?) ?? '').trim(),
      targetType: ((json['targetType'] as String?) ?? '').trim(),
      targetId: ((json['targetId'] as String?) ?? '').trim(),
      details: ((json['details'] as String?) ?? '').trim(),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }
}

class PlatformSettings {
  const PlatformSettings({
    this.supportedCities = const [
      'طرابلس',
      'بنغازي',
      'مصراتة',
      'الزاوية',
      'سبها',
      'زليتن',
    ],
    this.announcementBanner = '',
    this.maintenanceMode = false,
    this.defaultIntervalKm = 5000,
    this.defaultIntervalMonths = 6,
  });

  final List<String> supportedCities;
  final String announcementBanner;
  final bool maintenanceMode;
  final int defaultIntervalKm;
  final int defaultIntervalMonths;

  PlatformSettings copyWith({
    List<String>? supportedCities,
    String? announcementBanner,
    bool? maintenanceMode,
    int? defaultIntervalKm,
    int? defaultIntervalMonths,
  }) {
    return PlatformSettings(
      supportedCities: supportedCities ?? this.supportedCities,
      announcementBanner: announcementBanner ?? this.announcementBanner,
      maintenanceMode: maintenanceMode ?? this.maintenanceMode,
      defaultIntervalKm: defaultIntervalKm ?? this.defaultIntervalKm,
      defaultIntervalMonths:
          defaultIntervalMonths ?? this.defaultIntervalMonths,
    );
  }

  Map<String, dynamic> toJson() => {
        'supportedCities': supportedCities,
        'announcementBanner': announcementBanner,
        'maintenanceMode': maintenanceMode,
        'defaultIntervalKm': defaultIntervalKm,
        'defaultIntervalMonths': defaultIntervalMonths,
      };

  factory PlatformSettings.fromJson(Map<String, dynamic> json) {
    final rawCities = json['supportedCities'];
    final cities = rawCities is List
        ? rawCities
            .whereType<String>()
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const PlatformSettings().supportedCities;
    return PlatformSettings(
      supportedCities:
          cities.isNotEmpty ? cities : const PlatformSettings().supportedCities,
      announcementBanner:
          ((json['announcementBanner'] as String?) ?? '').trim(),
      maintenanceMode: (json['maintenanceMode'] as bool?) ?? false,
      defaultIntervalKm: ((json['defaultIntervalKm'] as num?)?.toInt() ?? 5000)
          .clamp(1000, 50000),
      defaultIntervalMonths:
          ((json['defaultIntervalMonths'] as num?)?.toInt() ?? 6).clamp(1, 36),
    );
  }
}

class AdminWorkshopSummary {
  const AdminWorkshopSummary({
    required this.profile,
    required this.staffAccounts,
    required this.loyaltyRules,
    required this.serviceCount,
    required this.reviewsCount,
    required this.averageRating,
    this.subscription,
  });

  final WorkshopProfile profile;
  final List<UserAccount> staffAccounts;
  final List<LoyaltyRule> loyaltyRules;
  final int serviceCount;
  final int reviewsCount;
  final double averageRating;
  final WorkshopSubscription? subscription;
}

class AdminUserSummary {
  const AdminUserSummary({
    required this.account,
    required this.cars,
    required this.isSuspended,
  });

  final UserAccount account;
  final List<OilReminderConfig> cars;
  final bool isSuspended;
}

class AdminOverviewStats {
  const AdminOverviewStats({
    required this.totalCustomers,
    required this.totalWorkshopStaff,
    required this.totalCars,
    required this.totalWorkshops,
    required this.certifiedWorkshops,
    required this.activeSubscriptions,
    required this.expiringSubscriptions,
    required this.totalServiceRecords,
    required this.totalRewardsApplied,
    required this.totalReviews,
    required this.averageRating,
    required this.publishedNewsCount,
    required this.totalNewsCount,
    required this.cityWorkshopDistribution,
    required this.recentAuditLogs,
    this.pilotMetrics,
  });

  final int totalCustomers;
  final int totalWorkshopStaff;
  final int totalCars;
  final int totalWorkshops;
  final int certifiedWorkshops;
  final int activeSubscriptions;
  final int expiringSubscriptions;
  final int totalServiceRecords;
  final int totalRewardsApplied;
  final int totalReviews;
  final double averageRating;
  final int publishedNewsCount;
  final int totalNewsCount;
  final Map<String, int> cityWorkshopDistribution;
  final List<AdminAuditLog> recentAuditLogs;

  /// From the server's pilot_metrics(): the decision-gate numbers.
  final Map<String, dynamic>? pilotMetrics;
}

/// A fleet (rental office or company) as the admin panel lists it.
class AdminFleetSummary {
  const AdminFleetSummary({
    required this.id,
    required this.companyName,
    required this.username,
    required this.managerName,
    required this.phone,
    required this.city,
    required this.isActive,
    required this.createdAt,
    required this.vehicleCount,
    required this.spentThisMonth,
  });

  final String id;
  final String companyName;
  final String username;
  final String managerName;
  final String phone;
  final String city;
  final bool isActive;
  final DateTime createdAt;
  final int vehicleCount;
  final double spentThisMonth;

  factory AdminFleetSummary.fromRow(Map<String, dynamic> r) =>
      AdminFleetSummary(
        id: r['id'] as String,
        companyName: r['company_name'] as String? ?? '',
        username: r['username'] as String? ?? '',
        managerName: r['manager_name'] as String? ?? '',
        phone: r['phone'] as String? ?? '',
        city: r['city'] as String? ?? '',
        isActive: r['status'] != 'suspended',
        createdAt: DateTime.tryParse(r['created_at'] as String? ?? '') ??
            DateTime.now(),
        vehicleCount: (r['vehicle_count'] as num?)?.toInt() ?? 0,
        spentThisMonth: (r['spent_this_month'] as num?)?.toDouble() ?? 0,
      );
}
