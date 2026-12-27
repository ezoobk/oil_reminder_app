import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../config/supabase_config.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';

/// The server refused the request (as opposed to being unreachable).
class WorkshopRemoteRejected implements Exception {
  const WorkshopRemoteRejected(this.code, this.message);

  /// `workshop_not_active`, `vehicle_not_found`, … or a Postgres code.
  final String code;
  final String message;

  /// What to tell the workshop, in its own words.
  String get arabicMessage => switch (code) {
        'workshop_not_active' =>
          'حساب الورشة بانتظار التفعيل من الإدارة. لا يمكن تسجيل التغييرات بعد.',
        'vehicle_not_found' =>
          'لم نجد هذه السيارة. اطلب من الزبون فتح التطبيق مرة ليرفع بياناته، ثم امسح الرمز مجدداً.',
        'qr_not_found' =>
          'لم نجد سيارة بهذا الرمز. ربما جدّده الزبون: اطلب منه فتح «رمز سيارتك» من جديد.',
        'workshop_only' => 'رموز السيارات تقرؤها حسابات الورش فقط.',
        'invalid_phone' =>
          'اكتب رقم الهاتف كاملاً، مثل 0912345678. لا يُبحث بجزء من الرقم.',
        _ => 'رفض الخادم الطلب. حاول مرة أخرى.',
      };

  @override
  String toString() => 'WorkshopRemoteRejected($code): $message';
}

/// What the server answered after recording a change.
class RemoteServiceResult {
  const RemoteServiceResult({
    required this.linkStatus,
    this.visitNumber,
    this.rewards = const [],
  });

  /// `active` when the visit counted; `pending` while the customer decides.
  final String linkStatus;
  final int? visitNumber;
  final List<String> rewards;

  bool get isPending => linkStatus == 'pending';
}

/// What a car's opaque QR code resolves to for the workshop (0014): enough
/// to record a change, never the VIN or the owner's account.
class ResolvedCar {
  const ResolvedCar({
    required this.data,
    this.oilBrand = '',
    this.oilType = '',
    this.intervalKm,
    this.intervalMonths,
    this.linkedHere = false,
  });

  final CarQrData data;
  final String oilBrand;
  final String oilType;
  final int? intervalKm;
  final int? intervalMonths;

  /// Already this workshop's customer (otherwise the change will wait for
  /// the owner's approval if the car has another workshop).
  final bool linkedHere;
}

/// A workshop's view of its data on the server: records it made, its
/// customers' contacts and its loyalty rules.
/// The loyalty card's own rules, kept on the workshop row (0009).
typedef LoyaltyCardSettings = ({
  LoyaltyTrackingScope scope,
  bool anyService,
  int? expiryMonths,
});

class WorkshopRemoteData {
  const WorkshopRemoteData({
    required this.records,
    required this.contacts,
    required this.rules,
    this.settings,
    this.workshopRow,
  });

  /// Null when the server has no card settings yet (0009 not run).
  final LoyaltyCardSettings? settings;

  /// The workshop's own row (name, phone, hours…), or null if unreadable.
  final Map<String, dynamic>? workshopRow;

  /// [local] with what the server holds for the profile; the server wins.
  static WorkshopProfile applyProfileRow(
    WorkshopProfile local,
    Map<String, dynamic>? row,
  ) {
    if (row == null) return local;
    String text(String key, String fallback) =>
        row.containsKey(key) ? (row[key] as String? ?? '') : fallback;
    final lat = (row['latitude'] as num?)?.toDouble();
    final lng = (row['longitude'] as num?)?.toDouble();
    return local.copyWith(
      shopName: text('shop_name', local.shopName).trim().isEmpty
          ? local.shopName
          : text('shop_name', local.shopName),
      phoneNumber: text('phone', local.phoneNumber),
      city: text('city', local.city),
      address: text('address', local.address),
      googleMapsUrl: text('maps_url', local.googleMapsUrl),
      latitude: lat,
      clearLatitude: row.containsKey('latitude') && lat == null,
      longitude: lng,
      clearLongitude: row.containsKey('longitude') && lng == null,
      workingHours: text('working_hours', local.workingHours),
      description: text('description', local.description),
      logoUrl: text('logo_url', local.logoUrl),
      // Active means the admin approved it; anything else waits.
      isCertified: row.containsKey('status')
          ? row['status'] == 'active'
          : local.isCertified,
    );
  }

  final List<WorkshopServiceRecord> records;

  /// Lower-case username → (name, phone).
  final Map<String, ({String name, String phone})> contacts;
  final List<LoyaltyRule> rules;
}

