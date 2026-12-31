import 'package:uuid/uuid.dart';

class CarOptions {
  static const List<String> brands = [
    'تويوتا (Toyota)',
    'هيونداي (Hyundai)',
    'كيا (Kia)',
    'نيسان (Nissan)',
    'هوندا (Honda)',
    'مازدا (Mazda)',
    'ميتسوبيشي (Mitsubishi)',
    'سوزوكي (Suzuki)',
    'فورد (Ford)',
    'شيفروليه (Chevrolet)',
    'جي إم سي (GMC)',
    'جيب (Jeep)',
    'مرسيدس بنز (Mercedes-Benz)',
    'بي إم دبليو (BMW)',
    'أودي (Audi)',
    'فولكس فاجن (Volkswagen)',
    'رينو (Renault)',
    'بيجو (Peugeot)',
    'ستروين (Citroën)',
    'داسيا (Dacia)',
    'لكزس (Lexus)',
    'شانجان (Changan)',
    'إم جي (MG)',
    'جيلي (Geely)',
    'هافال (Haval)',
  ];

  /// Common models per make; «أخرى» stays for any other model.
  static const Map<String, List<String>> models = {
    'تويوتا (Toyota)': [
      'كورولا',
      'كامري',
      'يارس',
      'هايلكس',
      'لاند كروزر',
      'برادو',
      'راف فور',
      'هايس',
      'أفالون',
      'فورتشنر',
      'إف جي كروزر',
      'سيكويا',
      'بريوس',
      'كوستر',
    ],
    'هيونداي (Hyundai)': [
      'إلنترا',
      'أكسنت',
      'سوناتا',
      'توسان',
      'سانتا في',
      'كريتا',
      'أزيرا',
      'i10',
      'i20',
      'فيلوستر',
      'H1',
      'كونا',
      'جينيسيس',
      'أفانتي',
    ],
    'كيا (Kia)': [
      'ريو',
      'سيراتو',
      'بيكانتو',
      'أوبتيما',
      'K5',
      'سبورتاج',
      'سورينتو',
      'سول',
      'كادينزا',
      'كارنفال',
      'سيلتوس',
      'موهافي',
      'K3',
    ],
    'نيسان (Nissan)': [
      'صني',
      'سنترا',
      'ألتيما',
      'باترول',
      'إكس تريل',
      'نافارا',
      'قشقاي',
      'ماكسيما',
      'تيدا',
      'جوك',
      'أورفان',
      'باثفايندر',
    ],
    'هوندا (Honda)': [
      'سيفيك',
      'أكورد',
      'سيتي',
      'سي آر في',
      'جاز',
      'بايلوت',
      'أوديسي',
      'إتش آر في',
    ],
    'مازدا (Mazda)': [
      'مازدا 3',
      'مازدا 6',
      'مازدا 2',
      'سي إكس 5',
      'سي إكس 3',
      'سي إكس 9',
      'بي تي 50',
    ],
    'ميتسوبيشي (Mitsubishi)': [
      'لانسر',
      'باجيرو',
      'أوتلاندر',
      'ألترا',
      'إل 200',
      'إكليبس كروس',
      'أتراج',
      'ميراج',
      'ASX',
    ],
    'سوزوكي (Suzuki)': [
      'سويفت',
      'ألتو',
      'فيتارا',
      'جيمني',
      'سياز',
      'ديزاير',
      'إرتيقا',
      'سيليريو',
    ],
    'فورد (Ford)': [
      'فوكس',
      'فيوجن',
      'موستانج',
      'إكسبلورر',
      'إكسبيديشن',
      'رينجر',
      'إف 150',
      'إسكيب',
      'إيدج',
      'ترانزيت',
    ],
    'شيفروليه (Chevrolet)': [
      'كروز',
      'أفيو',
      'ماليبو',
      'كابتيفا',
      'تاهو',
      'سيلفرادو',
      'سبارك',
      'إمبالا',
      'ترافيرس',
    ],
    'جي إم سي (GMC)': [
      'يوكن',
      'سييرا',
      'أكاديا',
      'تيرين',
      'سافانا',
    ],
    'جيب (Jeep)': [
      'شيروكي',
      'جراند شيروكي',
      'رانجلر',
      'كومباس',
      'رينيجيد',
      'جلادياتور',
    ],
    'مرسيدس بنز (Mercedes-Benz)': [
      'C200',
      'C300',
      'E200',
      'E300',
      'S500',
      'A180',
      'GLA',
      'GLC',
      'GLE',
      'G-Class',
      'سبرينتر',
      'فيتو',
    ],
    'بي إم دبليو (BMW)': [
      'الفئة الثالثة',
      'الفئة الخامسة',
      'الفئة السابعة',
      'X1',
      'X3',
      'X5',
      'X6',
      'الفئة الأولى',
    ],
    'أودي (Audi)': [
      'A3',
      'A4',
      'A6',
      'A8',
      'Q3',
      'Q5',
      'Q7',
    ],
    'فولكس فاجن (Volkswagen)': [
      'جولف',
      'باسات',
      'جيتا',
      'بولو',
      'تيجوان',
      'طوارق',
      'كادي',
      'ترانسبورتر',
    ],
    'رينو (Renault)': [
      'كليو',
      'لوجان',
      'ميجان',
      'سانديرو',
      'داستر',
      'كادجار',
      'كانجو',
      'فلوانس',
    ],
    'بيجو (Peugeot)': [
      '206',
      '207',
      '208',
      '301',
      '308',
      '407',
      '508',
      '2008',
      '3008',
      '5008',
      'بارتنر',
    ],
    'ستروين (Citroën)': [
      'C3',
      'C4',
      'C5',
      'C-Elysée',
      'بيرلينجو',
      'جمبي',
    ],
    'داسيا (Dacia)': [
      'لوجان',
      'سانديرو',
      'داستر',
      'دوكر',
    ],
    'لكزس (Lexus)': [
      'ES',
      'IS',
      'LS',
      'GX',
      'LX',
      'RX',
      'NX',
    ],
    'شانجان (Changan)': [
      'ألسفين',
      'إيدو',
      'CS35',
      'CS55',
      'CS75',
      'CS85',
      'يوني-تي',
    ],
    'إم جي (MG)': [
      'MG5',
      'MG6',
      'ZS',
      'HS',
      'RX5',
      'GT',
      'MG3',
    ],
    'جيلي (Geely)': [
      'إمجراند',
      'كولراي',
      'أطلس',
      'أوكافانجو',
      'توجيلا',
      'GC6',
    ],
    'هافال (Haval)': [
      'H2',
      'H6',
      'جوليون',
      'دارجو',
      'H9',
    ],
  };

