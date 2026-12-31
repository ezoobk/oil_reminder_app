import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// The company behind a fleet account, kept on the phone for the screens.
class FleetProfile {
  const FleetProfile({this.companyName = '', this.city = ''});

  final String companyName;
  final String city;

  String get displayName =>
      companyName.trim().isEmpty ? 'أسطولي' : companyName.trim();
}

class FleetProfileStore {
  const FleetProfileStore._();

  static String _key(String accountId) => 'fleet_profile_$accountId';

  static Future<FleetProfile> load(String accountId) async {
    final raw =
        (await SharedPreferences.getInstance()).getString(_key(accountId));
    if (raw == null) return const FleetProfile();
    try {
      final m = (jsonDecode(raw) as Map).cast<String, dynamic>();
      return FleetProfile(
        companyName: m['company_name'] as String? ?? '',
        city: m['city'] as String? ?? '',
      );
    } catch (_) {
      return const FleetProfile();
    }
  }

  static Future<void> save(String accountId, FleetProfile profile) async {
    await (await SharedPreferences.getInstance()).setString(
      _key(accountId),
      jsonEncode({'company_name': profile.companyName, 'city': profile.city}),
    );
  }
}
