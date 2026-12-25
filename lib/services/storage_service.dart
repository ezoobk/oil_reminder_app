import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/feature_flags.dart';
import '../config/supabase_config.dart';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import 'car_outbox.dart';

class AuthResult {
  const AuthResult({this.account, this.error});

  final UserAccount? account;
  final String? error;

  bool get isSuccess => account != null && error == null;
}

class StorageService {
  static const String _legacyConfigKey = 'oil_reminder_config_v1';
  static const String _legacyCarsKey = 'oil_reminder_cars_v2';
  static const String _legacyUserProfileKey = 'oil_reminder_user_profile_v1';
  static const String _legacyCustomRemindersKey =
      'oil_reminder_custom_reminders_v1';

  static const String _accountsKey = 'oil_reminder_accounts_v1';
  static const String _activeAccountIdKey = 'oil_reminder_active_account_id_v1';

  static String _carsKeyFor(String accountId) =>
      'oil_reminder_cars_acc_$accountId';

  static String _remindersKeyFor(String accountId) =>
      'oil_reminder_reminders_acc_$accountId';

  Future<List<UserAccount>> loadAccounts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_accountsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map<String, dynamic>>()
              .map(UserAccount.fromJson)
              .where((a) => a.username.isNotEmpty)
              .toList();
          if (parsed.isNotEmpty) {
            return parsed;
          }
        }
      } catch (_) {
        // Fall through to initial demo account + legacy migration.
      }
    }

    // Pilot builds start with no accounts: no demo user, no sample data.
    if (!FeatureFlags.enableDemoShortcuts) return [];

    UserProfile? legacyProfile;
    final rawLegacyProfile = prefs.getString(_legacyUserProfileKey);
    if (rawLegacyProfile != null && rawLegacyProfile.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLegacyProfile);
        if (decoded is Map<String, dynamic>) {
          legacyProfile = UserProfile.fromJson(decoded);
        }
      } catch (_) {}
    }

    final demo = UserAccount.demo(legacyProfile: legacyProfile);
    await _saveAccountsList(prefs, [demo]);
    await _migrateLegacyDataToDemoIfNeeded(prefs);
    return [demo];
  }

  Future<void> _saveAccountsList(
    SharedPreferences prefs,
    List<UserAccount> accounts,
  ) async {
    final encoded = jsonEncode(accounts.map((a) => a.toJson()).toList());
    await prefs.setString(_accountsKey, encoded);
  }

  Future<void> _migrateLegacyDataToDemoIfNeeded(SharedPreferences prefs) async {
    const demoCarsKey = 'oil_reminder_cars_acc_${UserAccount.demoId}';
    if (!prefs.containsKey(demoCarsKey)) {
      final legacyCars = prefs.getString(_legacyCarsKey);
      if (legacyCars != null && legacyCars.isNotEmpty) {
        await prefs.setString(demoCarsKey, legacyCars);
      } else {
        final legacySingle = prefs.getString(_legacyConfigKey);
        if (legacySingle != null && legacySingle.isNotEmpty) {
          try {
            final decoded = jsonDecode(legacySingle);
            if (decoded is Map<String, dynamic>) {
              final migrated = [OilReminderConfig.fromJson(decoded)];
              await prefs.setString(
                demoCarsKey,
                jsonEncode(migrated.map((c) => c.toJson()).toList()),
              );
            }
          } catch (_) {}
        }
      }
    }

    const demoRemindersKey = 'oil_reminder_reminders_acc_${UserAccount.demoId}';
    if (!prefs.containsKey(demoRemindersKey)) {
      final legacyReminders = prefs.getString(_legacyCustomRemindersKey);
      if (legacyReminders != null && legacyReminders.isNotEmpty) {
        await prefs.setString(demoRemindersKey, legacyReminders);
      }
    }
  }

  Future<UserAccount?> loadActiveAccount() async {
    final accounts = await loadAccounts();
    final prefs = await SharedPreferences.getInstance();
    final activeId = prefs.getString(_activeAccountIdKey);
    if (activeId == null || activeId.isEmpty) return null;

    for (final account in accounts) {
      if (account.id == activeId) return account;
    }
    return null;
  }

  Future<void> setActiveAccountId(String? accountId) async {
    final prefs = await SharedPreferences.getInstance();
    if (accountId == null || accountId.isEmpty) {
      await prefs.remove(_activeAccountIdKey);
    } else {
      await prefs.setString(_activeAccountIdKey, accountId);
    }
  }

  Future<AuthResult> login({
    required String username,
    required String password,
    AccountRole? expectedRole,
  }) async {
    final normalized = UserAccount.normalizeUsername(username);
    if (normalized.isEmpty || password.isEmpty) {
      return const AuthResult(error: 'يرجى إدخال اسم المستخدم وكلمة المرور');
    }

    final accounts = await loadAccounts();
    for (final account in accounts) {
      if (account.username == normalized) {
        if (PasswordHasher.verify(
            password, account.salt, account.passwordHash)) {
          if (expectedRole != null && account.role != expectedRole) {
            return AuthResult(
              error: expectedRole == AccountRole.workshop
                  ? 'هذا حساب شخصي لصاحب سيارة، يرجى الدخول من بوابة أصحاب السيارات'
                  : 'هذا حساب خاص بالورش ومراكز الزيوت، يرجى الدخول من بوابة الورش',
            );
          }
          await setActiveAccountId(account.id);
          return AuthResult(account: account);
        }
        return const AuthResult(error: 'اسم المستخدم أو كلمة المرور غير صحيحة');
      }
    }
    return const AuthResult(error: 'اسم المستخدم أو كلمة المرور غير صحيحة');
  }

  Future<AuthResult> loginWithDemo() async {
    final accounts = await loadAccounts();
    UserAccount? demo;
    for (final account in accounts) {
      if (account.id == UserAccount.demoId ||
          (account.isDemo && account.role == AccountRole.customer)) {
        demo = account;
        break;
      }
    }
    if (demo == null) {
      demo = UserAccount.demo();
      final prefs = await SharedPreferences.getInstance();
      await _saveAccountsList(prefs, [...accounts, demo]);
    }
    await setActiveAccountId(demo.id);
    return AuthResult(account: demo);
  }

  Future<AuthResult> loginWithDemoWorkshop() async {
    final accounts = await loadAccounts();
    UserAccount? demoWorkshop;
    for (final account in accounts) {
      if (account.id == UserAccount.demoWorkshopAccountId ||
          (account.isDemo && account.role == AccountRole.workshop)) {
        demoWorkshop = account;
        break;
      }
    }
    if (demoWorkshop == null) {
      demoWorkshop = UserAccount.demoWorkshop();
      final prefs = await SharedPreferences.getInstance();
      await _saveAccountsList(prefs, [...accounts, demoWorkshop]);
    }
    await setActiveAccountId(demoWorkshop.id);
    return AuthResult(account: demoWorkshop);
  }

  Future<AuthResult> registerAccount({
    required String username,
    required String displayName,
    required String password,
    String phoneNumber = '',
    String email = '',
    String city = '',
    AccountRole role = AccountRole.customer,
    String? workshopId,
    WorkshopStaffRole? staffRole,
    bool setAsActive = true,
  }) async {
    final normalized = UserAccount.normalizeUsername(username);
    if (normalized.length < 3 || normalized.contains(RegExp(r'\s'))) {
      return const AuthResult(
        error: 'اسم المستخدم يجب أن يكون 3 أحرف على الأقل وبدون مسافات',
      );
    }
    if (displayName.trim().isEmpty) {
      return const AuthResult(error: 'يرجى إدخال الاسم');
    }
    if (password.length < 4) {
      return const AuthResult(
        error: 'كلمة المرور يجب أن تكون 4 أحرف على الأقل',
      );
    }

    final accounts = await loadAccounts();
    if (accounts.any((a) => a.username == normalized)) {
      return const AuthResult(
        error: 'اسم المستخدم مستخدم بالفعل، اختر اسماً آخر',
      );
    }

    final now = DateTime.now();
    final salt = 'salt-${now.microsecondsSinceEpoch}-$normalized';
    final account = UserAccount(
      id: 'acc-${now.microsecondsSinceEpoch}',
      username: normalized,
      passwordHash: PasswordHasher.hash(password, salt),
      salt: salt,
      profile: UserProfile(
        displayName: displayName.trim(),
        phoneNumber: phoneNumber.trim(),
        email: email.trim(),
        city: city.trim(),
      ),
      role: role,
      workshopId: workshopId,
      staffRole: role == AccountRole.workshop
          ? (staffRole ?? WorkshopStaffRole.owner)
          : null,
      createdAt: now,
    );

    final prefs = await SharedPreferences.getInstance();
    await _saveAccountsList(prefs, [...accounts, account]);
    if (setAsActive) {
      await setActiveAccountId(account.id);
    }
    return AuthResult(account: account);
  }

  Future<void> deleteAccount(String accountId) async {
    final accounts = await loadAccounts();
    final next = accounts.where((a) => a.id != accountId).toList();
    final prefs = await SharedPreferences.getInstance();
    await _saveAccountsList(prefs, next);
  }

  /// After the account was deleted on the server: removes it and everything
  /// kept for it on this phone (cars, reminders, queued changes, and the
  /// workshop's data when [workshopId] is given).
  Future<void> purgeAccountData(String accountId, {String? workshopId}) async {
    await deleteAccount(accountId);
    final prefs = await SharedPreferences.getInstance();
    final ids = [
      accountId,
      if (workshopId != null && workshopId.isNotEmpty) workshopId
    ];
    for (final key in prefs.getKeys().toList()) {
      if (ids.any(key.contains)) await prefs.remove(key);
    }
    if (prefs.getString(_activeAccountIdKey) == accountId) {
      await setActiveAccountId(null);
    }
  }

  Future<void> updateAccount(UserAccount updated) async {
    final accounts = await loadAccounts();
    final next = [
      for (final item in accounts) item.id == updated.id ? updated : item,
    ];
    final prefs = await SharedPreferences.getInstance();
    await _saveAccountsList(prefs, next);
  }

  /// Adds [account], or replaces the stored account with the same id.
  Future<void> upsertAccount(UserAccount account) async {
    final accounts = await loadAccounts();
    final exists = accounts.any((a) => a.id == account.id);
    final next = exists
        ? [for (final item in accounts) item.id == account.id ? account : item]
        : [...accounts, account];
    final prefs = await SharedPreferences.getInstance();
    await _saveAccountsList(prefs, next);
  }

  /// Clears the active account locally and ends the Supabase session, if any.
  Future<void> logout() async {
    final client = SupabaseConfig.clientOrNull;
    if (client != null) {
      try {
        await client.auth.signOut();
      } catch (e) {
        debugPrint('StorageService.logout: remote sign-out failed: $e');
      }
    }
    await setActiveAccountId(null);
  }

  Future<String> _resolveAccountId(String? accountId) async {
    if (accountId != null && accountId.isNotEmpty) return accountId;
    final active = await loadActiveAccount();
    return active?.id ?? UserAccount.demoId;
  }

  Future<List<OilReminderConfig>> loadCars({String? accountId}) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final prefs = await SharedPreferences.getInstance();
    final key = _carsKeyFor(resolvedAccountId);
    final rawCars = prefs.getString(key);

    if (rawCars != null && rawCars.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCars);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(OilReminderConfig.fromJson)
              .toList();
        }
      } catch (_) {
        // Fall through to default initialization if stored JSON is malformed.
      }
    }

    if (FeatureFlags.enableDemoShortcuts &&
        resolvedAccountId == UserAccount.demoId) {
      final initial = OilReminderConfig.defaultSamples();
      await saveCars(initial, accountId: resolvedAccountId);
      return initial;
    }

    return [];
  }

  /// Saves [cars] on the device and queues the changes for the server.
  /// Deletions must be named in [deletedCarIds] and [deletedEntryIds].
  Future<void> saveCars(
    List<OilReminderConfig> cars, {
    String? accountId,
    Set<String> deletedCarIds = const {},
    Set<String> deletedEntryIds = const {},
  }) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final prefs = await SharedPreferences.getInstance();
    await CarOutbox.synchronized(() async {
      // Server accounts have UUID ids; local-only accounts are never synced.
      if (CarOutbox.isServerId(resolvedAccountId)) {
        await CarOutbox.recordChanges(
          prefs,
          accountId: resolvedAccountId,
          before: readCars(prefs, resolvedAccountId),
          after: cars,
          deletedCarIds: deletedCarIds,
          deletedEntryIds: deletedEntryIds,
        );
      }
      await writeCars(prefs, resolvedAccountId, cars);
    });
  }

  /// Stored cars as they are, with no demo seeding.
  List<OilReminderConfig> readCars(SharedPreferences prefs, String accountId) {
    final raw = prefs.getString(_carsKeyFor(accountId));
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map<String, dynamic>>()
            .map(OilReminderConfig.fromJson)
            .toList();
      }
    } catch (_) {
      // Malformed JSON is treated as no cars.
    }
    return [];
  }

  /// Writes cars without queueing them for the server (used by the sync merge).
  Future<void> writeCars(
    SharedPreferences prefs,
    String accountId,
    List<OilReminderConfig> cars,
  ) =>
      prefs.setString(
        _carsKeyFor(accountId),
        jsonEncode(cars.map((car) => car.toJson()).toList()),
      );

  Future<UserProfile> loadUserProfile({String? accountId}) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final accounts = await loadAccounts();
    for (final account in accounts) {
      if (account.id == resolvedAccountId) return account.profile;
    }
    return UserProfile.initial();
  }

  Future<void> saveUserProfile(
    UserProfile profile, {
    String? accountId,
  }) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final accounts = await loadAccounts();
    final updated = [
      for (final account in accounts)
        if (account.id == resolvedAccountId)
          account.copyWith(profile: profile)
        else
          account,
    ];
    final prefs = await SharedPreferences.getInstance();
    await _saveAccountsList(prefs, updated);
  }

  Future<List<CustomReminder>> loadCustomReminders({
    List<OilReminderConfig>? cars,
    String? accountId,
  }) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final prefs = await SharedPreferences.getInstance();
    final key = _remindersKeyFor(resolvedAccountId);
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(CustomReminder.fromJson)
              .toList();
        }
      } catch (_) {
        // Fall through to default initialization if stored JSON is malformed.
      }
    }

    if (FeatureFlags.enableDemoShortcuts &&
        resolvedAccountId == UserAccount.demoId) {
      final resolvedCars = cars ?? await loadCars(accountId: resolvedAccountId);
      final initial = CustomReminder.defaultSamples(cars: resolvedCars);
      await saveCustomReminders(initial, accountId: resolvedAccountId);
      return initial;
    }

    return [];
  }

  Future<void> saveCustomReminders(
    List<CustomReminder> reminders, {
    String? accountId,
  }) async {
    final resolvedAccountId = await _resolveAccountId(accountId);
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(reminders.map((r) => r.toJson()).toList());
    await prefs.setString(_remindersKeyFor(resolvedAccountId), encoded);
  }
}
