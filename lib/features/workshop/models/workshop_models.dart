import 'package:flutter/material.dart';
import '../../../models/oil_reminder_config.dart';
import '../../../services/reminder_calculator.dart';

enum LoyaltyTrackingScope {
  perCar,
  perCustomer;

  String get arabicLabel => switch (this) {
        LoyaltyTrackingScope.perCar => 'لكل سيارة (كود السيارة)',
        LoyaltyTrackingScope.perCustomer => 'لكل زبون (حساب العميل)',
      };

  String get shortLabel => switch (this) {
        LoyaltyTrackingScope.perCar => 'لكل سيارة',
        LoyaltyTrackingScope.perCustomer => 'لكل زبون',
      };

  static LoyaltyTrackingScope fromName(String? value) {
    return LoyaltyTrackingScope.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LoyaltyTrackingScope.perCar,
    );
  }
}

/// What a workshop did on a visit. Only oil changes move the next-change date.
enum WorkshopServiceKind {
  oilChange,
  maintenance,
  tires,
  other;

  String get arabicLabel => switch (this) {
        WorkshopServiceKind.oilChange => 'تغيير زيت',
        WorkshopServiceKind.maintenance => 'صيانة',
        WorkshopServiceKind.tires => 'إطارات',
        WorkshopServiceKind.other => 'خدمة أخرى',
      };

  /// `maintenance_logs.kind` on the server.
  String get serverName => switch (this) {
        WorkshopServiceKind.oilChange => 'oil_change',
        WorkshopServiceKind.maintenance => 'maintenance',
        WorkshopServiceKind.tires => 'tires',
        WorkshopServiceKind.other => 'other',
      };

  bool get isOilChange => this == WorkshopServiceKind.oilChange;

  static WorkshopServiceKind fromServer(String? value) =>
      WorkshopServiceKind.values.firstWhere(
        (k) => k.serverName == value || k.name == value,
        orElse: () => WorkshopServiceKind.oilChange,
      );
}

enum LoyaltyRewardType {
  percentageDiscount,
  fixedDiscount,
  freeGift;

  String get arabicLabel => switch (this) {
        LoyaltyRewardType.percentageDiscount => 'خصم بنسبة مئوية (%)',
        LoyaltyRewardType.fixedDiscount => 'خصم مبلغ ثابت',
        LoyaltyRewardType.freeGift => 'هدية أو خدمة مجانية',
      };

  static LoyaltyRewardType fromName(String? value) {
    return LoyaltyRewardType.values.firstWhere(
      (e) => e.name == value,
      orElse: () => LoyaltyRewardType.percentageDiscount,
    );
  }
}

class WorkshopProfile {
  const WorkshopProfile({
    required this.id,
    required this.shopName,
    this.ownerName = '',
    this.phoneNumber = '',
    this.city = '',
    this.address = '',
    this.workingHours = '',
    this.description = '',
    this.googleMapsUrl = '',
    this.latitude,
    this.longitude,
    this.logoBase64 = '',
    this.logoUrl = '',
    this.loyaltyTrackingScope = LoyaltyTrackingScope.perCar,
    this.loyaltyAnyService = false,
    this.loyaltyExpiryMonths,
    this.isCertified = true,
    required this.createdAt,
  });

  final String id;
  final String shopName;
  final String ownerName;
  final String phoneNumber;
  final String city;
  final String address;
  final String workingHours;
  final String description;
  final String googleMapsUrl;
  final double? latitude;
  final double? longitude;
  final String logoBase64;

  /// Public address of the logo in Supabase Storage (0010); '' if none.
  final String logoUrl;
  final LoyaltyTrackingScope loyaltyTrackingScope;

  /// True: any service is a loyalty visit; false: oil changes only.
  final bool loyaltyAnyService;

  /// Visits older than this many months drop off the card; null: never.
  final int? loyaltyExpiryMonths;
  final bool isCertified;
  final DateTime createdAt;

  String get shopInitial {
    final trimmed = shopName.trim();
    if (trimmed.isEmpty) return 'و';
    return trimmed.characters.first.toUpperCase();
  }

  String get effectiveGoogleMapsUrl {
    final raw = googleMapsUrl.trim();
    if (raw.isNotEmpty) return raw;
    if (latitude != null && longitude != null) {
      return 'https://www.google.com/maps/search/?api=1&query=$latitude,$longitude';
    }
    return '';
  }

  bool get hasLocation =>
      googleMapsUrl.trim().isNotEmpty ||
      (latitude != null && longitude != null);