/// Server side of the workshop app; replaced by a fake in tests.
abstract class WorkshopRemote {
  /// True when this workshop works against the server.
  bool isEnabledFor(String workshopId);

  Future<RemoteServiceResult> recordOilChange({
    required String logId,
    required String vehicleId,
    required int odometerKm,
    required DateTime performedOn,
    required String oilBrand,
    required String oilType,
    required bool oilFilterChanged,
    required bool airFilterChanged,
    required int nextIntervalKm,
    required int nextIntervalMonths,
    String notes,
    double? costLyd,
    WorkshopServiceKind kind,
  });

  Future<WorkshopRemoteData> fetch(String workshopId);

  /// Turns a scanned car code (ADD-XXXX-XXXX) into the car to serve.
  Future<ResolvedCar> resolveCarQr(String token);

  /// The cars of the customer registered with this exact phone number.
  Future<List<ResolvedCar>> findCarsByPhone(String phone);

  /// Saves the card's rules on the workshop row; owner only.
  Future<void> saveCardSettings(LoyaltyCardSettings settings);

  /// Saves the profile customers see (name, phone, address, hours…).
  Future<void> saveProfile(WorkshopProfile profile);

  /// Uploads the logo to Storage and stores its address; returns it.
  Future<String> uploadLogo(String workshopId, Uint8List jpegBytes);

  /// The subscription that ends last, or null if the admin recorded none.
  Future<ShopSubscription?> fetchSubscription(String workshopId);

  /// Makes the server's rules equal to [rules]; returns them with server ids.
  Future<List<LoyaltyRule>> saveRules(
      String workshopId, List<LoyaltyRule> rules);
}

class SupabaseWorkshopRemote implements WorkshopRemote {
  /// [client] is for tests against a local server; the app uses the
  /// signed-in Supabase client.
  const SupabaseWorkshopRemote({SupabaseClient? client}) : _injected = client;

  final SupabaseClient? _injected;

  static const Duration _timeout = Duration(seconds: 20);
  static const Uuid _uuid = Uuid();

  SupabaseClient get _client => _injected ?? SupabaseConfig.clientOrNull!;

  @override
  bool isEnabledFor(String workshopId) =>
      Uuid.isValidUUID(
          fromString: workshopId, validationMode: ValidationMode.nonStrict) &&
      (_injected != null ||
          SupabaseConfig.clientOrNull?.auth.currentUser != null);

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static WorkshopRemoteRejected _rejected(PostgrestException e) {
    final known = [
      'workshop_not_active',
      'vehicle_not_found',
      'invalid_odometer',
      'log_id_taken',
      'invalid_kind',
      'qr_not_found',
      'workshop_only',
      'invalid_phone',
    ];
    final code = known.firstWhere(
      (k) => e.message.contains(k),
      orElse: () => e.code ?? 'unknown',
    );
    return WorkshopRemoteRejected(code, e.message);
  }

