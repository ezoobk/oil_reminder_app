import 'package:flutter/material.dart';
import 'oil_reminder_config.dart';
import '../config/feature_flags.dart';

enum AppThemePreference {
  system,
  light,
  dark;

  ThemeMode get themeMode => switch (this) {
        AppThemePreference.system => ThemeMode.system,
        AppThemePreference.light => ThemeMode.light,
        AppThemePreference.dark => ThemeMode.dark,
      };

  String get arabicLabel => switch (this) {
        AppThemePreference.system => 'تلقائي',
        AppThemePreference.light => 'فاتح',
        AppThemePreference.dark => 'داكن',
      };

  static AppThemePreference fromName(String? value) {
    return AppThemePreference.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AppThemePreference.system,
    );
  }
}

class UserProfile {
  const UserProfile({
    this.displayName = 'مستخدم التطبيق',
    this.phoneNumber = '',
    this.email = '',
    this.city = '',
    this.notificationsEnabled = true,
    this.defaultReminderHour = 9,
    this.defaultReminderMinute = 0,
    this.themePreference = AppThemePreference.system,
  });

  final String displayName;
  final String phoneNumber;
  final String email;
  final String city;
  final bool notificationsEnabled;
  final int defaultReminderHour;
  final int defaultReminderMinute;
  final AppThemePreference themePreference;

  factory UserProfile.initial() => const UserProfile();