  factory WorkshopProfile.demo({DateTime? now}) {
    return WorkshopProfile(
      id: 'ws-demo-1',
      shopName: 'مركز النخبة لتغيير الزيوت',
      ownerName: 'أحمد العلي',
      phoneNumber: '0912345678',
      city: 'طرابلس',
      address: 'شارع الجمهورية - بجانب محطة الوقود',
      workingHours: 'يومياً 8:30 ص - 9:00 م',
      description: 'تغيير زيوت أصلية وفلاتر وفحص دوري شامل للسيارات',
      googleMapsUrl: 'https://maps.google.com/?q=32.8872,13.1913',
      latitude: 32.8872,
      longitude: 13.1913,
      loyaltyTrackingScope: LoyaltyTrackingScope.perCar,
      isCertified: true,
      createdAt: now ?? DateTime.now(),
    );
  }

  static List<WorkshopProfile> certifiedSamples({DateTime? now}) {
    final ref = now ?? DateTime.now();
    return [
      WorkshopProfile.demo(now: ref),
      WorkshopProfile(
        id: 'ws-cert-2',
        shopName: 'مركز الأمانة للزيوت والصيانة السريعة',
        ownerName: 'محمد الفيتوري',
        phoneNumber: '0925551234',
        city: 'بنغازي',
        address: 'شارع دبي - تقاطع الفويهات',
        workingHours: 'السبت - الخميس 8:00 ص - 8:30 م',
        description: 'زيوت معتمدة عالمياً، تغيير فلاتر، وفحص مستوى السوائل',
        googleMapsUrl: 'https://maps.google.com/?q=32.1167,20.0667',
        latitude: 32.1167,
        longitude: 20.0667,
        loyaltyTrackingScope: LoyaltyTrackingScope.perCar,
        isCertified: true,
        createdAt: ref.subtract(const Duration(days: 60)),
      ),
      WorkshopProfile(
        id: 'ws-cert-3',
        shopName: 'ورشة المسار الذهبي لخدمات السيارات',
        ownerName: 'خالد المبروك',
        phoneNumber: '0918884321',
        city: 'طرابلس',
        address: 'طريق المطار - قرب جسر السواني',
        workingHours: 'يومياً 9:00 ص - 10:00 م',
        description:
            'خدمة تغيير زيت سريعة خلال 15 دقيقة مع فحص البطارية مجاناً',
        googleMapsUrl: 'https://maps.google.com/?q=32.8450,13.1680',
        latitude: 32.8450,
        longitude: 13.1680,
        loyaltyTrackingScope: LoyaltyTrackingScope.perCustomer,
        isCertified: true,
        createdAt: ref.subtract(const Duration(days: 45)),
      ),
      WorkshopProfile(
        id: 'ws-cert-4',
        shopName: 'مركز الخليج المعتمد للزيوت',
        ownerName: 'عمر الشريف',
        phoneNumber: '0943337788',
        city: 'مصراتة',
        address: 'شارع طرابلس - مقابل سوق السيارات',
        workingHours: 'السبت - الخميس 8:30 ص - 8:00 م',
        description:
            'زيوت تخليقية بالكامل للسيارات الحديثة والهجينة وبرامج ولاء مميزة',
        googleMapsUrl: 'https://maps.google.com/?q=32.3754,15.0925',
        latitude: 32.3754,
        longitude: 15.0925,
        loyaltyTrackingScope: LoyaltyTrackingScope.perCar,
        isCertified: true,
        createdAt: ref.subtract(const Duration(days: 30)),
      ),
    ];
  }

