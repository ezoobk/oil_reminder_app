import '../config/supabase_config.dart';

/// The owner's side of the car QR code (migration 0014).
class CarQrService {
  const CarQrService();

  bool get isAvailable => SupabaseConfig.clientOrNull?.auth.currentUser != null;

  /// Replaces the car's code; the old one stops working. Returns the new one.
  Future<String> rotate(String vehicleId) async {
    final res = await SupabaseConfig.clientOrNull!
        .rpc('rotate_car_qr', params: {'p_vehicle_id': vehicleId}).timeout(
            const Duration(seconds: 20));
    return res as String;
  }
}
