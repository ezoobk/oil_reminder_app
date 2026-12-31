import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/supabase_config.dart';
import 'fleet_expense.dart';

/// The fleet plan's price, set by the admin (public.fleet_pricing, 0019).
/// Empty until the prices are decided: nothing is shown as a price then.
class FleetPricing {
  const FleetPricing(
      {this.pricePerVehicle, this.monthlyMinimum, this.note = ''});

  final double? pricePerVehicle;
  final double? monthlyMinimum;
  final String note;

  bool get isSet => pricePerVehicle != null;

  /// The month's amount for [vehicles] vehicles, or null while unpriced.
  double? monthlyFor(int vehicles) {
    final p = pricePerVehicle;
    if (p == null) return null;
    final byVehicle = p * vehicles;
    final min = monthlyMinimum ?? 0;
    return byVehicle > min ? byVehicle : min;
  }

  /// «12.5 د.ل لكل مركبة شهرياً، بحد أدنى 50 د.ل».
  String get label {
    final p = pricePerVehicle;
    if (p == null) return 'لم يُحدَّد السعر بعد';
    final min = monthlyMinimum;
    return '${formatLyd(p)} لكل مركبة شهرياً'
        '${min != null && min > 0 ? '، بحد أدنى ${formatLyd(min)}' : ''}';
  }

  factory FleetPricing.fromRow(Map<String, dynamic> r) => FleetPricing(
        pricePerVehicle: (r['price_per_vehicle_lyd'] as num?)?.toDouble(),
        monthlyMinimum: (r['monthly_minimum_lyd'] as num?)?.toDouble(),
        note: r['note'] as String? ?? '',
      );

  Map<String, dynamic> toRow() => {
        'price_per_vehicle_lyd': pricePerVehicle,
        'monthly_minimum_lyd': monthlyMinimum,
        'note': note.trim(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      };
}

/// Reads and (for the admin) saves the price; local mode keeps it on the
/// device.
class FleetPricingStore {
  const FleetPricingStore._();

  static const _key = 'fleet_pricing_local';

  static Future<FleetPricing> load() async {
    final client = SupabaseConfig.clientOrNull;
    if (client?.auth.currentUser != null) {
      try {
        final row = await client!
            .from('fleet_pricing')
            .select()
            .eq('id', 1)
            .maybeSingle()
            .timeout(const Duration(seconds: 12));
        return row == null ? const FleetPricing() : FleetPricing.fromRow(row);
      } catch (_) {
        return const FleetPricing();
      }
    }
    final prefs = await SharedPreferences.getInstance();
    final p = prefs.getDouble('${_key}_price');
    final m = prefs.getDouble('${_key}_min');
    return FleetPricing(
      pricePerVehicle: p,
      monthlyMinimum: m,
      note: prefs.getString('${_key}_note') ?? '',
    );
  }

  static Future<void> save(FleetPricing pricing) async {
    final client = SupabaseConfig.clientOrNull;
    if (client?.auth.currentUser != null) {
      await client!.from('fleet_pricing').update(pricing.toRow()).eq('id', 1);
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    Future<void> put(String k, double? v) =>
        v == null ? prefs.remove(k) : prefs.setDouble(k, v);
    await put('${_key}_price', pricing.pricePerVehicle);
    await put('${_key}_min', pricing.monthlyMinimum);
    await prefs.setString('${_key}_note', pricing.note);
  }
}
