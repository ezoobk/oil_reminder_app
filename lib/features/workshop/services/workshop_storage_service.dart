import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../models/user_settings.dart';
import '../../../services/reminder_calculator.dart';
import '../../../services/storage_service.dart';
import '../models/workshop_models.dart';
import 'loyalty_engine.dart';

class LocalCarMatch {
  const LocalCarMatch({
    required this.account,
    required this.car,
  });

  final UserAccount account;
  final OilReminderConfig car;
}

class RecordServiceResult {
  const RecordServiceResult({
    required this.record,
    required this.syncedToLocalCustomerCar,
    this.pendingApproval = false,
    this.queued = false,
  });

  final WorkshopServiceRecord record;
  final bool syncedToLocalCustomerCar;

  /// The car belongs to another workshop: the change is saved in the
  /// customer's history, and the visit counts once the customer approves.
  final bool pendingApproval;

  /// No connection: the change waits on the device and is sent later.
  final bool queued;
}

class WorkshopStorageService {
  WorkshopStorageService({StorageService? storage})
      : _storage = storage ?? StorageService();

  final StorageService _storage;

  static const String _directoryIdsKey = 'oil_workshop_directory_ids_v1';
  static const String _directorySeededKey = 'oil_workshop_directory_seeded_v1';

  static String _profileKeyFor(String workshopId) =>
      'oil_workshop_profile_$workshopId';

  static String _rulesKeyFor(String workshopId) =>
      'oil_workshop_loyalty_rules_$workshopId';

  static String _recordsKeyFor(String workshopId) =>
      'oil_workshop_records_$workshopId';

  static String _reviewsKeyFor(String workshopId) =>
      'oil_workshop_reviews_$workshopId';