  static List<String> modelsFor(String make) => models[make.trim()] ?? const [];
}

class OilOptions {
  static const String customOption = 'أخرى';

  static const List<String> brands = [
    'تويوتا (Toyota)',
    'شل هيلكس (Shell Helix)',
    'موبيل 1 (Mobil 1)',
    'كاسترول (Castrol)',
    'توتال (TotalEnergies)',
    'بترومين (Petromin)',
    'ليكوي مولي (Liqui Moly)',
    'فوكس (Fuchs)',
    'موتول (Motul)',
    'فالفولين (Valvoline)',
    'هيونداي إكس تير (XTeer)',
    'موتوركرافت (Motorcraft)',
  ];

  static const List<String> viscosities = [
    '0W-16',
    '0W-20',
    '0W-30',
    '0W-40',
    '5W-20',
    '5W-30',
    '5W-40',
    '10W-30',
    '10W-40',
    '15W-40',
    '20W-50',
  ];
}

class OilHistoryEntry {
  const OilHistoryEntry({
    required this.id,
    required this.changedAt,
    required this.odometerKm,
    this.oilBrand = '',
    this.oilType = '',
    this.oilFilterChanged = false,
    this.airFilterChanged = false,
    this.notes = '',
    this.costLyd,
    this.receiptImagePath,
    this.workshopId = '',
    this.workshopName = '',
    this.workshopMapsUrl = '',
    this.appliedRewardLabel = '',
    this.recordedByStaffName = '',
  });

