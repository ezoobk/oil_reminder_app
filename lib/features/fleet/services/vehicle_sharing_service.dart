import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../../../services/network_errors.dart';
import '../models/fleet_expense.dart';

/// Someone the owner lets edit a vehicle (migration 0019).
class VehicleEditor {
  const VehicleEditor({
    required this.userId,
    required this.username,
    required this.displayName,
  });

  final String userId;
  final String username;
  final String displayName;
}

/// A vehicle someone else shared with me.
class SharedVehicle {
  const SharedVehicle({
    required this.id,
    required this.name,
    required this.plate,
    required this.odometerKm,
    required this.ownerName,
  });

  final String id;
  final String name;
  final String plate;
  final int odometerKm;
  final String ownerName;

  factory SharedVehicle.fromRow(Map<String, dynamic> r) {
    final nickname = (r['nickname'] as String? ?? '').trim();
    final made = [r['make'], r['model'], r['manufacture_year']]
        .where((v) => v != null && '$v'.trim().isNotEmpty)
        .join(' ');
    return SharedVehicle(
      id: r['id'] as String,
      name: nickname.isNotEmpty ? nickname : (made.isEmpty ? 'مركبة' : made),
      plate: r['plate_number'] as String? ?? '',
      odometerKm: (r['current_odometer_km'] as num?)?.toInt() ?? 0,
      ownerName: r['owner_name'] as String? ?? '',
    );
  }
}

/// Sharing a vehicle with other users, and what they record on it.
/// Needs the server; there is no local copy.
class VehicleSharingService {
  const VehicleSharingService();

  static const Duration _timeout = Duration(seconds: 20);

  SupabaseClient get _c => SupabaseConfig.clientOrNull!;

  bool get isAvailable => currentUserId != null;

  String? get currentUserId =>
      SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  /// The Arabic reason for a refused call.
  static String errorMessage(Object e) {
    if (NetworkErrors.isNetwork(e)) return NetworkErrors.message;
    final text = e is PostgrestException ? e.message : '$e';
    if (text.contains('user_not_found')) return 'لا يوجد حساب بهذا الاسم';
    if (text.contains('is_owner')) return 'هذا حسابك أنت';
    if (text.contains('too_many_editors')) return 'الحد 10 مستخدمين لكل مركبة';
    if (text.contains('fleet_suspended')) {
      return 'حساب الأسطول موقوف: لا مصاريف جديدة حتى يُعاد تفعيله';
    }
    if (text.contains('vehicle_editors') || text.contains('Could not find')) {
      return 'المشاركة تحتاج تشغيل الترحيل 0019 على الخادم';
    }
    return NetworkErrors.describe(e);
  }

  Future<List<VehicleEditor>> editorsOf(String vehicleId) async {
    final rows = await _c.rpc('vehicle_editors_of',
        params: {'p_vehicle': vehicleId}).timeout(_timeout) as List;
    return [
      for (final r in rows.cast<Map>())
        VehicleEditor(
          userId: r['user_id'] as String,
          username: r['username'] as String? ?? '',
          displayName: r['display_name'] as String? ?? '',
        ),
    ];
  }

  Future<void> add(String vehicleId, String username) => _c.rpc(
        'add_vehicle_editor',
        params: {'p_vehicle': vehicleId, 'p_username': username.trim()},
      ).timeout(_timeout);

  Future<void> remove(String vehicleId, String userId) => _c.rpc(
        'remove_vehicle_editor',
        params: {'p_vehicle': vehicleId, 'p_user': userId},
      ).timeout(_timeout);

  Future<List<SharedVehicle>> sharedWithMe() async {
    final rows =
        await _c.rpc('vehicles_shared_with_me').timeout(_timeout) as List;
    return [
      for (final r in rows.cast<Map>())
        SharedVehicle.fromRow(r.cast<String, dynamic>()),
    ];
  }

  Future<void> addReading(String vehicleId, int km) =>
      _c.from('odometer_readings').insert({
        'vehicle_id': vehicleId,
        'reading_km': km,
        'source': 'manual'
      }).timeout(_timeout);

  Future<void> addExpense(FleetExpense e) =>
      _c.from('vehicle_expenses').insert(e.toRow()).timeout(_timeout);
}
