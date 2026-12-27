import 'dart:convert';
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';

enum ReminderUrgency { ok, soon, overdue }

enum DueTrigger { date, mileage, both }

enum DocumentExpiryStatus { valid, expiringSoon, expired }

class CustomReminderStatus {
  const CustomReminderStatus({
    required this.urgency,
    this.daysRemaining,
    this.kmRemaining,
    this.dueTrigger,
    this.earlyWarningDate,
  });

  final ReminderUrgency urgency;
  final int? daysRemaining;
  final int? kmRemaining;
  final DueTrigger? dueTrigger;
  final DateTime? earlyWarningDate;
}

class DocumentValidityInfo {
  const DocumentValidityInfo({
    required this.expiryDate,
    required this.daysRemaining,
    required this.status,
  });

  final DateTime expiryDate;
  final int daysRemaining;
  final DocumentExpiryStatus status;
}

/// Today's odometer: the latest reading, or an estimate from daily driving.
class OdometerEstimate {
  const OdometerEstimate({
    required this.km,
    this.dailyKm,
    this.isEstimate = false,
  });

  final int km;
  final double? dailyKm;

  /// True when [km] is projected; the screen shows «تقريبي».
  final bool isEstimate;
}

class ReminderStatus {
  const ReminderStatus({
    required this.nextDueDate,
    required this.nextDueKm,
    required this.daysRemaining,
    required this.kmRemaining,
    required this.dateProgress,
    required this.kmProgress,
    required this.urgency,
    required this.trigger,
    required this.earlyWarningDate,
  });

  final DateTime nextDueDate;
  final int nextDueKm;
  final int daysRemaining;
  final int kmRemaining;
  final double dateProgress;
  final double kmProgress;
  final ReminderUrgency urgency;
  final DueTrigger trigger;
  final DateTime earlyWarningDate;
}

class CarQrData {
  const CarQrData({
    required this.code,
    this.username = '',
    this.carId = '',
    this.make = '',
    this.model = '',
    this.year,
    this.plate = '',
    this.vin = '',
    this.token = '',
  });

  /// Opaque server code (ADD-XXXX-XXXX); the workshop resolves it online.
  final String token;
  bool get isToken => token.isNotEmpty;

  final String code;
  final String username;
  final String carId;
  final String make;
  final String model;
  final int? year;
  final String plate;
  final String vin;

  String get displayCarName {
    final composed = OilReminderConfig.composeCarName(
      make: make,
      model: model,
      manufactureYear: year,
    );
    if (composed.isNotEmpty) return composed;
    if (plate.isNotEmpty) return 'سيارة ($plate)';
    return code;
  }
}