  final String id;
  final DateTime changedAt;
  final int odometerKm;
  final String oilBrand;
  final String oilType;
  final bool oilFilterChanged;
  final bool airFilterChanged;
  final String notes;
  final double? costLyd;
  final String? receiptImagePath;
  final String workshopId;
  final String workshopName;
  final String workshopMapsUrl;
  final String appliedRewardLabel;
  final String recordedByStaffName;

  Map<String, dynamic> toJson() => {
        'id': id,
        'changedAt': changedAt.toUtc().toIso8601String(),
        'odometerKm': odometerKm,
        'oilBrand': oilBrand,
        'oilType': oilType,
        'oilFilterChanged': oilFilterChanged,
        'airFilterChanged': airFilterChanged,
        'notes': notes,
        if (costLyd != null) 'costLyd': costLyd,
        if (receiptImagePath != null && receiptImagePath!.isNotEmpty)
          'receiptImagePath': receiptImagePath,
        if (workshopId.isNotEmpty) 'workshopId': workshopId,
        if (workshopName.isNotEmpty) 'workshopName': workshopName,
        if (workshopMapsUrl.isNotEmpty) 'workshopMapsUrl': workshopMapsUrl,
        if (appliedRewardLabel.isNotEmpty)
          'appliedRewardLabel': appliedRewardLabel,
        if (recordedByStaffName.isNotEmpty)
          'recordedByStaffName': recordedByStaffName,
      };

  factory OilHistoryEntry.fromJson(Map<String, dynamic> json) {
    final rawReceipt = (json['receiptImagePath'] as String?)?.trim();
    return OilHistoryEntry(
      id: (json['id'] as String?) ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      changedAt:
          DateTime.tryParse((json['changedAt'] as String?) ?? '')?.toLocal() ??
              DateTime.now(),
      odometerKm: (json['odometerKm'] as num?)?.toInt() ?? 0,
      oilBrand: (json['oilBrand'] as String?) ?? '',
      oilType: (json['oilType'] as String?) ?? '',
      oilFilterChanged: (json['oilFilterChanged'] as bool?) ?? false,
      airFilterChanged: (json['airFilterChanged'] as bool?) ?? false,
      notes: (json['notes'] as String?) ?? '',
      costLyd: (json['costLyd'] as num?)?.toDouble(),
      receiptImagePath:
          (rawReceipt != null && rawReceipt.isNotEmpty) ? rawReceipt : null,
      workshopId: (json['workshopId'] as String?) ?? '',
      workshopName: (json['workshopName'] as String?) ?? '',
      workshopMapsUrl: (json['workshopMapsUrl'] as String?) ?? '',
      appliedRewardLabel: (json['appliedRewardLabel'] as String?) ?? '',
      recordedByStaffName: (json['recordedByStaffName'] as String?) ?? '',
    );
  }
}

class OilReminderConfig {
  const OilReminderConfig({
    this.id = 'car-1',
    required this.carName,
    this.make = '',
    this.model = '',
    this.manufactureYear,
    this.vin = '',
    this.plateNumber = '',
    this.insuranceExpiryDate,
    this.inspectionExpiryDate,
    this.roadStampExpiryDate,
    required this.lastChangeDate,
    required this.lastChangeKm,
    required this.currentKm,
    required this.currentKmUpdatedAt,
    required this.intervalMonths,
    required this.intervalKm,
    required this.earlyWarningDays,
    required this.earlyWarningKm,
    required this.reminderHour,
    required this.reminderMinute,
    required this.weeklyOdometerCheckIn,
    this.oilBrand = '',
    required this.oilType,
    required this.history,
    this.odometerPhotoPath,
    this.odometerPhotoKm,
    this.qrToken,
    this.groupLabel,
  });

