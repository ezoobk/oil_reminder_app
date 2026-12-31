import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/supabase_config.dart';

/// The company behind a fleet account, kept on the phone for the screens.
class FleetProfile {
  const FleetProfile({
    this.companyName = '',
    this.city = '',
    this.isActive = true,
  });

  final String companyName;
  final String city;

  /// False when the admin suspended the fleet: it keeps its data but adds
  /// no vehicles or expenses (enforced on the server, 0018).
  final bool isActive;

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
        isActive: m['status'] != 'suspended',
      );
    } catch (_) {
      return const FleetProfile();
    }
  }

  static Future<void> save(String accountId, FleetProfile profile) async {
    await (await SharedPreferences.getInstance()).setString(
      _key(accountId),
      jsonEncode({
        'company_name': profile.companyName,
        'city': profile.city,
        'status': profile.isActive ? 'active' : 'suspended',
      }),
    );
  }

  static String _noticeKey(String accountId) =>
      'fleet_suspension_seen_$accountId';

  static Future<bool> suspensionNoticeShown(String accountId) async =>
      (await SharedPreferences.getInstance()).getBool(_noticeKey(accountId)) ??
      false;

  static Future<void> setSuspensionNoticeShown(String accountId, bool v) async {
    final prefs = await SharedPreferences.getInstance();
    v
        ? await prefs.setBool(_noticeKey(accountId), true)
        : await prefs.remove(_noticeKey(accountId));
  }

  /// Reads the company and its status from the server; null when it cannot.
  static Future<FleetProfile?> refresh(String accountId) async {
    final client = SupabaseConfig.clientOrNull;
    if (client?.auth.currentUser?.id != accountId) return null;
    try {
      final row = await client!
          .from('fleets')
          .select('company_name, city, status')
          .eq('owner_id', accountId)
          .maybeSingle()
          .timeout(const Duration(seconds: 12));
      if (row == null) return null;
      final profile = FleetProfile(
        companyName: row['company_name'] as String? ?? '',
        city: row['city'] as String? ?? '',
        isActive: row['status'] != 'suspended',
      );
      await save(accountId, profile);
      return profile;
    } catch (e) {
      debugPrint('FleetProfileStore: not refreshed: $e');
      return null;
    }
  }
}
