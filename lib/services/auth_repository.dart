import '../features/fleet/services/fleet_profile_store.dart';
import '../features/workshop/models/workshop_models.dart';
import '../features/workshop/services/workshop_storage_service.dart';
import '../models/user_settings.dart';
import 'analytics_service.dart';
import 'remote_auth_service.dart';
import 'storage_service.dart';

/// Single entry point for login, registration and logout.
///
/// With Supabase configured, accounts live on the server and a local mirror
/// (same id as the Supabase user) keeps the existing screens working while
/// cars and workshop data are still stored on the device. Without Supabase
/// (developer builds with no --dart-define), it falls back to local accounts.
class AuthRepository {
  AuthRepository({
    StorageService? storage,
    WorkshopStorageService? workshopStorage,
    RemoteAuthService? remote,
  })  : _storage = storage ?? StorageService(),
        _remote = remote ?? RemoteAuthService.instance,
        _workshopStorage =
            workshopStorage ?? WorkshopStorageService(storage: storage);

  final StorageService _storage;
  final WorkshopStorageService _workshopStorage;
  final RemoteAuthService _remote;

  bool get isRemote => _remote.isEnabled;

  Future<AuthResult> login({
    required String username,
    required String password,
    AccountRole? expectedRole,
  }) async {
    if (!isRemote) {
      return _storage.login(
        username: username,
        password: password,
        expectedRole: expectedRole,
      );
    }

    final result = await _remote.signIn(username: username, password: password);
    if (!result.isSuccess) return AuthResult(error: result.error);
    final profile = result.profile!;

    if (expectedRole != null && profile.role != expectedRole) {
      await _remote.signOut();
      return AuthResult(error: profile.role.wrongPortalMessage);
    }

    final account = await _ensureLocalMirror(profile);
    await _storage.setActiveAccountId(account.id);
    return AuthResult(account: account);
  }

  Future<AuthResult> registerCustomer({
    required String username,
    required String displayName,
    required String password,
    String phoneNumber = '',
    String city = '',
  }) async {
    if (!isRemote) {
      return _storage.registerAccount(
        username: username,
        displayName: displayName,
        password: password,
        phoneNumber: phoneNumber,
        city: city,
      );
    }

    final result = await _remote.signUp(
      username: username,
      password: password,
      displayName: displayName,
      role: AccountRole.customer,
      phone: phoneNumber,
      city: city,
    );
    if (!result.isSuccess) return AuthResult(error: result.error);

    final account = await _ensureLocalMirror(result.profile!);
    await _storage.setActiveAccountId(account.id);
    AnalyticsService.instance.trackUserSignedUp(userId: account.id, city: city);
    return AuthResult(account: account);
  }

  /// A rental office or company; the manager adds every vehicle.
  Future<AuthResult> registerFleet({
    required String companyName,
    required String managerName,
    required String username,
    required String password,
    String phoneNumber = '',
    String city = '',
  }) async {
    if (companyName.trim().isEmpty) {
      return const AuthResult(error: 'يرجى إدخال اسم الشركة أو المكتب');
    }
    if (!isRemote) {
      final result = await _storage.registerAccount(
        username: username,
        displayName: managerName,
        password: password,
        phoneNumber: phoneNumber,
        city: city,
        role: AccountRole.fleet,
      );
      if (result.account case final account?) {
        await FleetProfileStore.save(
          account.id,
          FleetProfile(companyName: companyName.trim(), city: city.trim()),
        );
      }
      return result;
    }

    final result = await _remote.signUp(
      username: username,
      password: password,
      displayName: managerName.trim().isNotEmpty ? managerName : companyName,
      role: AccountRole.fleet,
      phone: phoneNumber,
      city: city,
      shopName: companyName,
    );
    if (!result.isSuccess) return AuthResult(error: result.error);

    final account = await _ensureLocalMirror(result.profile!);
    await _storage.setActiveAccountId(account.id);
    AnalyticsService.instance.trackUserSignedUp(userId: account.id, city: city);
    return AuthResult(account: account);
  }