  final String id;
  final String carName;
  final String make;
  final String model;
  final int? manufactureYear;
  final String vin;
  final String plateNumber;
  final DateTime? insuranceExpiryDate;
  final DateTime? inspectionExpiryDate;
  final DateTime? roadStampExpiryDate;
  final DateTime lastChangeDate;
  final int lastChangeKm;
  final int currentKm;
  final DateTime currentKmUpdatedAt;
  final int intervalMonths;
  final int intervalKm;
  final int earlyWarningDays;
  final int earlyWarningKm;
  final int reminderHour;
  final int reminderMinute;
  final bool weeklyOdometerCheckIn;
  final String oilBrand;
  final String oilType;
  final List<OilHistoryEntry> history;

  /// Storage path of the photo taken with the reading [odometerPhotoKm];
  /// sent with that reading only.
  final String? odometerPhotoPath;
  final int? odometerPhotoKm;

  /// The car's opaque QR code on the server (e.g. ADD-7KQ4-M2XP, 0014);
  /// null until the car has been synced.
  final String? qrToken;

  /// A fleet's department or branch («فرع بنغازي»); null when never set,
  /// so cars of people who never use it send nothing new to the server.
  final String? groupLabel;

  /// The photo of the current reading, if it has one.
  String? get currentOdometerPhoto =>
      odometerPhotoKm == currentKm ? odometerPhotoPath : null;

  /// No car reaches this; anything above is a typing slip.
  static const int maxOdometerKm = 2000000;

  /// Arabic error for an odometer field, or null when it is valid.
  static String? odometerError(String? raw) {
    final v = int.tryParse((raw ?? '').trim());
    if (v == null || v < 0) return 'أدخل رقماً صحيحاً';
    if (v > maxOdometerKm) return 'رقم كبير جداً، راجعه (الحد 2,000,000 كم)';
    return null;
  }