  WorkshopProfile copyWith({
    String? id,
    String? shopName,
    String? ownerName,
    String? phoneNumber,
    String? city,
    String? address,
    String? workingHours,
    String? description,
    String? googleMapsUrl,
    double? latitude,
    bool clearLatitude = false,
    double? longitude,
    bool clearLongitude = false,
    String? logoBase64,
    bool clearLogo = false,
    String? logoUrl,
    LoyaltyTrackingScope? loyaltyTrackingScope,
    bool? loyaltyAnyService,
    int? loyaltyExpiryMonths,
    bool clearLoyaltyExpiry = false,
    bool? isCertified,
    DateTime? createdAt,
  }) {
    return WorkshopProfile(
      id: id ?? this.id,
      shopName: shopName ?? this.shopName,
      ownerName: ownerName ?? this.ownerName,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      city: city ?? this.city,
      address: address ?? this.address,
      workingHours: workingHours ?? this.workingHours,
      description: description ?? this.description,
      googleMapsUrl: googleMapsUrl ?? this.googleMapsUrl,
      latitude: clearLatitude ? null : (latitude ?? this.latitude),
      longitude: clearLongitude ? null : (longitude ?? this.longitude),
      logoBase64: clearLogo ? '' : (logoBase64 ?? this.logoBase64),
      logoUrl: clearLogo ? '' : (logoUrl ?? this.logoUrl),
      loyaltyTrackingScope: loyaltyTrackingScope ?? this.loyaltyTrackingScope,
      loyaltyAnyService: loyaltyAnyService ?? this.loyaltyAnyService,
      loyaltyExpiryMonths: clearLoyaltyExpiry
          ? null
          : (loyaltyExpiryMonths ?? this.loyaltyExpiryMonths),
      isCertified: isCertified ?? this.isCertified,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'shopName': shopName,
        'ownerName': ownerName,
        'phoneNumber': phoneNumber,
        'city': city,
        'address': address,
        'workingHours': workingHours,
        'description': description,
        'googleMapsUrl': googleMapsUrl,
        'latitude': latitude,
        'longitude': longitude,
        'logoBase64': logoBase64,
        'logoUrl': logoUrl,
        'loyaltyTrackingScope': loyaltyTrackingScope.name,
        'loyaltyAnyService': loyaltyAnyService,
        'loyaltyExpiryMonths': loyaltyExpiryMonths,
        'isCertified': isCertified,
        'createdAt': createdAt.toIso8601String(),
      };

  factory WorkshopProfile.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawName = ((json['shopName'] as String?) ?? '').trim();
    return WorkshopProfile(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'ws-${now.microsecondsSinceEpoch}',
      shopName: rawName.isNotEmpty ? rawName : 'ورشة زيوت',
      ownerName: ((json['ownerName'] as String?) ?? '').trim(),
      phoneNumber: ((json['phoneNumber'] as String?) ?? '').trim(),
      city: ((json['city'] as String?) ?? '').trim(),
      address: ((json['address'] as String?) ?? '').trim(),
      workingHours: ((json['workingHours'] as String?) ?? '').trim(),
      description: ((json['description'] as String?) ?? '').trim(),
      googleMapsUrl: ((json['googleMapsUrl'] as String?) ?? '').trim(),
      latitude: (json['latitude'] as num?)?.toDouble(),
      longitude: (json['longitude'] as num?)?.toDouble(),
      logoBase64: (json['logoBase64'] as String?) ?? '',
      logoUrl: (json['logoUrl'] as String?) ?? '',
      loyaltyTrackingScope: LoyaltyTrackingScope.fromName(
        json['loyaltyTrackingScope'] as String?,
      ),
      loyaltyAnyService: json['loyaltyAnyService'] == true,
      loyaltyExpiryMonths: (json['loyaltyExpiryMonths'] as num?)?.toInt(),
      isCertified: (json['isCertified'] as bool?) ?? true,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }
}

class LoyaltyRule {
  const LoyaltyRule({
    required this.id,
    required this.workshopId,
    required this.title,
    required this.requiredVisits,
    this.isRecurring = true,
    required this.rewardType,
    this.discountValue,
    this.giftTitle = '',
    this.isActive = true,
    required this.createdAt,
  });

  final String id;
  final String workshopId;
  final String title;
  final int requiredVisits;
  final bool isRecurring;
  final LoyaltyRewardType rewardType;
  final double? discountValue;
  final String giftTitle;
  final bool isActive;
  final DateTime createdAt;

  String get rewardSummary {
    switch (rewardType) {
      case LoyaltyRewardType.percentageDiscount:
        final val = discountValue ?? 0;
        final formatted = val == val.roundToDouble()
            ? val.toInt().toString()
            : val.toString();
        return 'خصم $formatted%';
      case LoyaltyRewardType.fixedDiscount:
        final val = discountValue ?? 0;
        final formatted = val == val.roundToDouble()
            ? val.toInt().toString()
            : val.toString();
        return 'خصم $formatted د.ل';
      case LoyaltyRewardType.freeGift:
        return giftTitle.trim().isNotEmpty ? giftTitle.trim() : 'هدية مجانية';
    }
  }

  bool matchesVisitNumber(int visitNumber) {
    if (!isActive || requiredVisits <= 0 || visitNumber <= 0) return false;
    if (isRecurring) {
      return visitNumber % requiredVisits == 0;
    }
    return visitNumber == requiredVisits;
  }