  @override
  Future<RemoteServiceResult> recordOilChange({
    required String logId,
    required String vehicleId,
    required int odometerKm,
    required DateTime performedOn,
    required String oilBrand,
    required String oilType,
    required bool oilFilterChanged,
    required bool airFilterChanged,
    required int nextIntervalKm,
    required int nextIntervalMonths,
    String notes = '',
    double? costLyd,
    WorkshopServiceKind kind = WorkshopServiceKind.oilChange,
  }) async {
    try {
      final res = await _client.rpc('record_oil_change', params: {
        'p_log_id': logId,
        'p_vehicle_id': vehicleId,
        'p_odometer_km': odometerKm,
        'p_performed_on': _date(performedOn),
        'p_oil_brand': oilBrand,
        'p_oil_viscosity': oilType,
        'p_oil_filter': oilFilterChanged,
        'p_air_filter': airFilterChanged,
        'p_notes': notes,
        'p_cost_lyd': costLyd,
        'p_next_interval_km': nextIntervalKm,
        'p_next_interval_months': nextIntervalMonths,
        // Only sent for other services, so servers without 0009 still work.
        if (!kind.isOilChange) 'p_kind': kind.serverName,
      }).timeout(_timeout);
      return parseRecordResult(res);
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  /// Reads the jsonb `record_oil_change` returns.
  @visibleForTesting
  static RemoteServiceResult parseRecordResult(Object? res) {
    final map = (res as Map?)?.cast<String, dynamic>() ?? const {};
    return RemoteServiceResult(
      linkStatus: map['link_status'] as String? ?? 'active',
      visitNumber: (map['visit_number'] as num?)?.toInt(),
      rewards: [
        for (final r in (map['rewards'] as List? ?? const [])) r.toString(),
      ],
    );
  }

  @override
  Future<ResolvedCar> resolveCarQr(String token) async {
    try {
      final res = await _client
          .rpc('resolve_car_qr', params: {'p_token': token}).timeout(_timeout);
      return resolvedFromJson(token, res);
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  @override
  Future<List<ResolvedCar>> findCarsByPhone(String phone) async {
    try {
      final res = await _client.rpc('find_customer_cars_by_phone',
          params: {'p_phone': phone}).timeout(_timeout);
      return [
        for (final c in (res as List? ?? const [])) resolvedFromJson('', c),
      ];
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  /// A car as resolve_car_qr / find_customer_cars_by_phone return it;
  /// [token] is '' when it was found by phone.
  @visibleForTesting
  static ResolvedCar resolvedFromJson(String token, Object? res) {
    final m = (res as Map).cast<String, dynamic>();
    final nickname =
        OilReminderConfig.cleanCarName(m['nickname'] as String? ?? '');
    final data = CarQrData(
      code: token,
      token: token,
      carId: m['vehicle_id'] as String? ?? '',
      make: m['make'] as String? ?? '',
      model: m['model'] as String? ?? '',
      year: (m['year'] as num?)?.toInt(),
      plate: m['plate'] as String? ?? '',
    );
    return ResolvedCar(
      data: nickname.isEmpty
          ? data
          : CarQrData(
              code: token,
              token: token,
              carId: data.carId,
              make: nickname,
              plate: data.plate,
            ),
      oilBrand: m['oil_brand'] as String? ?? '',
      oilType: m['oil_viscosity'] as String? ?? '',
      intervalKm: (m['interval_km'] as num?)?.toInt(),
      intervalMonths: (m['interval_months'] as num?)?.toInt(),
      linkedHere: m['linked_here'] == true,
    );
  }

  @override
  Future<WorkshopRemoteData> fetch(String workshopId) async {
    try {
      final logs = await _client
          .from('maintenance_logs')
          .select(
            'id, vehicle_id, kind, performed_on, odometer_km, oil_brand, oil_viscosity, '
            'oil_filter, air_filter, notes, cost_lyd, created_at, '
            'vehicles(nickname, make, model, manufacture_year, plate_number, vin, '
            'interval_km, interval_months, profiles(username, display_name, phone)), '
            'loyalty_visits(visit_number, counted, reward_redemptions(reward_label))',
          )
          .eq('workshop_id', workshopId)
          .isFilter('deleted_at', null)
          .order('performed_on', ascending: false)
          .order('created_at', ascending: false)
          .timeout(_timeout);
      final rules = await _client
          .from('loyalty_rules')
          .select()
          .eq('workshop_id', workshopId)
          .order('created_at', ascending: true)
          .timeout(_timeout);
      return parseFetch(
        workshopId,
        logs,
        rules,
        settingsRow: await _workshopRow(workshopId),
      );
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  static const _baseColumns =
      'shop_name, phone, city, address, maps_url, latitude, longitude, status';

  /// The workshop row; drops columns of migrations not run yet (0009, 0010).
  Future<Map<String, dynamic>?> _workshopRow(String workshopId) async {
    for (final columns in [
      '$_baseColumns, working_hours, description, logo_url, '
          'loyalty_scope, loyalty_counts, loyalty_expiry_months',
      '$_baseColumns, loyalty_scope, loyalty_counts, loyalty_expiry_months',
      _baseColumns,
    ]) {
      try {
        return await _client
            .from('workshops')
            .select(columns)
            .eq('id', workshopId)
            .maybeSingle()
            .timeout(_timeout);
      } on PostgrestException catch (e) {
        debugPrint('WorkshopRemote: workshop row without some columns: '
            '${e.message}');
      }
    }
    return null;
  }

  @override
  Future<void> saveProfile(WorkshopProfile p) async {
    final row = profileRow(p);
    try {
      await _client
          .from('workshops')
          .update(row)
          .eq('id', p.id)
          .timeout(_timeout);
    } on PostgrestException catch (e) {
      // Before 0010 the hours and description have no column yet.
      if (e.message.contains('working_hours') ||
          e.message.contains('description') ||
          e.message.contains('logo_url')) {
        await _client
            .from('workshops')
            .update(row
              ..remove('working_hours')
              ..remove('description')
              ..remove('logo_url'))
            .eq('id', p.id)
            .timeout(_timeout);
        return;
      }
      throw _rejected(e);
    }
  }

  @visibleForTesting
  static Map<String, dynamic> profileRow(WorkshopProfile p) => {
        'shop_name': p.shopName.trim(),
        'phone': p.phoneNumber.trim(),
        'city': p.city.trim(),
        'address': p.address.trim(),
        'maps_url': p.googleMapsUrl.trim(),
        'latitude': p.latitude,
        'longitude': p.longitude,
        'working_hours': p.workingHours.trim(),
        'description': p.description.trim(),
        'logo_url': p.logoUrl.trim(),
      };

  @override
  Future<ShopSubscription?> fetchSubscription(String workshopId) async {
    try {
      final row = await _client
          .from('subscriptions')
          .select('plan_name, starts_on, expires_on, is_suspended')
          .eq('workshop_id', workshopId)
          .order('expires_on', ascending: false)
          .limit(1)
          .maybeSingle()
          .timeout(_timeout);
      return ShopSubscription.fromRow(row);
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  @override
  Future<String> uploadLogo(String workshopId, Uint8List jpegBytes) async {
    // A new name each time, so phones do not keep showing a cached old logo.
    final path =
        '$workshopId/logo-${DateTime.now().millisecondsSinceEpoch}.jpg';
    final bucket = _client.storage.from('workshop-logos');
    await bucket
        .uploadBinary(
          path,
          jpegBytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        )
        .timeout(_timeout);
    final url = bucket.getPublicUrl(path);
    try {
      await _client
          .from('workshops')
          .update({'logo_url': url})
          .eq('id', workshopId)
          .timeout(_timeout);
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
    return url;
  }

  @visibleForTesting
  static LoyaltyCardSettings? settingsFromRow(Map<String, dynamic>? row) {
    if (row == null || !row.containsKey('loyalty_scope')) return null;
    return (
      scope: row['loyalty_scope'] == 'per_customer'
          ? LoyaltyTrackingScope.perCustomer
          : LoyaltyTrackingScope.perCar,
      anyService: row['loyalty_counts'] == 'any_service',
      expiryMonths: (row['loyalty_expiry_months'] as num?)?.toInt(),
    );
  }

  @override
  Future<void> saveCardSettings(LoyaltyCardSettings settings) async {
    try {
      await _client.rpc('set_loyalty_settings', params: {
        'p_scope': settings.scope == LoyaltyTrackingScope.perCustomer
            ? 'per_customer'
            : 'per_car',
        'p_counts': settings.anyService ? 'any_service' : 'oil_change',
        'p_expiry_months': settings.expiryMonths,
      }).timeout(_timeout);
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }

  /// Builds the app's records from the rows [fetch] reads.
  @visibleForTesting
  static WorkshopRemoteData parseFetch(
    String workshopId,
    List<Map<String, dynamic>> logs,
    List<Map<String, dynamic>> ruleRows, {
    Map<String, dynamic>? settingsRow,
  }) {
    final contacts = <String, ({String name, String phone})>{};
    final records = <WorkshopServiceRecord>[];
    for (final log in logs) {
      final vehicle = (log['vehicles'] as Map?)?.cast<String, dynamic>();
      final owner = (vehicle?['profiles'] as Map?)?.cast<String, dynamic>();
      final username = (owner?['username'] as String? ?? '').toLowerCase();
      if (username.isNotEmpty) {
        contacts[username] = (
          name: owner?['display_name'] as String? ?? '',
          phone: owner?['phone'] as String? ?? '',
        );
      }
      final visit = _single(log['loyalty_visits']);
      final rewards = [
        for (final r in (visit?['reward_redemptions'] as List? ?? const []))
          ((r as Map)['reward_label'] ?? '').toString(),
      ];
      final make = vehicle?['make'] as String? ?? '';
      final model = vehicle?['model'] as String? ?? '';
      final year = vehicle?['manufacture_year'];
      final nickname =
          OilReminderConfig.cleanCarName(vehicle?['nickname'] as String? ?? '');
      // A car that moved to another workshop is no longer visible here.
      final summary = vehicle == null
          ? 'سيارة انتقلت إلى ورشة أخرى'
          : nickname.isNotEmpty
              ? nickname
              : OilReminderConfig.composeCarName(
                  make: make,
                  model: model,
                  manufactureYear: (year as num?)?.toInt(),
                );
      final counted = visit?['counted'] == true;
      records.add(WorkshopServiceRecord(
        id: log['id'] as String,
        workshopId: workshopId,
        customerUsername: username,
        carId: log['vehicle_id'] as String? ?? '',
        carCode: '',
        carSummary: summary,
        plateNumber: vehicle?['plate_number'] as String? ?? '',
        vin: vehicle?['vin'] as String? ?? '',
        servicedAt: DateTime.tryParse(log['performed_on'] as String? ?? '') ??
            DateTime.now(),
        odometerKm: (log['odometer_km'] as num?)?.toInt() ?? 0,
        oilBrand: log['oil_brand'] as String? ?? '',
        oilType: log['oil_viscosity'] as String? ?? '',
        oilFilterChanged: log['oil_filter'] == true,
        airFilterChanged: log['air_filter'] == true,
        nextIntervalKm: (vehicle?['interval_km'] as num?)?.toInt() ?? 5000,
        nextIntervalMonths: (vehicle?['interval_months'] as num?)?.toInt() ?? 6,
        notes: log['notes'] as String? ?? '',
        price: (log['cost_lyd'] as num?)?.toDouble(),
        // 0 while the customer has not approved this workshop yet.
        visitNumber:
            counted ? (visit?['visit_number'] as num?)?.toInt() ?? 0 : 0,
        appliedRewardLabel: rewards.join(' + '),
        serviceKind: WorkshopServiceKind.fromServer(log['kind'] as String?),
      ));
    }
    return WorkshopRemoteData(
      records: records,
      contacts: contacts,
      rules: [for (final r in ruleRows) ruleFromRow(r)],
      settings: settingsFromRow(settingsRow),
      workshopRow: settingsRow,
    );
  }

  static Map<String, dynamic>? _single(Object? value) {
    if (value is Map) return value.cast<String, dynamic>();
    if (value is List && value.isNotEmpty) {
      return (value.first as Map).cast<String, dynamic>();
    }
    return null;
  }

  static const _rewardTypes = {
    LoyaltyRewardType.percentageDiscount: 'percentage_discount',
    LoyaltyRewardType.fixedDiscount: 'fixed_discount',
    LoyaltyRewardType.freeGift: 'free_gift',
  };

  static LoyaltyRule ruleFromRow(Map<String, dynamic> r) => LoyaltyRule(
        id: r['id'] as String,
        workshopId: r['workshop_id'] as String,
        title: r['title'] as String? ?? '',
        requiredVisits: (r['required_visits'] as num).toInt(),
        isRecurring: r['is_recurring'] != false,
        rewardType: _rewardTypes.entries
            .firstWhere(
              (e) => e.value == r['reward_type'],
              orElse: () => _rewardTypes.entries.last,
            )
            .key,
        discountValue: (r['discount_value'] as num?)?.toDouble(),
        giftTitle: r['gift_title'] as String? ?? '',
        isActive: r['is_active'] != false,
        createdAt: DateTime.tryParse(r['created_at'] as String? ?? '') ??
            DateTime.now(),
      );

  @visibleForTesting
  static Map<String, dynamic> ruleRow(LoyaltyRule r, String workshopId) => {
        'id': r.id,
        'workshop_id': workshopId,
        'title': r.title,
        'required_visits': r.requiredVisits,
        'is_recurring': r.isRecurring,
        'reward_type': _rewardTypes[r.rewardType],
        'discount_value': r.discountValue,
        'gift_title': r.giftTitle,
        'is_active': r.isActive,
      };

  @override
  Future<List<LoyaltyRule>> saveRules(
    String workshopId,
    List<LoyaltyRule> rules,
  ) async {
    // Rules made on the device before the server have non-UUID ids.
    final withIds = [
      for (final r in rules)
        Uuid.isValidUUID(
                fromString: r.id, validationMode: ValidationMode.nonStrict)
            ? r.copyWith(workshopId: workshopId)
            : r.copyWith(id: _uuid.v4(), workshopId: workshopId),
    ];
    try {
      final keep = withIds.map((r) => r.id).toList();
      var delete =
          _client.from('loyalty_rules').delete().eq('workshop_id', workshopId);
      if (keep.isNotEmpty) {
        delete = delete.not('id', 'in', '(${keep.join(',')})');
      }
      await delete.timeout(_timeout);
      if (withIds.isNotEmpty) {
        await _client
            .from('loyalty_rules')
            .upsert([for (final r in withIds) ruleRow(r, workshopId)]).timeout(
                _timeout);
      }
      return withIds;
    } on PostgrestException catch (e) {
      throw _rejected(e);
    }
  }
}