  Future<AuthResult> registerWorkshop({
    required String shopName,
    required String ownerName,
    required String username,
    required String password,
    String phoneNumber = '',
    String city = '',
    String address = '',
    String googleMapsUrl = '',
  }) async {
    if (shopName.trim().isEmpty) {
      return const AuthResult(error: 'يرجى إدخال اسم الورشة أو محل الزيوت');
    }
    if (!isRemote) {
      return _workshopStorage.registerWorkshopOwner(
        shopName: shopName,
        ownerName: ownerName,
        username: username,
        password: password,
        phoneNumber: phoneNumber,
        city: city,
        address: address,
        googleMapsUrl: googleMapsUrl,
      );
    }

    final result = await _remote.signUp(
      username: username,
      password: password,
      displayName: ownerName.trim().isNotEmpty ? ownerName : shopName,
      role: AccountRole.workshop,
      phone: phoneNumber,
      city: city,
      shopName: shopName,
      address: address,
      mapsUrl: googleMapsUrl,
    );
    if (!result.isSuccess) return AuthResult(error: result.error);

    final account =
        await _ensureLocalMirror(result.profile!, seedLoyalty: true);
    await _storage.setActiveAccountId(account.id);
    AnalyticsService.instance.trackUserSignedUp(userId: account.id, city: city);
    return AuthResult(account: account);
  }

  /// Signs out of Supabase (when configured) and clears the local session.
  Future<void> logout() => _storage.logout();

  Future<UserAccount> _ensureLocalMirror(
    RemoteProfile profile, {
    bool seedLoyalty = false,
  }) async {
    final accounts = await _storage.loadAccounts();
    UserAccount? existing;
    for (final account in accounts) {
      if (account.id == profile.id) {
        existing = account;
        break;
      }
    }

    final base = existing?.profile ?? UserProfile.initial();
    final mirrored = UserProfile(
      displayName: profile.displayName,
      phoneNumber: profile.phone,
      email: base.email,
      city: profile.city,
      notificationsEnabled: base.notificationsEnabled,
      defaultReminderHour: base.defaultReminderHour,
      defaultReminderMinute: base.defaultReminderMinute,
      themePreference: base.themePreference,
    );

    final account = UserAccount(
      id: profile.id,
      username: profile.username,
      passwordHash: '',
      salt: '',
      profile: mirrored,
      role: profile.role,
      workshopId: profile.workshopId,
      staffRole:
          profile.role == AccountRole.workshop ? WorkshopStaffRole.owner : null,
      createdAt: existing?.createdAt ?? DateTime.now(),
    );
    await _storage.upsertAccount(account);

    if (profile.role == AccountRole.workshop && profile.workshopId != null) {
      await _ensureLocalWorkshop(profile, seedLoyalty: seedLoyalty);
    }
    if (profile.role == AccountRole.fleet) {
      await FleetProfileStore.save(
        profile.id,
        FleetProfile(
          companyName: profile.fleetName,
          city: profile.city,
          isActive: profile.fleetActive,
        ),
      );
    }
    return account;
  }

  Future<void> _ensureLocalWorkshop(
    RemoteProfile profile, {
    required bool seedLoyalty,
  }) async {
    final workshopId = profile.workshopId!;
    final local = await _workshopStorage.loadWorkshopProfile(workshopId);
    final isPlaceholder = local.ownerName.isEmpty && local.phoneNumber.isEmpty;
    if (isPlaceholder) {
      await _workshopStorage.saveWorkshopProfile(
        WorkshopProfile(
          id: workshopId,
          shopName:
              profile.shopName.isNotEmpty ? profile.shopName : local.shopName,
          ownerName: profile.displayName,
          phoneNumber: profile.phone,
          city: profile.city,
          address: profile.workshopAddress,
          googleMapsUrl: profile.workshopMapsUrl,
          loyaltyTrackingScope: LoyaltyTrackingScope.perCar,
          createdAt: DateTime.now(),
        ),
      );
    }

    if (seedLoyalty) {
      final rules = await _workshopStorage.loadLoyaltyRules(workshopId);
      if (rules.isEmpty) {
        final now = DateTime.now();
        await _workshopStorage.saveLoyaltyRules(workshopId, [
          LoyaltyRule(
            id: 'rule-${now.microsecondsSinceEpoch}',
            workshopId: workshopId,
            title: 'خصم التغييرة الخامسة',
            requiredVisits: 5,
            isRecurring: true,
            rewardType: LoyaltyRewardType.percentageDiscount,
            discountValue: 10,
            isActive: true,
            createdAt: now,
          ),
        ]);
      }
    }
  }
}