  String get avatarInitial {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) return 'م';
    return trimmed.characters.first.toUpperCase();
  }

  UserProfile copyWith({
    String? displayName,
    String? phoneNumber,
    String? email,
    String? city,
    bool? notificationsEnabled,
    int? defaultReminderHour,
    int? defaultReminderMinute,
    AppThemePreference? themePreference,
  }) {
    return UserProfile(
      displayName: displayName ?? this.displayName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      email: email ?? this.email,
      city: city ?? this.city,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      defaultReminderHour: defaultReminderHour ?? this.defaultReminderHour,
      defaultReminderMinute:
          defaultReminderMinute ?? this.defaultReminderMinute,
      themePreference: themePreference ?? this.themePreference,
    );
  }

  Map<String, dynamic> toJson() => {
        'displayName': displayName,
        'phoneNumber': phoneNumber,
        'email': email,
        'city': city,
        'notificationsEnabled': notificationsEnabled,
        'defaultReminderHour': defaultReminderHour,
        'defaultReminderMinute': defaultReminderMinute,
        'themePreference': themePreference.name,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    final rawName = ((json['displayName'] as String?) ?? '').trim();
    return UserProfile(
      displayName: rawName.isNotEmpty ? rawName : 'مستخدم التطبيق',
      phoneNumber: ((json['phoneNumber'] as String?) ?? '').trim(),
      email: ((json['email'] as String?) ?? '').trim(),
      city: ((json['city'] as String?) ?? '').trim(),
      notificationsEnabled: (json['notificationsEnabled'] as bool?) ?? true,
      defaultReminderHour:
          ((json['defaultReminderHour'] as num?)?.toInt() ?? 9).clamp(0, 23),
      defaultReminderMinute:
          ((json['defaultReminderMinute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      themePreference:
          AppThemePreference.fromName(json['themePreference'] as String?),
    );
  }
}

class PasswordHasher {
  static int _imul32(int a, int b) {
    final aLo = a & 0xFFFF;
    final aHi = (a >>> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final bHi = (b >>> 16) & 0xFFFF;
    final lo = aLo * bLo;
    final mid = ((aHi * bLo) + (aLo * bHi)) & 0xFFFF;
    return (lo + (mid << 16)) & 0xFFFFFFFF;
  }

  static String hash(String password, String salt) {
    final input = '$salt:$password';
    final lanes = <int>[0x811C9DC5, 0x9E3779B9, 0x85EBCA6B, 0xC2B2AE35];
    for (int round = 0; round < 6; round++) {
      for (final unit in input.codeUnits) {
        for (int i = 0; i < lanes.length; i++) {
          lanes[i] = _imul32(
            lanes[i] ^ (unit + round * 17 + i * 31),
            0x01000193,
          );
          lanes[i] = ((lanes[i] << 5) | (lanes[i] >>> 27)) & 0xFFFFFFFF;
        }
      }
    }
    return lanes.map((v) => v.toRadixString(16).padLeft(8, '0')).join();
  }

  static bool verify(String password, String salt, String expectedHash) {
    return hash(password, salt) == expectedHash;
  }
}

enum AccountRole {
  customer,
  workshop,

  /// A rental office or company: the manager enters every vehicle's data.
  fleet;

  String get arabicLabel => switch (this) {
        AccountRole.customer => 'صاحب سيارة',
        AccountRole.workshop => 'ورشة / محل زيوت',
        AccountRole.fleet => 'أسطول / مكتب تأجير',
      };

  /// Said when this account signs in from another portal.
  String get wrongPortalMessage => switch (this) {
        AccountRole.customer =>
          'هذا حساب شخصي لصاحب سيارة، يرجى الدخول من بوابة أصحاب السيارات',
        AccountRole.workshop =>
          'هذا حساب خاص بالورش ومراكز الزيوت، يرجى الدخول من بوابة الورش',
        AccountRole.fleet => 'هذا حساب أسطول، يرجى الدخول من بوابة الأساطيل',
      };

  static AccountRole fromName(String? value) {
    return AccountRole.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AccountRole.customer,
    );
  }
}

enum WorkshopStaffRole {
  owner,
  staff;

  String get arabicLabel => switch (this) {
        WorkshopStaffRole.owner => 'مسؤول / مدير',
        WorkshopStaffRole.staff => 'موظف',
      };

  static WorkshopStaffRole fromName(String? value) {
    return WorkshopStaffRole.values.firstWhere(
      (e) => e.name == value,
      orElse: () => WorkshopStaffRole.staff,
    );
  }
}

class UserAccount {
  const UserAccount({
    required this.id,
    required this.username,
    required this.passwordHash,
    required this.salt,
    required this.profile,
    this.role = AccountRole.customer,
    this.workshopId,
    this.staffRole,
    this.isDemo = false,
    required this.createdAt,
  });

  static const String demoId = 'acc-demo';
  static const String demoUsername = 'demo';

  /// Demo passwords exist only in a demo/test build (ADDAD_DEMO); in a
  /// release build the compiler drops the literal and demo login is impossible.
  static const String demoPassword =
      FeatureFlags.enableDemoShortcuts ? 'demo' : '';
  static const String _demoSalt = 'oil-reminder-demo-salt-v1';

  static const String demoWorkshopAccountId = 'acc-workshop-demo';
  static const String demoWorkshopUsername = 'workshop_demo';
  static const String demoWorkshopPassword =
      FeatureFlags.enableDemoShortcuts ? 'demo' : '';
  static const String demoWorkshopId = 'ws-demo-1';
  static const String _demoWorkshopSalt = 'oil-reminder-workshop-demo-salt-v1';

  final String id;
  final String username;
  final String passwordHash;
  final String salt;
  final UserProfile profile;
  final AccountRole role;
  final String? workshopId;
  final WorkshopStaffRole? staffRole;
  final bool isDemo;
  final DateTime createdAt;

  bool get isWorkshop => role == AccountRole.workshop;
  bool get isCustomer => role == AccountRole.customer;
  bool get isFleet => role == AccountRole.fleet;
  bool get isWorkshopOwner =>
      isWorkshop && staffRole == WorkshopStaffRole.owner;

  static String normalizeUsername(String raw) => raw.trim().toLowerCase();

  factory UserAccount.demo({UserProfile? legacyProfile, DateTime? now}) {
    final profile = (legacyProfile ??
        const UserProfile(
          displayName: 'حساب تجريبي',
          city: 'الرياض',
        ));
    return UserAccount(
      id: demoId,
      username: demoUsername,
      passwordHash: PasswordHasher.hash(demoPassword, _demoSalt),
      salt: _demoSalt,
      profile: profile,
      role: AccountRole.customer,
      isDemo: true,
      createdAt: now ?? DateTime.now(),
    );
  }

  factory UserAccount.demoWorkshop({DateTime? now}) {
    return UserAccount(
      id: demoWorkshopAccountId,
      username: demoWorkshopUsername,
      passwordHash: PasswordHasher.hash(
        demoWorkshopPassword,
        _demoWorkshopSalt,
      ),
      salt: _demoWorkshopSalt,
      profile: const UserProfile(
        displayName: 'أحمد العلي (مدير الورشة)',
        phoneNumber: '0912345678',
        city: 'طرابلس',
      ),
      role: AccountRole.workshop,
      workshopId: demoWorkshopId,
      staffRole: WorkshopStaffRole.owner,
      isDemo: true,
      createdAt: now ?? DateTime.now(),
    );
  }

  UserAccount copyWith({
    String? id,
    String? username,
    String? passwordHash,
    String? salt,
    UserProfile? profile,
    AccountRole? role,
    String? workshopId,
    WorkshopStaffRole? staffRole,
    bool? isDemo,
    DateTime? createdAt,
  }) {
    return UserAccount(
      id: id ?? this.id,
      username: username ?? this.username,
      passwordHash: passwordHash ?? this.passwordHash,
      salt: salt ?? this.salt,
      profile: profile ?? this.profile,
      role: role ?? this.role,
      workshopId: workshopId ?? this.workshopId,
      staffRole: staffRole ?? this.staffRole,
      isDemo: isDemo ?? this.isDemo,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'passwordHash': passwordHash,
        'salt': salt,
        'profile': profile.toJson(),
        'role': role.name,
        if (workshopId != null) 'workshopId': workshopId,
        if (staffRole != null) 'staffRole': staffRole!.name,
        'isDemo': isDemo,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawProfile = json['profile'];
    final profile = rawProfile is Map<String, dynamic>
        ? UserProfile.fromJson(rawProfile)
        : UserProfile.initial();
    final role = AccountRole.fromName(json['role'] as String?);
    final rawWorkshopId = (json['workshopId'] as String?)?.trim();
    final rawStaffRole = json['staffRole'] as String?;
    return UserAccount(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'acc-${now.microsecondsSinceEpoch}',
      username: normalizeUsername((json['username'] as String?) ?? ''),
      passwordHash: (json['passwordHash'] as String?) ?? '',
      salt: (json['salt'] as String?) ?? '',
      profile: profile,
      role: role,
      workshopId: (rawWorkshopId != null && rawWorkshopId.isNotEmpty)
          ? rawWorkshopId
          : null,
      staffRole: role == AccountRole.workshop
          ? WorkshopStaffRole.fromName(rawStaffRole)
          : null,
      isDemo: (json['isDemo'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '')?.toLocal() ??
              now,
    );
  }
}

enum CustomReminderTrigger {
  mileage,
  date,
  both;

  String get arabicLabel => switch (this) {
        CustomReminderTrigger.mileage => 'قراءة العداد',
        CustomReminderTrigger.date => 'التاريخ',
        CustomReminderTrigger.both => 'العداد والتاريخ',
      };

  static CustomReminderTrigger fromName(String? value) {
    return CustomReminderTrigger.values.firstWhere(
      (e) => e.name == value,
      orElse: () => CustomReminderTrigger.both,
    );
  }
}

class CustomReminder {
  const CustomReminder({
    required this.id,
    required this.title,
    this.notes = '',
    required this.trigger,
    this.carId,
    this.targetKm,
    this.earlyWarningKm = 500,
    this.targetDate,
    this.earlyWarningDays = 7,
    this.reminderHour = 9,
    this.reminderMinute = 0,
    this.isEnabled = true,
    this.isCompleted = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String notes;
  final CustomReminderTrigger trigger;
  final String? carId;
  final int? targetKm;
  final int earlyWarningKm;
  final DateTime? targetDate;
  final int earlyWarningDays;
  final int reminderHour;
  final int reminderMinute;
  final bool isEnabled;
  final bool isCompleted;
  final DateTime createdAt;

  static const List<String> presetTitles = [
    'تغيير الفحمات',
    'تدوير الإطارات',
    'تغيير زيت القير',
    'تغيير البواجي',
    'فحص البطارية',
    'تجديد الرخصة',
  ];

  /// Default pre-populated custom reminders for first launch.
  static List<CustomReminder> defaultSamples({
    List<OilReminderConfig> cars = const [],
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final firstCar = cars.isNotEmpty ? cars.first : null;
    final secondCar = cars.length > 1 ? cars[1] : null;

    final totalMonths = (today.year * 12 + (today.month - 1)) + 3;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final lastDay = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDate = DateTime(
      targetYear,
      targetMonth,
      today.day > lastDay ? lastDay : today.day,
    );

    return [
      CustomReminder(
        id: 'rem-default-1',
        title: 'تغيير البواجي',
        notes: 'فحص وتغيير شمعات الاحتراق عند صيانة الـ 105 آلاف',
        trigger: firstCar != null
            ? CustomReminderTrigger.both
            : CustomReminderTrigger.date,
        carId: firstCar?.id,
        targetKm: firstCar != null ? firstCar.currentKm + 5000 : null,
        earlyWarningKm: 500,
        targetDate: targetDate,
        earlyWarningDays: 7,
        reminderHour: 9,
        reminderMinute: 0,
        isEnabled: true,
        isCompleted: false,
        createdAt: today,
      ),
      if (secondCar != null)
        CustomReminder(
          id: 'rem-default-2',
          title: 'تدوير الإطارات',
          notes: 'تبديل مواقع الإطارات وموازنتها',
          trigger: CustomReminderTrigger.mileage,
          carId: secondCar.id,
          targetKm: secondCar.currentKm + 350,
          earlyWarningKm: 500,
          reminderHour: 9,
          reminderMinute: 0,
          isEnabled: true,
          isCompleted: false,
          createdAt: today,
        ),
    ];
  }

  bool get usesMileage =>
      trigger == CustomReminderTrigger.mileage ||
      trigger == CustomReminderTrigger.both;

  bool get usesDate =>
      trigger == CustomReminderTrigger.date ||
      trigger == CustomReminderTrigger.both;

  CustomReminder copyWith({
    String? id,
    String? title,
    String? notes,
    CustomReminderTrigger? trigger,
    String? carId,
    bool clearCarId = false,
    int? targetKm,
    bool clearTargetKm = false,
    int? earlyWarningKm,
    DateTime? targetDate,
    bool clearTargetDate = false,
    int? earlyWarningDays,
    int? reminderHour,
    int? reminderMinute,
    bool? isEnabled,
    bool? isCompleted,
    DateTime? createdAt,
  }) {
    return CustomReminder(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      trigger: trigger ?? this.trigger,
      carId: clearCarId ? null : (carId ?? this.carId),
      targetKm: clearTargetKm ? null : (targetKm ?? this.targetKm),
      earlyWarningKm: earlyWarningKm ?? this.earlyWarningKm,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      earlyWarningDays: earlyWarningDays ?? this.earlyWarningDays,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      isEnabled: isEnabled ?? this.isEnabled,
      isCompleted: isCompleted ?? this.isCompleted,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'notes': notes,
        'trigger': trigger.name,
        'carId': carId,
        'targetKm': targetKm,
        'earlyWarningKm': earlyWarningKm,
        'targetDate': targetDate?.toUtc().toIso8601String(),
        'earlyWarningDays': earlyWarningDays,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'isEnabled': isEnabled,
        'isCompleted': isCompleted,
        'createdAt': createdAt.toUtc().toIso8601String(),
      };

  factory CustomReminder.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawCarId = (json['carId'] as String?)?.trim();
    return CustomReminder(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'rem-${now.microsecondsSinceEpoch}',
      title: ((json['title'] as String?) ?? '').trim(),
      notes: ((json['notes'] as String?) ?? '').trim(),
      trigger: CustomReminderTrigger.fromName(json['trigger'] as String?),
      carId: (rawCarId != null && rawCarId.isNotEmpty) ? rawCarId : null,
      targetKm: (json['targetKm'] as num?)?.toInt(),
      earlyWarningKm:
          ((json['earlyWarningKm'] as num?)?.toInt() ?? 500).clamp(0, 10000),
      targetDate:
          DateTime.tryParse((json['targetDate'] as String?) ?? '')?.toLocal(),
      earlyWarningDays:
          ((json['earlyWarningDays'] as num?)?.toInt() ?? 7).clamp(0, 90),
      reminderHour: ((json['reminderHour'] as num?)?.toInt() ?? 9).clamp(0, 23),
      reminderMinute:
          ((json['reminderMinute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      isEnabled: (json['isEnabled'] as bool?) ?? true,
      isCompleted: (json['isCompleted'] as bool?) ?? false,
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '')?.toLocal() ??
              now,
    );
  }
}