  /// How many more visits (from [completedVisits]) until this rule triggers.
  /// Returns null if the rule is inactive or one-time and already passed.
  int? visitsUntilTrigger(int completedVisits) {
    if (!isActive || requiredVisits <= 0) return null;
    if (isRecurring) {
      final remainder = completedVisits % requiredVisits;
      return requiredVisits - remainder;
    }
    if (completedVisits >= requiredVisits) return null;
    return requiredVisits - completedVisits;
  }

  static List<LoyaltyRule> defaultSamples(
    String workshopId, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    return [
      LoyaltyRule(
        id: 'rule-default-5',
        workshopId: workshopId,
        title: 'خصم التغييرة الخامسة',
        requiredVisits: 5,
        isRecurring: true,
        rewardType: LoyaltyRewardType.percentageDiscount,
        discountValue: 10,
        isActive: true,
        createdAt: ref,
      ),
      LoyaltyRule(
        id: 'rule-default-3',
        workshopId: workshopId,
        title: 'هدية الزيارة الثالثة',
        requiredVisits: 3,
        isRecurring: false,
        rewardType: LoyaltyRewardType.freeGift,
        giftTitle: 'فلتر زيت مجاني',
        isActive: true,
        createdAt: ref,
      ),
    ];
  }

  LoyaltyRule copyWith({
    String? id,
    String? workshopId,
    String? title,
    int? requiredVisits,
    bool? isRecurring,
    LoyaltyRewardType? rewardType,
    double? discountValue,
    bool clearDiscountValue = false,
    String? giftTitle,
    bool? isActive,
    DateTime? createdAt,
  }) {
    return LoyaltyRule(
      id: id ?? this.id,
      workshopId: workshopId ?? this.workshopId,
      title: title ?? this.title,
      requiredVisits: requiredVisits ?? this.requiredVisits,
      isRecurring: isRecurring ?? this.isRecurring,
      rewardType: rewardType ?? this.rewardType,
      discountValue:
          clearDiscountValue ? null : (discountValue ?? this.discountValue),
      giftTitle: giftTitle ?? this.giftTitle,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'workshopId': workshopId,
        'title': title,
        'requiredVisits': requiredVisits,
        'isRecurring': isRecurring,
        'rewardType': rewardType.name,
        'discountValue': discountValue,
        'giftTitle': giftTitle,
        'isActive': isActive,
        'createdAt': createdAt.toIso8601String(),
      };

  factory LoyaltyRule.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return LoyaltyRule(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'rule-${now.microsecondsSinceEpoch}',
      workshopId: ((json['workshopId'] as String?) ?? '').trim(),
      title: ((json['title'] as String?) ?? '').trim(),
      requiredVisits:
          ((json['requiredVisits'] as num?)?.toInt() ?? 5).clamp(1, 100),
      isRecurring: (json['isRecurring'] as bool?) ?? true,
      rewardType: LoyaltyRewardType.fromName(json['rewardType'] as String?),
      discountValue: (json['discountValue'] as num?)?.toDouble(),
      giftTitle: ((json['giftTitle'] as String?) ?? '').trim(),
      isActive: (json['isActive'] as bool?) ?? true,
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }
}

class WorkshopServiceRecord {
  const WorkshopServiceRecord({
    required this.id,
    required this.workshopId,
    this.customerUsername = '',
    this.carId = '',
    required this.carCode,
    required this.carSummary,
    this.plateNumber = '',
    this.vin = '',
    required this.servicedAt,
    required this.odometerKm,
    this.oilBrand = '',
    required this.oilType,
    this.oilFilterChanged = false,
    this.airFilterChanged = false,
    this.nextIntervalKm = 5000,
    this.nextIntervalMonths = 6,
    this.notes = '',
    this.price,
    this.recordedByAccountId = '',
    this.recordedByUsername = '',
    this.recordedByName = '',
    required this.visitNumber,
    this.appliedRewardRuleId = '',
    this.appliedRewardLabel = '',
    this.serviceKind = WorkshopServiceKind.oilChange,
  });

  final String id;
  final String workshopId;
  final String customerUsername;
  final String carId;
  final String carCode;
  final String carSummary;
  final String plateNumber;
  final String vin;
  final DateTime servicedAt;
  final int odometerKm;
  final String oilBrand;
  final String oilType;
  final bool oilFilterChanged;
  final bool airFilterChanged;
  final int nextIntervalKm;
  final int nextIntervalMonths;
  final String notes;
  final double? price;
  final String recordedByAccountId;
  final String recordedByUsername;
  final String recordedByName;
  final int visitNumber;
  final String appliedRewardRuleId;
  final String appliedRewardLabel;
  final WorkshopServiceKind serviceKind;