class ReminderCalculator {
  static const List<String> _arabicMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Adds [months] to [date] while clamping the day to the target month's
  /// last valid day (for example, Jan 31 + 1 month => Feb 28/29).
  static DateTime addMonths(DateTime date, int months) {
    final totalMonths = (date.year * 12 + (date.month - 1)) + months;
    final targetYear = totalMonths ~/ 12;
    final targetMonth = (totalMonths % 12) + 1;
    final lastDayOfTargetMonth = DateTime(targetYear, targetMonth + 1, 0).day;
    final targetDay =
        date.day > lastDayOfTargetMonth ? lastDayOfTargetMonth : date.day;
    return DateTime(targetYear, targetMonth, targetDay);
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Whole calendar days from [from] to [to]. Uses UTC dates so a daylight-saving
  /// change between them (a 23-hour day) does not drop a day.
  static int _daysBetween(DateTime from, DateTime to) =>
      DateTime.utc(to.year, to.month, to.day)
          .difference(DateTime.utc(from.year, from.month, from.day))
          .inDays;

  /// Estimates today's odometer from the car's average daily driving.
  ///
  /// The average comes from the car's own readings: the oil changes in its
  /// history, the last change and the latest odometer update, at least a
  /// week apart. The latest reading is used as it is when it is under a week
  /// old, or when the driving is unknown. Otherwise the estimate is shown with
  /// «تقريبي» until the owner updates the odometer.
  static OdometerEstimate estimateOdometer(
    OilReminderConfig config, {
    DateTime? now,
  }) {
    final today = _dateOnly(now ?? DateTime.now());
    final readings = <(DateTime, int)>[
      for (final e in config.history) (_dateOnly(e.changedAt), e.odometerKm),
      (_dateOnly(config.lastChangeDate), config.lastChangeKm),
      (_dateOnly(config.currentKmUpdatedAt), config.currentKm),
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    final first = readings.first;
    final last = readings.last;
    final spanDays = _daysBetween(first.$1, last.$1);
    final spanKm = last.$2 - first.$2;
    final daily = spanDays >= 7 && spanKm > 0 ? spanKm / spanDays : null;

    final staleDays = _daysBetween(_dateOnly(config.currentKmUpdatedAt), today);
    if (daily == null || staleDays < 7) {
      return OdometerEstimate(km: config.currentKm, dailyKm: daily);
    }
    return OdometerEstimate(
      km: config.currentKm + (daily * staleDays).round(),
      dailyKm: daily,
      isEstimate: true,
    );
  }

  static ReminderStatus evaluate(OilReminderConfig config, {DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final lastDate = _dateOnly(config.lastChangeDate);
    final nextDueDate = addMonths(lastDate, config.intervalMonths);
    final nextDueKm = config.lastChangeKm + config.intervalKm;

    final totalDays = _daysBetween(lastDate, nextDueDate);
    final elapsedDays = _daysBetween(lastDate, today);
    final daysRemaining = _daysBetween(today, nextDueDate);

    final distanceDriven = config.currentKm - config.lastChangeKm;
    final kmRemaining = nextDueKm - config.currentKm;

    final double dateProgress =
        totalDays <= 0 ? 1.0 : (elapsedDays / totalDays).clamp(0.0, 1.0);
    final double kmProgress = config.intervalKm <= 0
        ? 1.0
        : (distanceDriven / config.intervalKm).clamp(0.0, 1.0);

    final bool dateOverdue = daysRemaining <= 0;
    final bool kmOverdue = kmRemaining <= 0;
    final bool dateSoon =
        !dateOverdue && daysRemaining <= config.earlyWarningDays;
    final bool kmSoon = !kmOverdue && kmRemaining <= config.earlyWarningKm;

    final resolved = _resolveUrgencyAndTrigger(
      dateOverdue: dateOverdue,
      kmOverdue: kmOverdue,
      dateSoon: dateSoon,
      kmSoon: kmSoon,
      fallbackTrigger:
          dateProgress >= kmProgress ? DueTrigger.date : DueTrigger.mileage,
    );

    final earlyWarningDate =
        nextDueDate.subtract(Duration(days: config.earlyWarningDays));

    return ReminderStatus(
      nextDueDate: nextDueDate,
      nextDueKm: nextDueKm,
      daysRemaining: daysRemaining,
      kmRemaining: kmRemaining,
      dateProgress: dateProgress,
      kmProgress: kmProgress,
      urgency: resolved.urgency,
      trigger: resolved.trigger,
      earlyWarningDate: earlyWarningDate,
    );
  }

  static ({ReminderUrgency urgency, DueTrigger trigger})
      _resolveUrgencyAndTrigger({
    required bool dateOverdue,
    required bool kmOverdue,
    required bool dateSoon,
    required bool kmSoon,
    required DueTrigger fallbackTrigger,
  }) {
    if (dateOverdue || kmOverdue) {
      final trigger = (dateOverdue && kmOverdue)
          ? DueTrigger.both
          : (dateOverdue ? DueTrigger.date : DueTrigger.mileage);
      return (urgency: ReminderUrgency.overdue, trigger: trigger);
    }
    if (dateSoon || kmSoon) {
      final trigger = (dateSoon && kmSoon)
          ? DueTrigger.both
          : (dateSoon ? DueTrigger.date : DueTrigger.mileage);
      return (urgency: ReminderUrgency.soon, trigger: trigger);
    }
    return (urgency: ReminderUrgency.ok, trigger: fallbackTrigger);
  }

  static CustomReminderStatus evaluateCustomReminder(
    CustomReminder reminder, {
    OilReminderConfig? car,
    DateTime? now,
  }) {
    final today = _dateOnly(now ?? DateTime.now());

    int? daysRemaining;
    DateTime? earlyWarningDate;
    if (reminder.usesDate && reminder.targetDate != null) {
      final target = _dateOnly(reminder.targetDate!);
      daysRemaining = _daysBetween(today, target);
      earlyWarningDate =
          target.subtract(Duration(days: reminder.earlyWarningDays));
    }

    int? kmRemaining;
    if (reminder.usesMileage && reminder.targetKm != null && car != null) {
      kmRemaining = reminder.targetKm! - car.currentKm;
    }

    if (reminder.isCompleted) {
      return CustomReminderStatus(
        urgency: ReminderUrgency.ok,
        daysRemaining: daysRemaining,
        kmRemaining: kmRemaining,
        earlyWarningDate: earlyWarningDate,
      );
    }

    final dateOverdue = daysRemaining != null && daysRemaining <= 0;
    final kmOverdue = kmRemaining != null && kmRemaining <= 0;
    final dateSoon = daysRemaining != null &&
        !dateOverdue &&
        daysRemaining <= reminder.earlyWarningDays;
    final kmSoon = kmRemaining != null &&
        !kmOverdue &&
        kmRemaining <= reminder.earlyWarningKm;

    final fallbackTrigger = switch (reminder.trigger) {
      CustomReminderTrigger.mileage => DueTrigger.mileage,
      CustomReminderTrigger.date => DueTrigger.date,
      CustomReminderTrigger.both => DueTrigger.both,
    };

    final resolved = _resolveUrgencyAndTrigger(
      dateOverdue: dateOverdue,
      kmOverdue: kmOverdue,
      dateSoon: dateSoon,
      kmSoon: kmSoon,
      fallbackTrigger: fallbackTrigger,
    );

    return CustomReminderStatus(
      urgency: resolved.urgency,
      daysRemaining: daysRemaining,
      kmRemaining: kmRemaining,
      dueTrigger: resolved.trigger,
      earlyWarningDate: earlyWarningDate,
    );
  }

  static DocumentValidityInfo evaluateDocumentValidity(
    DateTime expiryDate, {
    DateTime? now,
    int warningDays = 30,
  }) {
    final today = _dateOnly(now ?? DateTime.now());
    final expiry = _dateOnly(expiryDate);
    final daysRemaining = _daysBetween(today, expiry);

    final DocumentExpiryStatus status;
    if (daysRemaining < 0) {
      status = DocumentExpiryStatus.expired;
    } else if (daysRemaining <= warningDays) {
      status = DocumentExpiryStatus.expiringSoon;
    } else {
      status = DocumentExpiryStatus.valid;
    }

    return DocumentValidityInfo(
      expiryDate: expiry,
      daysRemaining: daysRemaining,
      status: status,
    );
  }

  static int _imul32(int a, int b) {
    final aLo = a & 0xFFFF;
    final aHi = (a >>> 16) & 0xFFFF;
    final bLo = b & 0xFFFF;
    final bHi = (b >>> 16) & 0xFFFF;
    final lo = aLo * bLo;
    final mid = ((aHi * bLo) + (aLo * bHi)) & 0xFFFF;
    return (lo + (mid << 16)) & 0xFFFFFFFF;
  }

  /// Generates a deterministic, unique fingerprint code combining [username],
  /// the car's [id], and its basic info (make, model, year, plate, vin).
  static String buildCarQrCodeIdentifier(
    OilReminderConfig config, {
    required String username,
  }) {
    final normalizedUser = username.trim().toLowerCase();
    final id = config.id.trim();
    final make = config.make.trim();
    final model = config.model.trim();
    final year = config.manufactureYear?.toString() ?? '';
    final plate = config.plateNumber.trim().toUpperCase();
    final vin = config.vin.trim().toUpperCase();

    final canonical = '$normalizedUser|$id|$make|$model|$year|$plate|$vin';

    int hashA = 0x811C9DC5;
    int hashB = 0x9E3779B9;
    for (final unit in canonical.codeUnits) {
      hashA = _imul32(hashA ^ unit, 0x01000193);
      hashB = _imul32(hashB ^ (unit + 31), 0x01000193);
    }

    final partA = hashA.toRadixString(36).toUpperCase().padLeft(6, '0');
    final partB = hashB.toRadixString(36).toUpperCase().padLeft(6, '0');
    final fingerprint =
        '${partA.substring(partA.length - 6)}${partB.substring(partB.length - 6)}';
    return year.isNotEmpty ? 'CAR-$year-$fingerprint' : 'CAR-$fingerprint';
  }

  /// Builds the full QR code payload including [username], car [id], basic car
  /// details, and the deterministic unique code identifier.
  static String buildCarQrPayload(
    OilReminderConfig config, {
    required String username,
  }) {
    final data = <String, dynamic>{
      'username': username.trim(),
      'carId': config.id.trim(),
      'make': config.make.trim(),
      'model': config.model.trim(),
      if (config.manufactureYear != null) 'year': config.manufactureYear,
      if (config.plateNumber.trim().isNotEmpty)
        'plate': config.plateNumber.trim(),
      if (config.vin.trim().isNotEmpty) 'vin': config.vin.trim(),
      'code': buildCarQrCodeIdentifier(config, username: username),
    };
    return jsonEncode(data);
  }

  /// Parses either the JSON QR payload generated by [buildCarQrPayload] or a
  /// standalone car code identifier (`CAR-...`). Returns null if invalid.
  /// ADD-XXXX-XXXX, the opaque code of migration 0014.
  static final RegExp carQrTokenPattern =
      RegExp(r'^ADD-[A-Z0-9]{4}-[A-Z0-9]{4}$');

  /// [raw] normalised to a car QR token, or null if it is not one.
  static String? normalizeCarQrToken(String raw) {
    final t = raw.trim().toUpperCase().replaceAll(RegExp(r'\s'), '');
    return carQrTokenPattern.hasMatch(t) ? t : null;
  }

  static CarQrData? parseCarQrPayload(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final token = normalizeCarQrToken(trimmed);
    if (token != null) return CarQrData(code: token, token: token);

    if (trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is Map<String, dynamic>) {
          final code = ((decoded['code'] as String?) ?? '').trim();
          final username = ((decoded['username'] as String?) ?? '').trim();
          final carId = ((decoded['carId'] as String?) ?? '').trim();
          final make = ((decoded['make'] as String?) ?? '').trim();
          final model = ((decoded['model'] as String?) ?? '').trim();
          final year = (decoded['year'] as num?)?.toInt();
          final plate = ((decoded['plate'] as String?) ?? '').trim();
          final vin = ((decoded['vin'] as String?) ?? '').trim();

          if (code.isEmpty && carId.isEmpty && plate.isEmpty) {
            return null;
          }
          return CarQrData(
            code: code.isNotEmpty ? code : carId,
            username: username.toLowerCase(),
            carId: carId,
            make: make,
            model: model,
            year: year,
            plate: plate,
            vin: vin,
          );
        }
      } catch (_) {
        return null;
      }
    }

    final upper = trimmed.toUpperCase();
    if (upper.startsWith('CAR-') && upper.length >= 10) {
      return CarQrData(code: upper);
    }

    return null;
  }

  static String formatArabicDate(DateTime date) {
    final monthName = _arabicMonths[date.month - 1];
    return '${date.day} $monthName ${date.year}';
  }

  static String formatNumber(int value) {
    final isNegative = value < 0;
    final digits = value.abs().toString();
    final buffer = StringBuffer();
    for (int i = 0; i < digits.length; i++) {
      final reverseIndex = digits.length - i;
      if (i > 0 && reverseIndex % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return isNegative ? '-${buffer.toString()}' : buffer.toString();
  }

  static String formatTime(int hour, int minute) {
    final period = hour >= 12 ? 'م' : 'ص';
    final displayHour = hour % 12 == 0 ? 12 : hour % 12;
    final minStr = minute.toString().padLeft(2, '0');
    return '$displayHour:$minStr $period';
  }

  static String formatOilSummary(String oilBrand, String oilType) {
    final brand = oilBrand.trim();
    final type = oilType.trim();
    if (brand.isNotEmpty && type.isNotEmpty) {
      return '$brand • $type';
    }
    if (brand.isNotEmpty) return brand;
    return type;
  }

  static String _icsDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$y$m${d}T$h${min}00';
  }

  static String _escapeIcsText(String text) {
    return text
        .replaceAll('\\', '\\\\')
        .replaceAll('\n', '\\n')
        .replaceAll(',', '\\,')
        .replaceAll(';', '\\;');
  }

  /// Generates an RFC 5545 `.ics` calendar event with built-in alarm triggers.
  static String buildIcsContent(
    OilReminderConfig config,
    ReminderStatus status, {
    DateTime? now,
  }) {
    final generatedAt = now ?? DateTime.now();
    final start = DateTime(
      status.nextDueDate.year,
      status.nextDueDate.month,
      status.nextDueDate.day,
      config.reminderHour,
      config.reminderMinute,
    );
    final end = start.add(const Duration(hours: 1));
    final uid =
        'oil-reminder-${generatedAt.millisecondsSinceEpoch}@oilreminder.local';

    final oilSummary = formatOilSummary(config.oilBrand, config.oilType);
    final oilInfo = oilSummary.isEmpty ? '' : ' ($oilSummary)';
    final summary = _escapeIcsText('موعد تغيير زيت ${config.carName}$oilInfo');
    final description = _escapeIcsText(
      'تذكير تغيير زيت ${config.carName}\n'
      'العداد المستهدف: ${formatNumber(status.nextDueKm)} كم\n'
      'آخر تغيير: ${formatArabicDate(config.lastChangeDate)} عند ${formatNumber(config.lastChangeKm)} كم\n'
      'نوع الزيت: ${oilSummary.isEmpty ? "غير محدد" : oilSummary}',
    );

    final lines = <String>[
      'BEGIN:VCALENDAR',
      'VERSION:2.0',
      'PRODID:-//Oil Reminder App//AR',
      'CALSCALE:GREGORIAN',
      'METHOD:PUBLISH',
      'BEGIN:VEVENT',
      'UID:$uid',
      'DTSTAMP:${_icsDateTime(generatedAt)}',
      'DTSTART:${_icsDateTime(start)}',
      'DTEND:${_icsDateTime(end)}',
      'SUMMARY:$summary',
      'DESCRIPTION:$description',
      if (config.earlyWarningDays > 0) ...[
        'BEGIN:VALARM',
        'ACTION:DISPLAY',
        'DESCRIPTION:$summary',
        'TRIGGER:-P${config.earlyWarningDays}D',
        'END:VALARM',
      ],
      'BEGIN:VALARM',
      'ACTION:DISPLAY',
      'DESCRIPTION:$summary',
      'TRIGGER:PT0S',
      'END:VALARM',
      'END:VEVENT',
      'END:VCALENDAR',
    ];

    return '${lines.join('\r\n')}\r\n';
  }
}