  Future<List<String>> _loadDirectoryIds(SharedPreferences prefs) async {
    final raw = prefs.getString(_directoryIdsKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<String>()
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
      } catch (_) {}
    }
    return [];
  }

  Future<void> _registerWorkshopId(
    SharedPreferences prefs,
    String workshopId,
  ) async {
    final cleanId = workshopId.trim();
    if (cleanId.isEmpty) return;
    final ids = await _loadDirectoryIds(prefs);
    if (!ids.contains(cleanId)) {
      await prefs.setString(_directoryIdsKey, jsonEncode([...ids, cleanId]));
    }
  }

  Future<List<String>> loadAllWorkshopIds() async {
    await ensureCertifiedWorkshopsSeeded();
    final prefs = await SharedPreferences.getInstance();
    final orderedIds = <String>[];
    void addUnique(String? id) {
      final clean = id?.trim() ?? '';
      if (clean.isNotEmpty && !orderedIds.contains(clean)) {
        orderedIds.add(clean);
      }
    }

    for (final id in await _loadDirectoryIds(prefs)) {
      addUnique(id);
    }
    final accounts = await _storage.loadAccounts();
    for (final account in accounts) {
      if (account.isWorkshop && account.workshopId != null) {
        addUnique(account.workshopId);
      }
    }
    return orderedIds;
  }

  Future<WorkshopProfile> loadWorkshopProfile(String workshopId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profileKeyFor(workshopId));
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          return WorkshopProfile.fromJson(decoded);
        }
      } catch (_) {}
    }

    if (workshopId == UserAccount.demoWorkshopId) {
      final demo = WorkshopProfile.demo();
      await saveWorkshopProfile(demo);
      return demo;
    }

    return WorkshopProfile(
      id: workshopId,
      shopName: 'ورشة زيوت',
      createdAt: DateTime.now(),
    );
  }

  Future<void> saveWorkshopProfile(WorkshopProfile profile) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _profileKeyFor(profile.id),
      jsonEncode(profile.toJson()),
    );
    await _registerWorkshopId(prefs, profile.id);
  }

  Future<AuthResult> registerWorkshopOwner({
    required String shopName,
    required String ownerName,
    required String username,
    required String password,
    String phoneNumber = '',
    String city = '',
    String address = '',
    String googleMapsUrl = '',
    double? latitude,
    double? longitude,
    String logoBase64 = '',
  }) async {
    if (shopName.trim().isEmpty) {
      return const AuthResult(error: 'يرجى إدخال اسم الورشة أو محل الزيوت');
    }

    final now = DateTime.now();
    final workshopId = 'ws-${now.microsecondsSinceEpoch}';
    final authResult = await _storage.registerAccount(
      username: username,
      displayName: ownerName.trim().isNotEmpty ? ownerName.trim() : shopName,
      password: password,
      phoneNumber: phoneNumber,
      city: city,
      role: AccountRole.workshop,
      workshopId: workshopId,
      staffRole: WorkshopStaffRole.owner,
      setAsActive: true,
    );
    if (!authResult.isSuccess) return authResult;

    final profile = WorkshopProfile(
      id: workshopId,
      shopName: shopName.trim(),
      ownerName: ownerName.trim(),
      phoneNumber: phoneNumber.trim(),
      city: city.trim(),
      address: address.trim(),
      googleMapsUrl: googleMapsUrl.trim(),
      latitude: latitude,
      longitude: longitude,
      logoBase64: logoBase64,
      loyaltyTrackingScope: LoyaltyTrackingScope.perCar,
      createdAt: now,
    );
    await saveWorkshopProfile(profile);

    // Seed a sensible starter loyalty rule (disabled/enabled? enabled 5th change 10%!)
    await saveLoyaltyRules(
      workshopId,
      [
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
      ],
    );

    return authResult;
  }

  Future<List<LoyaltyRule>> loadLoyaltyRules(String workshopId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _rulesKeyFor(workshopId);
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(LoyaltyRule.fromJson)
              .toList();
        }
      } catch (_) {}
    }

    if (workshopId == UserAccount.demoWorkshopId) {
      final demoRules = LoyaltyRule.defaultSamples(workshopId);
      await saveLoyaltyRules(workshopId, demoRules);
      return demoRules;
    }

    return [];
  }

  Future<void> saveLoyaltyRules(
    String workshopId,
    List<LoyaltyRule> rules,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _rulesKeyFor(workshopId),
      jsonEncode(rules.map((r) => r.toJson()).toList()),
    );
  }

  Future<List<WorkshopServiceRecord>> loadServiceRecords(
    String workshopId,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _recordsKeyFor(workshopId);
    final raw = prefs.getString(key);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded
              .whereType<Map<String, dynamic>>()
              .map(WorkshopServiceRecord.fromJson)
              .toList();
        }
      } catch (_) {}
    }

    if (workshopId == UserAccount.demoWorkshopId) {
      final demoRecords = WorkshopServiceRecord.defaultDemoSamples(workshopId);
      await saveServiceRecords(workshopId, demoRecords);
      return demoRecords;
    }

    return [];
  }

  Future<void> saveServiceRecords(
    String workshopId,
    List<WorkshopServiceRecord> records,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _recordsKeyFor(workshopId),
      jsonEncode(records.map((r) => r.toJson()).toList()),
    );
  }

  Future<List<UserAccount>> loadStaffAccounts(String workshopId) async {
    final accounts = await _storage.loadAccounts();
    return accounts
        .where(
          (a) => a.role == AccountRole.workshop && a.workshopId == workshopId,
        )
        .toList();
  }

  Future<AuthResult> createStaffSubAccount({
    required String workshopId,
    required String username,
    required String displayName,
    required String password,
    String phoneNumber = '',
    WorkshopStaffRole staffRole = WorkshopStaffRole.staff,
  }) {
    return _storage.registerAccount(
      username: username,
      displayName: displayName,
      password: password,
      phoneNumber: phoneNumber,
      role: AccountRole.workshop,
      workshopId: workshopId,
      staffRole: staffRole,
      setAsActive: false,
    );
  }

  Future<void> updateStaffRole({
    required UserAccount staffAccount,
    required WorkshopStaffRole nextRole,
  }) async {
    await _storage.updateAccount(staffAccount.copyWith(staffRole: nextRole));
  }

  Future<void> deleteStaffSubAccount(String accountId) {
    return _storage.deleteAccount(accountId);
  }

  /// Looks up a matching customer car stored locally on this device.
  Future<LocalCarMatch?> lookupLocalCustomerCar(CarQrData qrData) async {
    final accounts = await _storage.loadAccounts();
    final customerAccounts =
        accounts.where((a) => a.role == AccountRole.customer).toList();

    for (final account in customerAccounts) {
      if (qrData.username.isNotEmpty &&
          account.username != qrData.username.toLowerCase()) {
        continue;
      }
      final cars = await _storage.loadCars(accountId: account.id);
      for (final car in cars) {
        if (qrData.carId.isNotEmpty && car.id == qrData.carId) {
          return LocalCarMatch(account: account, car: car);
        }
        final code = ReminderCalculator.buildCarQrCodeIdentifier(
          car,
          username: account.username,
        );
        if (qrData.code.isNotEmpty &&
            code.toUpperCase() == qrData.code.toUpperCase()) {
          return LocalCarMatch(account: account, car: car);
        }
      }
    }

    // Fallback search across all customer accounts by car code identifier.
    if (qrData.code.isNotEmpty) {
      for (final account in customerAccounts) {
        final cars = await _storage.loadCars(accountId: account.id);
        for (final car in cars) {
          final code = ReminderCalculator.buildCarQrCodeIdentifier(
            car,
            username: account.username,
          );
          if (code.toUpperCase() == qrData.code.toUpperCase()) {
            return LocalCarMatch(account: account, car: car);
          }
        }
      }
    }

    return null;
  }

  Future<RecordServiceResult> recordOilChangeService({
    required WorkshopProfile workshop,
    required UserAccount staffAccount,
    required CarQrData qrData,
    required DateTime servicedAt,
    required int odometerKm,
    required String oilBrand,
    required String oilType,
    required bool oilFilterChanged,
    required bool airFilterChanged,
    required int nextIntervalKm,
    required int nextIntervalMonths,
    String notes = '',
    double? price,
    LoyaltyRule? appliedReward,
    WorkshopServiceKind kind = WorkshopServiceKind.oilChange,
  }) async {
    final existingRecords = await loadServiceRecords(workshop.id);
    final isOil = kind.isOilChange;
    // A service that does not count keeps visit 0, like on the server.
    final countsOnCard = workshop.loyaltyAnyService || isOil;
    final completedVisits = LoyaltyEngine.countCompletedVisits(
      records: existingRecords,
      scope: workshop.loyaltyTrackingScope,
      anyService: workshop.loyaltyAnyService,
      expiryMonths: workshop.loyaltyExpiryMonths,
      carCode: qrData.code,
      carId: qrData.carId,
      customerUsername: qrData.username,
    );
    final visitNumber = countsOnCard ? completedVisits + 1 : 0;
    if (!countsOnCard) appliedReward = null;

    final localMatch = await lookupLocalCustomerCar(qrData);
    final resolvedUsername = qrData.username.isNotEmpty
        ? qrData.username
        : (localMatch?.account.username ?? '');
    final resolvedCarId =
        qrData.carId.isNotEmpty ? qrData.carId : (localMatch?.car.id ?? '');
    final resolvedCarSummary = localMatch?.car.carName ?? qrData.displayCarName;
    final resolvedPlate = qrData.plate.isNotEmpty
        ? qrData.plate
        : (localMatch?.car.plateNumber ?? '');
    final resolvedVin =
        qrData.vin.isNotEmpty ? qrData.vin : (localMatch?.car.vin ?? '');

    final now = DateTime.now();
    final record = WorkshopServiceRecord(
      id: 'wsr-${now.microsecondsSinceEpoch}',
      workshopId: workshop.id,
      customerUsername: resolvedUsername,
      carId: resolvedCarId,
      carCode: qrData.code,
      carSummary: resolvedCarSummary,
      plateNumber: resolvedPlate,
      vin: resolvedVin,
      servicedAt: servicedAt,
      odometerKm: odometerKm,
      oilBrand: isOil ? oilBrand.trim() : '',
      oilType: isOil ? oilType.trim() : '',
      oilFilterChanged: isOil && oilFilterChanged,
      airFilterChanged: airFilterChanged,
      nextIntervalKm: nextIntervalKm,
      nextIntervalMonths: nextIntervalMonths,
      notes: notes.trim(),
      price: price,
      serviceKind: kind,
      recordedByAccountId: staffAccount.id,
      recordedByUsername: staffAccount.username,
      recordedByName: staffAccount.profile.displayName,
      visitNumber: visitNumber,
      appliedRewardRuleId: appliedReward?.id ?? '',
      appliedRewardLabel: appliedReward?.rewardSummary ?? '',
    );

    await saveServiceRecords(workshop.id, [record, ...existingRecords]);

    bool syncedToCar = false;
    // Only an oil change moves the customer's next-change date.
    if (localMatch != null && isOil) {
      final cars = await _storage.loadCars(accountId: localMatch.account.id);
      final targetCar = localMatch.car;
      final newEntry = OilHistoryEntry(
        id: const Uuid().v4(),
        changedAt: servicedAt,
        odometerKm: odometerKm,
        oilBrand: oilBrand.trim(),
        oilType: oilType.trim(),
        oilFilterChanged: oilFilterChanged,
        airFilterChanged: airFilterChanged,
        notes: notes.trim(),
        workshopId: workshop.id,
        workshopName: workshop.shopName,
        workshopMapsUrl: workshop.effectiveGoogleMapsUrl,
        appliedRewardLabel: appliedReward?.rewardSummary ?? '',
        recordedByStaffName: staffAccount.profile.displayName,
      );

      final updatedCars = [
        for (final car in cars)
          if (car.id == targetCar.id)
            car.copyWith(
              lastChangeDate: servicedAt,
              lastChangeKm: odometerKm,
              currentKm:
                  odometerKm > car.currentKm ? odometerKm : car.currentKm,
              currentKmUpdatedAt: now,
              intervalKm: nextIntervalKm,
              intervalMonths: nextIntervalMonths,
              oilBrand: oilBrand.trim(),
              oilType: oilType.trim(),
              history: [newEntry, ...car.history],
            )
          else
            car,
      ];
      await _storage.saveCars(updatedCars, accountId: localMatch.account.id);
      syncedToCar = true;
    }

    return RecordServiceResult(
      record: record,
      syncedToLocalCustomerCar: syncedToCar,
    );
  }

  Future<void> ensureCertifiedWorkshopsSeeded() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_directorySeededKey) == true) return;

    final samples = WorkshopProfile.certifiedSamples();
    for (final sample in samples) {
      if (!prefs.containsKey(_profileKeyFor(sample.id))) {
        await saveWorkshopProfile(sample);
      } else {
        await _registerWorkshopId(prefs, sample.id);
      }

      if (!prefs.containsKey(_reviewsKeyFor(sample.id))) {
        final sampleReviews = WorkshopReview.defaultSamplesFor(sample.id);
        await saveWorkshopReviews(sample.id, sampleReviews);
      }

      if (!prefs.containsKey(_rulesKeyFor(sample.id))) {
        await saveLoyaltyRules(
          sample.id,
          LoyaltyRule.defaultSamples(sample.id),
        );
      }
    }

    await prefs.setBool(_directorySeededKey, true);
  }

  Future<List<WorkshopReview>> loadWorkshopReviews(String workshopId) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _reviewsKeyFor(workshopId);
    final raw = prefs.getString(key);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = decoded
              .whereType<Map<String, dynamic>>()
              .map(WorkshopReview.fromJson)
              .toList();
          parsed.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return parsed;
        }
      } catch (_) {}
      return [];
    }

    final samples = WorkshopReview.defaultSamplesFor(workshopId);
    if (samples.isNotEmpty) {
      await saveWorkshopReviews(workshopId, samples);
    }
    return samples;
  }

  Future<void> saveWorkshopReviews(
    String workshopId,
    List<WorkshopReview> reviews,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final sorted = [...reviews]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    await prefs.setString(
      _reviewsKeyFor(workshopId),
      jsonEncode(sorted.map((r) => r.toJson()).toList()),
    );
  }

  Future<List<WorkshopReview>> submitWorkshopReview(
    WorkshopReview review,
  ) async {
    final existing = await loadWorkshopReviews(review.workshopId);
    final next = <WorkshopReview>[];
    bool replaced = false;

    for (final item in existing) {
      final sameId = item.id == review.id;
      final sameAuthor = review.authorAccountId.isNotEmpty &&
          item.authorAccountId == review.authorAccountId;
      if (!replaced && (sameId || sameAuthor)) {
        next.add(review);
        replaced = true;
      } else {
        next.add(item);
      }
    }

    if (!replaced) {
      next.insert(0, review);
    }

    await saveWorkshopReviews(review.workshopId, next);
    next.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return next;
  }

  Future<List<WorkshopReview>> deleteWorkshopReview({
    required String workshopId,
    required String reviewId,
  }) async {
    final existing = await loadWorkshopReviews(workshopId);
    final next = existing.where((r) => r.id != reviewId).toList();
    await saveWorkshopReviews(workshopId, next);
    return next;
  }

  Future<List<CertifiedWorkshopItem>> loadCertifiedWorkshops() async {
    await ensureCertifiedWorkshopsSeeded();
    final prefs = await SharedPreferences.getInstance();

    final orderedIds = <String>[];
    void addUniqueId(String? id) {
      final clean = id?.trim() ?? '';
      if (clean.isNotEmpty && !orderedIds.contains(clean)) {
        orderedIds.add(clean);
      }
    }

    for (final id in await _loadDirectoryIds(prefs)) {
      addUniqueId(id);
    }

    final accounts = await _storage.loadAccounts();
    for (final account in accounts) {
      if (account.isWorkshop && account.workshopId != null) {
        addUniqueId(account.workshopId);
      }
    }

    final items = <CertifiedWorkshopItem>[];
    for (final id in orderedIds) {
      final hasSavedProfile = prefs.containsKey(_profileKeyFor(id));
      final hasWorkshopAccount =
          accounts.any((a) => a.isWorkshop && a.workshopId == id);
      if (!hasSavedProfile && !hasWorkshopAccount) continue;

      final profile = await loadWorkshopProfile(id);
      if (!profile.isCertified) continue;

      final reviews = await loadWorkshopReviews(id);
      final rules = await loadLoyaltyRules(id);
      final activeRules = rules.where((r) => r.isActive).toList();
      items.add(
        CertifiedWorkshopItem(
          profile: profile,
          reviews: reviews,
          activeRules: activeRules,
        ),
      );
    }

    items.sort((a, b) {
      final ratingCompare = b.averageRating.compareTo(a.averageRating);
      if (ratingCompare != 0) return ratingCompare;
      final countCompare = b.reviewCount.compareTo(a.reviewCount);
      if (countCompare != 0) return countCompare;
      return b.profile.createdAt.compareTo(a.profile.createdAt);
    });
    return items;
  }
}