  bool get hasAppliedReward => appliedRewardLabel.trim().isNotEmpty;

  static List<WorkshopServiceRecord> defaultDemoSamples(
    String workshopId, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    final demoCamry = OilReminderConfig.defaultSamples(now: ref).first;
    final demoCarCode = ReminderCalculator.buildCarQrCodeIdentifier(
      demoCamry,
      username: 'demo',
    );
    // Seed 4 prior visits for the demo Camry so scanning its QR immediately
    // reaches visit #5 and triggers the 10% loyalty discount alert.
    return [
      WorkshopServiceRecord(
        id: 'wsr-demo-4',
        workshopId: workshopId,
        customerUsername: 'demo',
        carId: demoCamry.id,
        carCode: demoCarCode,
        carSummary: demoCamry.carName,
        plateNumber: demoCamry.plateNumber,
        vin: demoCamry.vin,
        servicedAt: ref.subtract(const Duration(days: 45)),
        odometerKm: 97000,
        oilBrand: 'تويوتا (Toyota)',
        oilType: '0W-20',
        oilFilterChanged: true,
        airFilterChanged: false,
        notes: 'تغيير دوري مع فلتر الزيت',
        recordedByAccountId: 'acc-workshop-demo',
        recordedByUsername: 'workshop_demo',
        recordedByName: 'أحمد العلي (مدير الورشة)',
        visitNumber: 4,
      ),
      WorkshopServiceRecord(
        id: 'wsr-demo-3',
        workshopId: workshopId,
        customerUsername: 'demo',
        carId: demoCamry.id,
        carCode: demoCarCode,
        carSummary: demoCamry.carName,
        plateNumber: demoCamry.plateNumber,
        vin: demoCamry.vin,
        servicedAt: ref.subtract(const Duration(days: 135)),
        odometerKm: 92100,
        oilBrand: 'تويوتا (Toyota)',
        oilType: '0W-20',
        oilFilterChanged: true,
        airFilterChanged: true,
        recordedByAccountId: 'acc-workshop-demo',
        recordedByUsername: 'workshop_demo',
        recordedByName: 'أحمد العلي (مدير الورشة)',
        visitNumber: 3,
        appliedRewardRuleId: 'rule-default-3',
        appliedRewardLabel: 'فلتر زيت مجاني',
      ),
      WorkshopServiceRecord(
        id: 'wsr-demo-2',
        workshopId: workshopId,
        customerUsername: 'demo',
        carId: demoCamry.id,
        carCode: demoCarCode,
        carSummary: demoCamry.carName,
        plateNumber: demoCamry.plateNumber,
        vin: demoCamry.vin,
        servicedAt: ref.subtract(const Duration(days: 225)),
        odometerKm: 87000,
        oilBrand: 'تويوتا (Toyota)',
        oilType: '0W-20',
        oilFilterChanged: true,
        recordedByAccountId: 'acc-workshop-demo',
        recordedByUsername: 'workshop_demo',
        recordedByName: 'أحمد العلي (مدير الورشة)',
        visitNumber: 2,
      ),
      WorkshopServiceRecord(
        id: 'wsr-demo-1',
        workshopId: workshopId,
        customerUsername: 'demo',
        carId: demoCamry.id,
        carCode: demoCarCode,
        carSummary: demoCamry.carName,
        plateNumber: demoCamry.plateNumber,
        vin: demoCamry.vin,
        servicedAt: ref.subtract(const Duration(days: 315)),
        odometerKm: 82000,
        oilBrand: 'تويوتا (Toyota)',
        oilType: '0W-20',
        oilFilterChanged: true,
        recordedByAccountId: 'acc-workshop-demo',
        recordedByUsername: 'workshop_demo',
        recordedByName: 'أحمد العلي (مدير الورشة)',
        visitNumber: 1,
      ),
    ];
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'workshopId': workshopId,
        'customerUsername': customerUsername,
        'carId': carId,
        'carCode': carCode,
        'carSummary': carSummary,
        'plateNumber': plateNumber,
        'vin': vin,
        'servicedAt': servicedAt.toIso8601String(),
        'odometerKm': odometerKm,
        'oilBrand': oilBrand,
        'oilType': oilType,
        'oilFilterChanged': oilFilterChanged,
        'airFilterChanged': airFilterChanged,
        'nextIntervalKm': nextIntervalKm,
        'nextIntervalMonths': nextIntervalMonths,
        'notes': notes,
        'price': price,
        'recordedByAccountId': recordedByAccountId,
        'recordedByUsername': recordedByUsername,
        'recordedByName': recordedByName,
        'visitNumber': visitNumber,
        'appliedRewardRuleId': appliedRewardRuleId,
        'appliedRewardLabel': appliedRewardLabel,
        'serviceKind': serviceKind.name,
      };

