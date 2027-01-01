import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/user_settings.dart';
import 'network_errors.dart';

/// Profile row as stored in Supabase (`profiles` + the owner's `workshops` row).
class RemoteProfile {
  const RemoteProfile({
    required this.id,
    required this.username,
    required this.displayName,
    required this.phone,
    required this.city,
    required this.role,
    this.workshopId,
    this.shopName = '',
    this.workshopAddress = '',
    this.workshopMapsUrl = '',
    this.workshopStatus = '',
    this.fleetName = '',
    this.fleetActive = true,
  });

  final String id;
  final String username;
  final String displayName;
  final String phone;
  final String city;
  final AccountRole role;
  final String? workshopId;
  final String shopName;
  final String workshopAddress;
  final String workshopMapsUrl;

  /// pending | active | suspended | rejected (empty for customers).
  final String workshopStatus;

  /// The company name of a fleet account.
  final String fleetName;

  /// False when the admin suspended the fleet.
  final bool fleetActive;
}

class RemoteAuthResult {
  const RemoteAuthResult({this.profile, this.error});

  final RemoteProfile? profile;
  final String? error;

  bool get isSuccess => profile != null && error == null;
}

/// Username + password login on top of Supabase Auth.
///
/// Supabase Auth needs an email, so each username is mapped to a technical
/// address `<username>@<emailDomain>` that the user never sees.
/// Requires "Confirm email" to be turned OFF in Supabase (Auth → Providers → Email).
class RemoteAuthService {
  RemoteAuthService._();

  static final RemoteAuthService instance = RemoteAuthService._();

  /// Change to a domain you own before public launch. It never receives mail.
  static const String emailDomain = 'users.addad.app';

  static final RegExp usernamePattern = RegExp(r'^[a-z0-9_.]{3,30}$');

  bool get isEnabled => SupabaseConfig.clientOrNull != null;

  SupabaseClient get _client => SupabaseConfig.clientOrNull!;

  String emailFor(String username) =>
      '${UserAccount.normalizeUsername(username)}@$emailDomain';

  /// Returns an Arabic error message, or null when the username is valid.
  String? validateUsername(String username) {
    final normalized = UserAccount.normalizeUsername(username);
    if (!usernamePattern.hasMatch(normalized)) {
      return 'اسم المستخدم من 3 إلى 30 حرفاً إنجليزياً أو رقماً أو _ أو . بدون مسافات';
    }
    return null;
  }

  bool get hasSession => isEnabled && _client.auth.currentSession != null;

  Future<RemoteAuthResult> signUp({
    required String username,
    required String password,
    required String displayName,
    required AccountRole role,
    String phone = '',
    String city = '',
    String shopName = '',
    String address = '',
    String mapsUrl = '',
  }) async {
    final usernameError = validateUsername(username);
    if (usernameError != null) return RemoteAuthResult(error: usernameError);
    if (password.length < 6) {
      return const RemoteAuthResult(
        error: 'كلمة المرور يجب أن تكون 6 أحرف على الأقل',
      );
    }

    try {
      final response = await _client.auth.signUp(
        email: emailFor(username),
        password: password,
        data: {
          'username': UserAccount.normalizeUsername(username),
          'display_name': displayName.trim(),
          'phone': phone.trim(),
          'city': city.trim(),
          'role': role.name,
          if (role == AccountRole.fleet) 'company_name': shopName.trim(),
          if (role == AccountRole.workshop) ...{
            'shop_name': shopName.trim(),
            'address': address.trim(),
            'maps_url': mapsUrl.trim(),
          },
        },
      );
      if (response.session == null) {
        return const RemoteAuthResult(
          error:
              'تم إنشاء الحساب لكن الدخول يحتاج تأكيد البريد. أوقف خيار Confirm email في إعدادات Supabase.',
        );
      }
      final profile = await fetchCurrentProfile();
      if (profile == null) {
        return const RemoteAuthResult(
          error: 'تم إنشاء الحساب لكن تعذّر تحميل بياناته، حاول تسجيل الدخول',
        );
      }
      return RemoteAuthResult(profile: profile);
    } on AuthException catch (e) {
      return RemoteAuthResult(error: _mapAuthError(e));
    } catch (e) {
      debugPrint('RemoteAuthService.signUp failed: $e');
      return RemoteAuthResult(error: NetworkErrors.describe(e));
    }
  }