  /// The make list shows «هيونداي (Hyundai)» to help pick; names keep only
  /// the Arabic: «هيونداي إلنترا 2019».
  static String cleanCarName(String name) => name
      .replaceAll(RegExp(r'\s*\([A-Za-z][A-Za-z .&\-]*\)'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();

  static String composeCarName({
    required String make,
    required String model,
    int? manufactureYear,
  }) {
    final arabicMake = cleanCarName(make);
    final parts = [
      if (arabicMake.isNotEmpty) arabicMake,
      if (model.trim().isNotEmpty) model.trim(),
      if (manufactureYear != null) '$manufactureYear',
    ];
    return parts.join(' ');
  }

  String get makeModelYearSummary => composeCarName(
        make: make,
        model: model,
        manufactureYear: manufactureYear,
      );

  bool get hasDocumentDates =>
      insuranceExpiryDate != null ||
      inspectionExpiryDate != null ||
      roadStampExpiryDate != null;

  String get lastFilledOilBrand {
    if (oilBrand.trim().isNotEmpty) return oilBrand.trim();
    if (history.isNotEmpty) return history.first.oilBrand.trim();
    return '';
  }

  String get lastFilledOilType {
    if (oilType.trim().isNotEmpty) return oilType.trim();
    if (history.isNotEmpty) return history.first.oilType.trim();
    return '';
  }

  factory OilReminderConfig.initial({DateTime? now, String? id}) {
    final today = now ?? DateTime.now();
    return OilReminderConfig(
      id: id ?? const Uuid().v4(),
      carName: 'سيارتي',
      make: '',
      model: '',
      manufactureYear: null,
      vin: '',
      plateNumber: '',
      insuranceExpiryDate: null,
      inspectionExpiryDate: null,
      roadStampExpiryDate: null,
      lastChangeDate: today,
      lastChangeKm: 100000,
      currentKm: 100000,
      currentKmUpdatedAt: today,
      intervalMonths: 6,
      intervalKm: 5000,
      earlyWarningDays: 7,
      earlyWarningKm: 500,
      reminderHour: 9,
      reminderMinute: 0,
      weeklyOdometerCheckIn: true,
      oilBrand: '',
      oilType: '5W-30',
      history: const [],
    );
  }

  /// Default pre-populated cars showcasing the latest vehicle, document,
  /// oil, and service history fields on first launch.
  static List<OilReminderConfig> defaultSamples({DateTime? now}) {
    final ref = now ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);

    final camryLastChange = today.subtract(const Duration(days: 45));
    final camryOlderChange = today.subtract(const Duration(days: 195));
    final elantraLastChange = today.subtract(const Duration(days: 140));

    return [
      OilReminderConfig(
        id: 'car-default-1',
        carName: composeCarName(
          make: 'تويوتا (Toyota)',
          model: 'كامري',
          manufactureYear: 2023,
        ),
        make: 'تويوتا (Toyota)',
        model: 'كامري',
        manufactureYear: 2023,
        vin: '4T1B11HK7PU123456',
        plateNumber: 'أ ب ج 1234',
        insuranceExpiryDate: today.add(const Duration(days: 120)),
        inspectionExpiryDate: today.add(const Duration(days: 22)),
        roadStampExpiryDate: today.add(const Duration(days: 90)),
        lastChangeDate: camryLastChange,
        lastChangeKm: 97000,
        currentKm: 100000,
        currentKmUpdatedAt: today.subtract(const Duration(days: 3)),
        intervalMonths: 6,
        intervalKm: 5000,
        earlyWarningDays: 7,
        earlyWarningKm: 500,
        reminderHour: 9,
        reminderMinute: 0,
        weeklyOdometerCheckIn: true,
        oilBrand: 'تويوتا (Toyota)',
        oilType: '0W-20',
        history: [
          OilHistoryEntry(
            id: 'hist-default-1a',
            changedAt: camryLastChange,
            odometerKm: 97000,
            oilBrand: 'تويوتا (Toyota)',
            oilType: '0W-20',
            oilFilterChanged: true,
            airFilterChanged: false,
            notes: 'تغيير دوري مع فلتر الزيت الأصلي',
          ),
          OilHistoryEntry(
            id: 'hist-default-1b',
            changedAt: camryOlderChange,
            odometerKm: 92100,
            oilBrand: 'تويوتا (Toyota)',
            oilType: '0W-20',
            oilFilterChanged: true,
            airFilterChanged: true,
            notes: 'صيانة شاملة وتبديل فلاتر الزيت والهواء',
          ),
        ],
      ),
      OilReminderConfig(
        id: 'car-default-2',
        carName: composeCarName(
          make: 'هيونداي (Hyundai)',
          model: 'إلنترا',
          manufactureYear: 2021,
        ),
        make: 'هيونداي (Hyundai)',
        model: 'إلنترا',
        manufactureYear: 2021,
        vin: 'KMHD84LF9MU654321',
        plateNumber: 'د هـ و 5678',
        insuranceExpiryDate: today.add(const Duration(days: 45)),
        inspectionExpiryDate: today.add(const Duration(days: 180)),
        roadStampExpiryDate: today.subtract(const Duration(days: 5)),
        lastChangeDate: elantraLastChange,
        lastChangeKm: 60000,
        currentKm: 64650,
        currentKmUpdatedAt: today.subtract(const Duration(days: 1)),
        intervalMonths: 6,
        intervalKm: 5000,
        earlyWarningDays: 7,
        earlyWarningKm: 500,
        reminderHour: 9,
        reminderMinute: 0,
        weeklyOdometerCheckIn: true,
        oilBrand: 'شل هيلكس (Shell Helix)',
        oilType: '5W-30',
        history: [
          OilHistoryEntry(
            id: 'hist-default-2a',
            changedAt: elantraLastChange,
            odometerKm: 60000,
            oilBrand: 'شل هيلكس (Shell Helix)',
            oilType: '5W-30',
            oilFilterChanged: true,
            airFilterChanged: false,
            notes: 'تغيير زيت المحرك وفلتر الزيت',
          ),
        ],
      ),
    ];
  }

  OilReminderConfig copyWith({
    String? id,
    String? carName,
    String? make,
    String? model,
    int? manufactureYear,
    bool clearManufactureYear = false,
    String? vin,
    String? plateNumber,
    DateTime? insuranceExpiryDate,
    bool clearInsuranceExpiryDate = false,
    DateTime? inspectionExpiryDate,
    bool clearInspectionExpiryDate = false,
    DateTime? roadStampExpiryDate,
    bool clearRoadStampExpiryDate = false,
    DateTime? lastChangeDate,
    int? lastChangeKm,
    int? currentKm,
    DateTime? currentKmUpdatedAt,
    int? intervalMonths,
    int? intervalKm,
    int? earlyWarningDays,
    int? earlyWarningKm,
    int? reminderHour,
    int? reminderMinute,
    bool? weeklyOdometerCheckIn,
    String? oilBrand,
    String? oilType,
    List<OilHistoryEntry>? history,
    String? odometerPhotoPath,
    int? odometerPhotoKm,
    String? qrToken,
    String? groupLabel,
  }) {
    return OilReminderConfig(
      id: id ?? this.id,
      carName: carName ?? this.carName,
      make: make ?? this.make,
      model: model ?? this.model,
      manufactureYear: clearManufactureYear
          ? null
          : (manufactureYear ?? this.manufactureYear),
      vin: vin ?? this.vin,
      plateNumber: plateNumber ?? this.plateNumber,
      insuranceExpiryDate: clearInsuranceExpiryDate
          ? null
          : (insuranceExpiryDate ?? this.insuranceExpiryDate),
      inspectionExpiryDate: clearInspectionExpiryDate
          ? null
          : (inspectionExpiryDate ?? this.inspectionExpiryDate),
      roadStampExpiryDate: clearRoadStampExpiryDate
          ? null
          : (roadStampExpiryDate ?? this.roadStampExpiryDate),
      lastChangeDate: lastChangeDate ?? this.lastChangeDate,
      lastChangeKm: lastChangeKm ?? this.lastChangeKm,
      currentKm: currentKm ?? this.currentKm,
      currentKmUpdatedAt: currentKmUpdatedAt ?? this.currentKmUpdatedAt,
      intervalMonths: intervalMonths ?? this.intervalMonths,
      intervalKm: intervalKm ?? this.intervalKm,
      earlyWarningDays: earlyWarningDays ?? this.earlyWarningDays,
      earlyWarningKm: earlyWarningKm ?? this.earlyWarningKm,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
      weeklyOdometerCheckIn:
          weeklyOdometerCheckIn ?? this.weeklyOdometerCheckIn,
      oilBrand: oilBrand ?? this.oilBrand,
      oilType: oilType ?? this.oilType,
      history: history ?? this.history,
      odometerPhotoPath: odometerPhotoPath ?? this.odometerPhotoPath,
      odometerPhotoKm: odometerPhotoKm ?? this.odometerPhotoKm,
      qrToken: qrToken ?? this.qrToken,
      groupLabel: groupLabel ?? this.groupLabel,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'carName': carName,
        'make': make,
        'model': model,
        'manufactureYear': manufactureYear,
        'vin': vin,
        'plateNumber': plateNumber,
        'insuranceExpiryDate': insuranceExpiryDate?.toUtc().toIso8601String(),
        'inspectionExpiryDate': inspectionExpiryDate?.toUtc().toIso8601String(),
        'roadStampExpiryDate': roadStampExpiryDate?.toUtc().toIso8601String(),
        'lastChangeDate': lastChangeDate.toUtc().toIso8601String(),
        'lastChangeKm': lastChangeKm,
        'currentKm': currentKm,
        'currentKmUpdatedAt': currentKmUpdatedAt.toUtc().toIso8601String(),
        'intervalMonths': intervalMonths,
        'intervalKm': intervalKm,
        'earlyWarningDays': earlyWarningDays,
        'earlyWarningKm': earlyWarningKm,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
        'weeklyOdometerCheckIn': weeklyOdometerCheckIn,
        'oilBrand': oilBrand,
        'oilType': oilType,
        'history': history.map((e) => e.toJson()).toList(),
        if (odometerPhotoPath != null) 'odometerPhotoPath': odometerPhotoPath,
        if (odometerPhotoKm != null) 'odometerPhotoKm': odometerPhotoKm,
        if (qrToken != null) 'qrToken': qrToken,
        if (groupLabel != null) 'groupLabel': groupLabel,
      };

  factory OilReminderConfig.fromJson(Map<String, dynamic> json) {
    final now = DateTime.now();
    final rawHistory = (json['history'] as List<dynamic>?) ?? const [];
    final make = ((json['make'] as String?) ?? '').trim();
    final model = ((json['model'] as String?) ?? '').trim();
    final manufactureYear = (json['manufactureYear'] as num?)?.toInt();
    final rawCarName = ((json['carName'] as String?) ?? '').trim();
    final composed = composeCarName(
      make: make,
      model: model,
      manufactureYear: manufactureYear,
    );
    return OilReminderConfig(
      id: (json['id'] as String?)?.trim().isNotEmpty == true
          ? (json['id'] as String).trim()
          : 'car-${now.microsecondsSinceEpoch}',
      carName: rawCarName.isNotEmpty
          ? cleanCarName(rawCarName)
          : (composed.isNotEmpty ? composed : 'سيارتي'),
      make: make,
      model: model,
      manufactureYear: manufactureYear,
      vin: ((json['vin'] as String?) ?? '').trim(),
      plateNumber: ((json['plateNumber'] as String?) ?? '').trim(),
      insuranceExpiryDate:
          DateTime.tryParse((json['insuranceExpiryDate'] as String?) ?? '')
              ?.toLocal(),
      inspectionExpiryDate:
          DateTime.tryParse((json['inspectionExpiryDate'] as String?) ?? '')
              ?.toLocal(),
      roadStampExpiryDate:
          DateTime.tryParse((json['roadStampExpiryDate'] as String?) ?? '')
              ?.toLocal(),
      lastChangeDate:
          DateTime.tryParse((json['lastChangeDate'] as String?) ?? '')
                  ?.toLocal() ??
              now,
      lastChangeKm: (json['lastChangeKm'] as num?)?.toInt() ?? 100000,
      currentKm: (json['currentKm'] as num?)?.toInt() ?? 100000,
      currentKmUpdatedAt:
          DateTime.tryParse((json['currentKmUpdatedAt'] as String?) ?? '')
                  ?.toLocal() ??
              now,
      intervalMonths:
          ((json['intervalMonths'] as num?)?.toInt() ?? 6).clamp(1, 36),
      intervalKm:
          ((json['intervalKm'] as num?)?.toInt() ?? 5000).clamp(500, 50000),
      earlyWarningDays:
          ((json['earlyWarningDays'] as num?)?.toInt() ?? 7).clamp(0, 60),
      earlyWarningKm:
          ((json['earlyWarningKm'] as num?)?.toInt() ?? 500).clamp(0, 5000),
      reminderHour: ((json['reminderHour'] as num?)?.toInt() ?? 9).clamp(0, 23),
      reminderMinute:
          ((json['reminderMinute'] as num?)?.toInt() ?? 0).clamp(0, 59),
      weeklyOdometerCheckIn: (json['weeklyOdometerCheckIn'] as bool?) ?? true,
      oilBrand: (json['oilBrand'] as String?) ?? '',
      oilType: (json['oilType'] as String?) ?? '5W-30',
      history: rawHistory
          .whereType<Map<String, dynamic>>()
          .map(OilHistoryEntry.fromJson)
          .toList(),
      odometerPhotoPath: json['odometerPhotoPath'] as String?,
      odometerPhotoKm: (json['odometerPhotoKm'] as num?)?.toInt(),
      qrToken: json['qrToken'] as String?,
      groupLabel: json['groupLabel'] as String?,
    );
  }
}