  factory WorkshopServiceRecord.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    return WorkshopServiceRecord(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'wsr-${now.microsecondsSinceEpoch}',
      workshopId: ((json['workshopId'] as String?) ?? '').trim(),
      customerUsername: ((json['customerUsername'] as String?) ?? '').trim(),
      carId: ((json['carId'] as String?) ?? '').trim(),
      carCode: ((json['carCode'] as String?) ?? '').trim(),
      carSummary: ((json['carSummary'] as String?) ?? '').trim(),
      plateNumber: ((json['plateNumber'] as String?) ?? '').trim(),
      vin: ((json['vin'] as String?) ?? '').trim(),
      servicedAt:
          DateTime.tryParse((json['servicedAt'] as String?) ?? '') ?? now,
      odometerKm: (json['odometerKm'] as num?)?.toInt() ?? 0,
      oilBrand: ((json['oilBrand'] as String?) ?? '').trim(),
      oilType: ((json['oilType'] as String?) ?? '').trim(),
      oilFilterChanged: (json['oilFilterChanged'] as bool?) ?? false,
      airFilterChanged: (json['airFilterChanged'] as bool?) ?? false,
      nextIntervalKm: (json['nextIntervalKm'] as num?)?.toInt() ?? 5000,
      nextIntervalMonths: (json['nextIntervalMonths'] as num?)?.toInt() ?? 6,
      notes: ((json['notes'] as String?) ?? '').trim(),
      price: (json['price'] as num?)?.toDouble(),
      recordedByAccountId:
          ((json['recordedByAccountId'] as String?) ?? '').trim(),
      recordedByUsername:
          ((json['recordedByUsername'] as String?) ?? '').trim(),
      recordedByName: ((json['recordedByName'] as String?) ?? '').trim(),
      visitNumber: (json['visitNumber'] as num?)?.toInt() ?? 1,
      appliedRewardRuleId:
          ((json['appliedRewardRuleId'] as String?) ?? '').trim(),
      appliedRewardLabel:
          ((json['appliedRewardLabel'] as String?) ?? '').trim(),
      serviceKind:
          WorkshopServiceKind.fromServer(json['serviceKind'] as String?),
    );
  }
}

class LoyaltyEvaluationResult {
  const LoyaltyEvaluationResult({
    required this.completedVisits,
    required this.upcomingVisitNumber,
    required this.earnedRewards,
    this.nextRule,
    this.visitsUntilNextRule,
  });

  final int completedVisits;
  final int upcomingVisitNumber;
  final List<LoyaltyRule> earnedRewards;
  final LoyaltyRule? nextRule;
  final int? visitsUntilNextRule;

  bool get hasEarnedReward => earnedRewards.isNotEmpty;
}

class WorkshopCustomerSummary {
  const WorkshopCustomerSummary({
    required this.trackingKey,
    required this.customerUsername,
    required this.carId,
    required this.carCode,
    required this.carSummary,
    required this.plateNumber,
    required this.completedVisits,
    required this.lastVisitAt,
    required this.lastOdometerKm,
    required this.lastOilSummary,
    required this.earnedRewardsCount,
    required this.evaluation,
  });

  final String trackingKey;
  final String customerUsername;
  final String carId;
  final String carCode;
  final String carSummary;
  final String plateNumber;
  final int completedVisits;
  final DateTime lastVisitAt;
  final int lastOdometerKm;
  final String lastOilSummary;
  final int earnedRewardsCount;
  final LoyaltyEvaluationResult evaluation;
}

class WorkshopReview {
  const WorkshopReview({
    required this.id,
    required this.workshopId,
    this.authorAccountId = '',
    this.authorUsername = '',
    required this.authorName,
    required this.rating,
    this.comment = '',
    required this.createdAt,
  });

  final String id;
  final String workshopId;
  final String authorAccountId;
  final String authorUsername;
  final String authorName;
  final int rating;
  final String comment;
  final DateTime createdAt;

  String get authorInitial {
    final trimmed = authorName.trim();
    if (trimmed.isEmpty) return 'ع';
    return trimmed.characters.first.toUpperCase();
  }