  Future<RemoteAuthResult> signIn({
    required String username,
    required String password,
  }) async {
    final normalized = UserAccount.normalizeUsername(username);
    if (normalized.isEmpty || password.isEmpty) {
      return const RemoteAuthResult(
          error: 'يرجى إدخال اسم المستخدم وكلمة المرور');
    }
    try {
      await _client.auth.signInWithPassword(
        email: emailFor(normalized),
        password: password,
      );
      final profile = await fetchCurrentProfile();
      if (profile == null) {
        await signOut();
        return const RemoteAuthResult(
            error: 'الحساب غير مكتمل، تواصل مع الدعم');
      }
      return RemoteAuthResult(profile: profile);
    } on AuthException catch (e) {
      return RemoteAuthResult(error: _mapAuthError(e));
    } catch (e) {
      debugPrint('RemoteAuthService.signIn failed: $e');
      return RemoteAuthResult(error: NetworkErrors.describe(e));
    }
  }

  /// Checks [current] by signing in again, then sets [next]. Returns an
  /// Arabic error, or null when the password changed.
  Future<String?> changePassword({
    required String username,
    required String current,
    required String next,
  }) async {
    if (next.length < 6) return 'كلمة المرور الجديدة 6 أحرف على الأقل';
    if (next == current) return 'اختر كلمة مرور مختلفة عن الحالية';
    try {
      await _client.auth.signInWithPassword(
        email: emailFor(username),
        password: current,
      );
    } on AuthException catch (e) {
      // A lost connection also arrives as an AuthException.
      return NetworkErrors.isNetwork(e)
          ? NetworkErrors.message
          : 'كلمة المرور الحالية غير صحيحة';
    } catch (e) {
      debugPrint('RemoteAuthService.changePassword (check) failed: $e');
      return NetworkErrors.describe(e);
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: next));
      return null;
    } on AuthException catch (e) {
      return _mapAuthError(e);
    } catch (e) {
      debugPrint('RemoteAuthService.changePassword failed: $e');
      return NetworkErrors.describe(e);
    }
  }

  /// Deletes the signed-in account for good: checks [password], removes the
  /// user's photos (and the workshop's logo) from Storage, then the account
  /// and all its rows on the server (migration 0012). Returns an Arabic
  /// error, or null when the account is gone.
  Future<String?> deleteMyAccount({
    required String username,
    required String password,
    String? workshopId,
  }) async {
    try {
      await _client.auth.signInWithPassword(
        email: emailFor(username),
        password: password,
      );
    } on AuthException catch (e) {
      return NetworkErrors.isNetwork(e)
          ? NetworkErrors.message
          : 'كلمة المرور غير صحيحة';
    } catch (e) {
      debugPrint('RemoteAuthService.deleteMyAccount (check) failed: $e');
      return NetworkErrors.describe(e);
    }
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return 'تعذّر التحقق من الحساب. حاول مرة أخرى';
    try {
      await _removeFolder('car-photos', uid);
      if (workshopId != null && workshopId.isNotEmpty) {
        await _removeFolder('workshop-logos', workshopId);
      }
      await _client.rpc('delete_my_account');
    } on PostgrestException catch (e) {
      debugPrint('RemoteAuthService.deleteMyAccount failed: ${e.message}');
      return NetworkErrors.describe(e,
          fallback: 'تعذّر حذف الحساب. حاول مرة أخرى أو راسل الدعم');
    } catch (e) {
      debugPrint('RemoteAuthService.deleteMyAccount failed: $e');
      return NetworkErrors.describe(e);
    }
    await signOut();
    return null;
  }

  /// Removes every file under [folder] in [bucket], a page at a time.
  Future<void> _removeFolder(String bucket, String folder) async {
    final store = _client.storage.from(bucket);
    while (true) {
      final files = await store.list(
        path: folder,
        searchOptions: const SearchOptions(limit: 100),
      );
      final names = [
        for (final f in files)
          if (f.id != null) '$folder/${f.name}',
      ];
      if (names.isEmpty) return;
      await store.remove(names);
      if (files.length < 100) return;
    }
  }

  /// Saves the account's name, phone and city on the server. Returns an
  /// Arabic error, or null when saved.
  Future<String?> updateProfile({
    required String displayName,
    required String phone,
    required String city,
  }) async {
    final uid = _client.auth.currentUser?.id;
    if (uid == null) return 'سجّل الدخول من جديد ثم حاول';
    try {
      await _client.from('profiles').update({
        'display_name': displayName.trim(),
        'phone': phone.trim(),
        'city': city.trim(),
      }).eq('id', uid);
      return null;
    } on PostgrestException catch (e) {
      return profileErrorMessage(e.code, e.message);
    } catch (e) {
      debugPrint('RemoteAuthService.updateProfile failed: $e');
      return NetworkErrors.describe(e);
    }
  }

  @visibleForTesting
  static String profileErrorMessage(String? code, String message) {
    if (code == '23505' || message.contains('profiles_phone_unique')) {
      return 'هذا الرقم مسجّل لحساب آخر';
    }
    if (message.contains('phone_required')) return 'رقم الجوال مطلوب';
    if (message.contains('invalid_phone')) {
      return 'رقم جوال غير صحيح، مثل 0912345678';
    }
    return NetworkErrors.clean(message) == NetworkErrors.message
        ? NetworkErrors.message
        : 'تعذّر حفظ البيانات. حاول مرة أخرى.';
  }

  Future<RemoteProfile?> fetchCurrentProfile() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;

    final row =
        await _client.from('profiles').select().eq('id', user.id).maybeSingle();
    if (row == null) return null;

    final role = AccountRole.fromName(row['role'] as String?);
    Map<String, dynamic>? workshop;
    Map<String, dynamic>? fleet;
    if (role == AccountRole.fleet) {
      fleet = await _client
          .from('fleets')
          .select('company_name, status')
          .eq('owner_id', user.id)
          .maybeSingle();
    }
    if (role == AccountRole.workshop) {
      workshop = await _client
          .from('workshops')
          .select()
          .eq('owner_id', user.id)
          .maybeSingle();
    }

    return RemoteProfile(
      id: user.id,
      username: (row['username'] as String?) ?? '',
      displayName: (row['display_name'] as String?) ?? '',
      phone: (row['phone'] as String?) ?? '',
      city: (row['city'] as String?) ?? '',
      role: role,
      workshopId: workshop?['id'] as String?,
      shopName: (workshop?['shop_name'] as String?) ?? '',
      workshopAddress: (workshop?['address'] as String?) ?? '',
      workshopMapsUrl: (workshop?['maps_url'] as String?) ?? '',
      fleetName: (fleet?['company_name'] as String?) ?? '',
      fleetActive: fleet?['status'] != 'suspended',
      workshopStatus: (workshop?['status'] as String?) ?? '',
    );
  }

  Future<void> signOut() async {
    if (!isEnabled) return;
    try {
      await _client.auth.signOut();
    } catch (e) {
      debugPrint('RemoteAuthService.signOut failed: $e');
    }
  }

  String _mapAuthError(AuthException e) {
    // «Failed host lookup», timeouts…: Auth reports them as AuthException.
    if (NetworkErrors.isNetwork(e)) return NetworkErrors.message;
    final message = e.message.toLowerCase();
    if (message.contains('already registered') ||
        message.contains('already exists')) {
      return 'اسم المستخدم مستخدم بالفعل، اختر اسماً آخر';
    }
    // The database refused the profile: a username or phone already used
    // by another account (0016), which Auth reports only as this.
    if (message.contains('database error saving new user')) {
      return 'اسم المستخدم أو رقم الجوال مسجّل لحساب آخر';
    }
    if (message.contains('invalid login') ||
        message.contains('invalid credentials')) {
      return 'اسم المستخدم أو كلمة المرور غير صحيحة';
    }
    if (message.contains('password')) {
      return 'كلمة المرور ضعيفة، استخدم 6 أحرف على الأقل';
    }
    if (message.contains('rate limit')) {
      return 'محاولات كثيرة، انتظر قليلاً ثم حاول مجدداً';
    }
    return NetworkErrors.generic;
  }
}