  WorkshopReview copyWith({
    String? id,
    String? workshopId,
    String? authorAccountId,
    String? authorUsername,
    String? authorName,
    int? rating,
    String? comment,
    DateTime? createdAt,
  }) {
    return WorkshopReview(
      id: id ?? this.id,
      workshopId: workshopId ?? this.workshopId,
      authorAccountId: authorAccountId ?? this.authorAccountId,
      authorUsername: authorUsername ?? this.authorUsername,
      authorName: authorName ?? this.authorName,
      rating: (rating ?? this.rating).clamp(1, 5),
      comment: comment ?? this.comment,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'workshopId': workshopId,
        'authorAccountId': authorAccountId,
        'authorUsername': authorUsername,
        'authorName': authorName,
        'rating': rating,
        'comment': comment,
        'createdAt': createdAt.toIso8601String(),
      };

  factory WorkshopReview.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawName = ((json['authorName'] as String?) ?? '').trim();
    return WorkshopReview(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'rev-${now.microsecondsSinceEpoch}',
      workshopId: ((json['workshopId'] as String?) ?? '').trim(),
      authorAccountId: ((json['authorAccountId'] as String?) ?? '').trim(),
      authorUsername: ((json['authorUsername'] as String?) ?? '').trim(),
      authorName: rawName.isNotEmpty ? rawName : 'عميل التطبيق',
      rating: ((json['rating'] as num?)?.toInt() ?? 5).clamp(1, 5),
      comment: ((json['comment'] as String?) ?? '').trim(),
      createdAt: DateTime.tryParse((json['createdAt'] as String?) ?? '') ?? now,
    );
  }

  static List<WorkshopReview> defaultSamplesFor(
    String workshopId, {
    DateTime? now,
  }) {
    final ref = now ?? DateTime.now();
    switch (workshopId) {
      case 'ws-demo-1':
        return [
          WorkshopReview(
            id: 'rev-demo-1',
            workshopId: workshopId,
            authorUsername: 'salem_car',
            authorName: 'سالم الورفلي',
            rating: 5,
            comment: 'خدمة ممتازة وسريعة، والزيوت أصلية والأسعار واضحة.',
            createdAt: ref.subtract(const Duration(days: 3)),
          ),
          WorkshopReview(
            id: 'rev-demo-2',
            workshopId: workshopId,
            authorUsername: 'nabil_m',
            authorName: 'نبيل المصراتي',
            rating: 5,
            comment: 'تعامل راقي وتذكير دقيق بموعد الغيار القادم عبر الكود.',
            createdAt: ref.subtract(const Duration(days: 11)),
          ),
          WorkshopReview(
            id: 'rev-demo-3',
            workshopId: workshopId,
            authorUsername: 'youssef_92',
            authorName: 'يوسف الطرابلسي',
            rating: 4,
            comment: 'المكان نظيف ومرتب، أوقات الذروة تحتاج انتظار قليل.',
            createdAt: ref.subtract(const Duration(days: 22)),
          ),
        ];
      case 'ws-cert-2':
        return [
          WorkshopReview(
            id: 'rev-cert2-1',
            workshopId: workshopId,
            authorUsername: 'karim_b',
            authorName: 'كريم البرغثي',
            rating: 5,
            comment: 'أفضل مركز في بنغازي، يفحصون السوائل والفلتر مجاناً.',
            createdAt: ref.subtract(const Duration(days: 5)),
          ),
          WorkshopReview(
            id: 'rev-cert2-2',
            workshopId: workshopId,
            authorUsername: 'tareq_h',
            authorName: 'طارق الهوني',
            rating: 5,
            comment: 'دقة في المواعيد واهتمام عالي بنظافة المحرك.',
            createdAt: ref.subtract(const Duration(days: 18)),
          ),
        ];
      case 'ws-cert-3':
        return [
          WorkshopReview(
            id: 'rev-cert3-1',
            workshopId: workshopId,
            authorUsername: 'omar_k',
            authorName: 'عمر الكيلاني',
            rating: 4,
            comment: 'سرعة كبيرة في الإنجاز واستلام الفاتورة الرقمية.',
            createdAt: ref.subtract(const Duration(days: 7)),
          ),
          WorkshopReview(
            id: 'rev-cert3-2',
            workshopId: workshopId,
            authorUsername: 'adel_s',
            authorName: 'عادل السعيطي',
            rating: 5,
            comment: 'موقف سيارات واسع وطاقم فني متعاون جداً.',
            createdAt: ref.subtract(const Duration(days: 15)),
          ),
          WorkshopReview(
            id: 'rev-cert3-3',
            workshopId: workshopId,
            authorUsername: 'hussein_a',
            authorName: 'حسين الزنتاني',
            rating: 4,
            comment: 'أنصح به لتغيير زيت القير والمحرك.',
            createdAt: ref.subtract(const Duration(days: 29)),
          ),
        ];
      case 'ws-cert-4':
        return [
          WorkshopReview(
            id: 'rev-cert4-1',
            workshopId: workshopId,
            authorUsername: 'mohammed_r',
            authorName: 'محمد الرقيعي',
            rating: 5,
            comment: 'تتوفر لديهم جميع لزوجات الزيوت الأصلية للسيارات الحديثة.',
            createdAt: ref.subtract(const Duration(days: 9)),
          ),
          WorkshopReview(
            id: 'rev-cert4-2',
            workshopId: workshopId,
            authorUsername: 'walid_f',
            authorName: 'وليد الفرجاني',
            rating: 4,
            comment: 'خدمة محترمة وبرنامج ولاء ممتاز للزبائن الدائمين.',
            createdAt: ref.subtract(const Duration(days: 24)),
          ),
        ];
      default:
        return [];
    }
  }
}

class CertifiedWorkshopItem {
  const CertifiedWorkshopItem({
    required this.profile,
    this.reviews = const [],
    this.activeRules = const [],
  });

  final WorkshopProfile profile;
  final List<WorkshopReview> reviews;
  final List<LoyaltyRule> activeRules;

  int get reviewCount => reviews.length;

  double get averageRating {
    if (reviews.isEmpty) return 0;
    final total = reviews.fold<int>(0, (sum, r) => sum + r.rating);
    return total / reviews.length;
  }

  Map<int, int> get ratingDistribution {
    final counts = {5: 0, 4: 0, 3: 0, 2: 0, 1: 0};
    for (final review in reviews) {
      final star = review.rating.clamp(1, 5);
      counts[star] = (counts[star] ?? 0) + 1;
    }
    return counts;
  }

  WorkshopReview? get latestReview => reviews.isEmpty ? null : reviews.first;

  CertifiedWorkshopItem copyWith({
    WorkshopProfile? profile,
    List<WorkshopReview>? reviews,
    List<LoyaltyRule>? activeRules,
  }) {
    return CertifiedWorkshopItem(
      profile: profile ?? this.profile,
      reviews: reviews ?? this.reviews,
      activeRules: activeRules ?? this.activeRules,
    );
  }
}

/// The workshop's current subscription, as the admin recorded it (0006).
class ShopSubscription {
  const ShopSubscription({
    required this.planName,
    required this.startsOn,
    required this.expiresOn,
    this.isSuspended = false,
  });

  final String planName;
  final DateTime startsOn;
  final DateTime expiresOn;
  final bool isSuspended;

  /// Days left including today; negative once it has ended.
  int daysLeft({DateTime? now}) {
    final t = now ?? DateTime.now();
    final today = DateTime(t.year, t.month, t.day);
    final end = DateTime(expiresOn.year, expiresOn.month, expiresOn.day);
    return end.difference(today).inDays;
  }

  ShopSubscriptionStatus status({DateTime? now}) {
    if (isSuspended) return ShopSubscriptionStatus.suspended;
    final left = daysLeft(now: now);
    if (left < 0) return ShopSubscriptionStatus.expired;
    if (left <= 14) return ShopSubscriptionStatus.endingSoon;
    return ShopSubscriptionStatus.active;
  }

  static ShopSubscription? fromRow(Map<String, dynamic>? row) {
    if (row == null) return null;
    final starts = DateTime.tryParse(row['starts_on'] as String? ?? '');
    final ends = DateTime.tryParse(row['expires_on'] as String? ?? '');
    if (starts == null || ends == null) return null;
    return ShopSubscription(
      planName: row['plan_name'] as String? ?? '',
      startsOn: starts,
      expiresOn: ends,
      isSuspended: row['is_suspended'] == true,
    );
  }
}

enum ShopSubscriptionStatus {
  active,
  endingSoon,
  expired,
  suspended;

  String get arabicLabel => switch (this) {
        ShopSubscriptionStatus.active => 'نشط',
        ShopSubscriptionStatus.endingSoon => 'ينتهي قريباً',
        ShopSubscriptionStatus.expired => 'منتهٍ',
        ShopSubscriptionStatus.suspended => 'موقوف',
      };
}
