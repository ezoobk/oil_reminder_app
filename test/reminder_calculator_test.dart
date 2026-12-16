import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/config/feature_flags.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/services/reminder_calculator.dart';
import 'package:oil_reminder_app/services/storage_service.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  FeatureFlags.enableDemoShortcuts = true;
  group('ReminderCalculator.addMonths', () {
    test('clamps Jan 31 + 1 month to Feb 28 on non-leap year', () {
      final result = ReminderCalculator.addMonths(DateTime(2025, 1, 31), 1);
      expect(result, DateTime(2025, 2, 28));
    });

    test('clamps Jan 31 + 1 month to Feb 29 on leap year', () {
      final result = ReminderCalculator.addMonths(DateTime(2024, 1, 31), 1);
      expect(result, DateTime(2024, 2, 29));
    });

    test('rolls over year correctly', () {
      final result = ReminderCalculator.addMonths(DateTime(2026, 10, 15), 6);
      expect(result, DateTime(2027, 4, 15));
    });
  });

  group('ReminderCalculator.evaluate', () {
    OilReminderConfig baseConfig() {
      return OilReminderConfig(
        carName: 'كامري',
        lastChangeDate: DateTime(2026, 1, 1),
        lastChangeKm: 50000,
        currentKm: 51000,
        currentKmUpdatedAt: DateTime(2026, 2, 1),
        intervalMonths: 6,
        intervalKm: 5000,
        earlyWarningDays: 7,
        earlyWarningKm: 500,
        reminderHour: 9,
        reminderMinute: 0,
        weeklyOdometerCheckIn: true,
        oilType: '5W-30',
        history: const [],
      );
    }

    test('returns ok when both date and mileage have plenty of room', () {
      final status = ReminderCalculator.evaluate(
        baseConfig(),
        now: DateTime(2026, 2, 1),
      );

      expect(status.urgency, ReminderUrgency.ok);
      expect(status.nextDueDate, DateTime(2026, 7, 1));
      expect(status.nextDueKm, 55000);
      expect(status.kmRemaining, 4000);
      expect(status.daysRemaining, 150);
    });

    test('returns soon when mileage reaches early warning threshold', () {
      final config = baseConfig().copyWith(currentKm: 54600);
      final status = ReminderCalculator.evaluate(
        config,
        now: DateTime(2026, 2, 1),
      );

      expect(status.urgency, ReminderUrgency.soon);
      expect(status.trigger, DueTrigger.mileage);
      expect(status.kmRemaining, 400);
    });

    test('returns soon when date reaches early warning threshold', () {
      final status = ReminderCalculator.evaluate(
        baseConfig(),
        now: DateTime(2026, 6, 26),
      );

      expect(status.urgency, ReminderUrgency.soon);
      expect(status.trigger, DueTrigger.date);
      expect(status.daysRemaining, 5);
    });

    test('returns overdue when mileage exceeds due limit even if date is early', () {
      final config = baseConfig().copyWith(currentKm: 55200);
      final status = ReminderCalculator.evaluate(
        config,
        now: DateTime(2026, 2, 1),
      );

      expect(status.urgency, ReminderUrgency.overdue);
      expect(status.trigger, DueTrigger.mileage);
      expect(status.kmRemaining, -200);
    });

    test('returns overdue with both trigger when both limits exceeded', () {
      final config = baseConfig().copyWith(currentKm: 55000);
      final status = ReminderCalculator.evaluate(
        config,
        now: DateTime(2026, 7, 1),
      );

      expect(status.urgency, ReminderUrgency.overdue);
      expect(status.trigger, DueTrigger.both);
    });
  });

  group('ReminderCalculator.buildIcsContent', () {
    test('generates valid ICS with early and exact VALARM blocks', () {
      final config = OilReminderConfig(
        carName: 'كورولا',
        lastChangeDate: DateTime(2026, 1, 1),
        lastChangeKm: 20000,
        currentKm: 21000,
        currentKmUpdatedAt: DateTime(2026, 2, 1),
        intervalMonths: 6,
        intervalKm: 5000,
        earlyWarningDays: 7,
        earlyWarningKm: 500,
        reminderHour: 9,
        reminderMinute: 30,
        weeklyOdometerCheckIn: true,
        oilType: '5W-30',
        history: const [],
      );
      final status = ReminderCalculator.evaluate(
        config,
        now: DateTime(2026, 2, 1),
      );

      final ics = ReminderCalculator.buildIcsContent(
        config,
        status,
        now: DateTime(2026, 2, 1, 10, 0),
      );

      expect(ics, contains('BEGIN:VCALENDAR'));
      expect(ics, contains('BEGIN:VEVENT'));
      expect(ics, contains('DTSTART:20260701T093000'));
      expect(ics, contains('TRIGGER:-P7D'));
      expect(ics, contains('TRIGGER:PT0S'));
      expect(ics, contains('موعد تغيير زيت كورولا'));
      expect(ics, contains('END:VCALENDAR'));
    });
  });

  group('OilReminderConfig car details & document validity', () {
    test('serializes and deserializes make, model, year, vin, plate, and expiry dates', () {
      final original = OilReminderConfig(
        id: 'car-42',
        carName: 'تويوتا (Toyota) كامري 2023',
        make: 'تويوتا (Toyota)',
        model: 'كامري',
        manufactureYear: 2023,
        vin: '1HGBH41JXMN109186',
        plateNumber: 'أ ب ج 1234',
        insuranceExpiryDate: DateTime(2027, 3, 15),
        inspectionExpiryDate: DateTime(2027, 6, 1),
        roadStampExpiryDate: DateTime(2027, 1, 20),
        lastChangeDate: DateTime(2026, 1, 1),
        lastChangeKm: 10000,
        currentKm: 12000,
        currentKmUpdatedAt: DateTime(2026, 2, 1),
        intervalMonths: 6,
        intervalKm: 5000,
        earlyWarningDays: 7,
        earlyWarningKm: 500,
        reminderHour: 9,
        reminderMinute: 0,
        weeklyOdometerCheckIn: true,
        oilType: '5W-30',
        history: const [],
      );

      final roundTripped = OilReminderConfig.fromJson(original.toJson());
      expect(roundTripped.make, 'تويوتا (Toyota)');
      expect(roundTripped.model, 'كامري');
      expect(roundTripped.manufactureYear, 2023);
      expect(roundTripped.vin, '1HGBH41JXMN109186');
      expect(roundTripped.plateNumber, 'أ ب ج 1234');
      expect(roundTripped.insuranceExpiryDate, DateTime(2027, 3, 15));
      expect(roundTripped.inspectionExpiryDate, DateTime(2027, 6, 1));
      expect(roundTripped.roadStampExpiryDate, DateTime(2027, 1, 20));
    });

    test('copyWith clears nullable document expiry dates when requested', () {
      final original = OilReminderConfig.initial().copyWith(
        insuranceExpiryDate: DateTime(2027, 1, 1),
        inspectionExpiryDate: DateTime(2027, 2, 1),
        roadStampExpiryDate: DateTime(2027, 3, 1),
      );

      final cleared = original.copyWith(
        clearInsuranceExpiryDate: true,
        clearInspectionExpiryDate: true,
        clearRoadStampExpiryDate: true,
      );

      expect(cleared.insuranceExpiryDate, isNull);
      expect(cleared.inspectionExpiryDate, isNull);
      expect(cleared.roadStampExpiryDate, isNull);
    });

    test('evaluateDocumentValidity distinguishes valid, expiringSoon, and expired', () {
      final now = DateTime(2026, 12, 2);

      final valid = ReminderCalculator.evaluateDocumentValidity(
        DateTime(2027, 2, 1),
        now: now,
      );
      expect(valid.status, DocumentExpiryStatus.valid);
      expect(valid.daysRemaining, 61);

      final soon = ReminderCalculator.evaluateDocumentValidity(
        DateTime(2026, 12, 20),
        now: now,
      );
      expect(soon.status, DocumentExpiryStatus.expiringSoon);
      expect(soon.daysRemaining, 18);

      final expired = ReminderCalculator.evaluateDocumentValidity(
        DateTime(2026, 11, 25),
        now: now,
      );
      expect(expired.status, DocumentExpiryStatus.expired);
      expect(expired.daysRemaining, -7);
    });
  });

  group('UserProfile & CustomReminder', () {
    test('serializes and deserializes UserProfile and CustomReminder', () {
      const profile = UserProfile(
        displayName: 'أحمد محمد',
        phoneNumber: '0501234567',
        email: 'ahmed@example.com',
        city: 'الرياض',
        notificationsEnabled: false,
        defaultReminderHour: 18,
        defaultReminderMinute: 30,
        themePreference: AppThemePreference.dark,
      );

      final restoredProfile = UserProfile.fromJson(profile.toJson());
      expect(restoredProfile.displayName, 'أحمد محمد');
      expect(restoredProfile.phoneNumber, '0501234567');
      expect(restoredProfile.email, 'ahmed@example.com');
      expect(restoredProfile.city, 'الرياض');
      expect(restoredProfile.notificationsEnabled, isFalse);
      expect(restoredProfile.defaultReminderHour, 18);
      expect(restoredProfile.defaultReminderMinute, 30);
      expect(restoredProfile.themePreference, AppThemePreference.dark);

      final reminder = CustomReminder(
        id: 'rem-1',
        title: 'تغيير الفحمات',
        notes: 'أمامية وخلفية',
        trigger: CustomReminderTrigger.both,
        carId: 'car-1',
        targetKm: 120000,
        earlyWarningKm: 1000,
        targetDate: DateTime(2027, 5, 10),
        earlyWarningDays: 14,
        reminderHour: 10,
        reminderMinute: 15,
        isEnabled: true,
        isCompleted: false,
        createdAt: DateTime(2026, 12, 2),
      );

      final restoredReminder = CustomReminder.fromJson(reminder.toJson());
      expect(restoredReminder.title, 'تغيير الفحمات');
      expect(restoredReminder.trigger, CustomReminderTrigger.both);
      expect(restoredReminder.carId, 'car-1');
      expect(restoredReminder.targetKm, 120000);
      expect(restoredReminder.earlyWarningKm, 1000);
      expect(restoredReminder.targetDate, DateTime(2027, 5, 10));
      expect(restoredReminder.earlyWarningDays, 14);
      expect(restoredReminder.reminderHour, 10);
      expect(restoredReminder.reminderMinute, 15);
    });

    test('evaluateCustomReminder handles mileage, date, and both triggers', () {
      final car = OilReminderConfig.initial().copyWith(
        id: 'car-1',
        currentKm: 109600,
      );
      final now = DateTime(2026, 12, 2);

      final mileageSoon = CustomReminder(
        id: 'r1',
        title: 'تدوير الإطارات',
        trigger: CustomReminderTrigger.mileage,
        carId: 'car-1',
        targetKm: 110000,
        earlyWarningKm: 500,
        createdAt: now,
      );
      final r1Status = ReminderCalculator.evaluateCustomReminder(
        mileageSoon,
        car: car,
        now: now,
      );
      expect(r1Status.urgency, ReminderUrgency.soon);
      expect(r1Status.kmRemaining, 400);
      expect(r1Status.daysRemaining, isNull);
      expect(r1Status.dueTrigger, DueTrigger.mileage);

      final dateOverdue = CustomReminder(
        id: 'r2',
        title: 'تجديد الرخصة',
        trigger: CustomReminderTrigger.date,
        targetDate: DateTime(2026, 12, 1),
        earlyWarningDays: 7,
        createdAt: now,
      );
      final r2Status = ReminderCalculator.evaluateCustomReminder(
        dateOverdue,
        now: now,
      );
      expect(r2Status.urgency, ReminderUrgency.overdue);
      expect(r2Status.daysRemaining, -1);
      expect(r2Status.kmRemaining, isNull);
      expect(r2Status.dueTrigger, DueTrigger.date);

      final bothDue = CustomReminder(
        id: 'r3',
        title: 'تغيير زيت القير',
        trigger: CustomReminderTrigger.both,
        carId: 'car-1',
        targetKm: 109500,
        earlyWarningKm: 500,
        targetDate: DateTime(2026, 12, 2),
        earlyWarningDays: 7,
        createdAt: now,
      );
      final r3Status = ReminderCalculator.evaluateCustomReminder(
        bothDue,
        car: car,
        now: now,
      );
      expect(r3Status.urgency, ReminderUrgency.overdue);
      expect(r3Status.dueTrigger, DueTrigger.both);

      final completed = bothDue.copyWith(isCompleted: true);
      final completedStatus = ReminderCalculator.evaluateCustomReminder(
        completed,
        car: car,
        now: now,
      );
      expect(completedStatus.urgency, ReminderUrgency.ok);
    });
  });

  group('Default seeded data & StorageService', () {
    test('seeds at least two detailed cars and one custom reminder on fresh storage', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();

      final cars = await storage.loadCars();
      expect(cars.length, greaterThanOrEqualTo(2));
      for (final car in cars) {
        expect(car.make, isNotEmpty);
        expect(car.model, isNotEmpty);
        expect(car.manufactureYear, isNotNull);
        expect(car.plateNumber, isNotEmpty);
        expect(car.vin, isNotEmpty);
        expect(car.hasDocumentDates, isTrue);
        expect(car.oilBrand, isNotEmpty);
        expect(car.oilType, isNotEmpty);
        expect(car.history, isNotEmpty);
      }

      final reminders = await storage.loadCustomReminders(cars: cars);
      expect(reminders.length, greaterThanOrEqualTo(1));
      expect(reminders.first.carId, cars.first.id);

      // Clearing reminders explicitly persists empty list without re-seeding.
      await storage.saveCustomReminders(const []);
      final afterClear = await storage.loadCustomReminders(cars: cars);
      expect(afterClear, isEmpty);
    });
  });

  group('Car QR code generation & multi-account isolation', () {
    test('buildCarQrPayload includes username, car id, basic info, and unique code', () {
      final base = OilReminderConfig.initial(id: 'car-99').copyWith(
        make: 'تويوتا (Toyota)',
        model: 'كامري',
        manufactureYear: 2024,
        plateNumber: 'أ ب ج 1234',
        vin: '4T1BF1FK5EU123456',
      );

      final payloadUserA = ReminderCalculator.buildCarQrPayload(
        base,
        username: 'ahmed',
      );
      final payloadUserB = ReminderCalculator.buildCarQrPayload(
        base,
        username: 'sara',
      );
      final payloadDiffId = ReminderCalculator.buildCarQrPayload(
        base.copyWith(id: 'car-100'),
        username: 'ahmed',
      );

      final decodedA = jsonDecode(payloadUserA) as Map<String, dynamic>;
      final decodedB = jsonDecode(payloadUserB) as Map<String, dynamic>;
      final decodedDiffId = jsonDecode(payloadDiffId) as Map<String, dynamic>;

      expect(decodedA['username'], 'ahmed');
      expect(decodedA['carId'], 'car-99');
      expect(decodedA['make'], 'تويوتا (Toyota)');
      expect(decodedA['model'], 'كامري');
      expect(decodedA['year'], 2024);
      expect(decodedA['plate'], 'أ ب ج 1234');
      expect(decodedA['vin'], '4T1BF1FK5EU123456');
      expect(decodedA['code'], startsWith('CAR-2024-'));

      // Changing username or car id changes the unique code identifier.
      expect(decodedA['code'], isNot(equals(decodedB['code'])));
      expect(decodedA['code'], isNot(equals(decodedDiffId['code'])));

      // Payload validates as a standard UTF-8 QR code.
      final validation = QrValidator.validate(
        data: payloadUserA,
        version: QrVersions.auto,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
      );
      expect(validation.status, QrValidationStatus.valid);
    });

    test('StorageService supports multi-account auth and isolates cars & reminders', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService();

      // Fresh app has no active session, but demo account can log in.
      expect(await storage.loadActiveAccount(), isNull);
      final demoLogin = await storage.loginWithDemo();
      expect(demoLogin.isSuccess, isTrue);
      expect(demoLogin.account!.username, UserAccount.demoUsername);

      final demoCars = await storage.loadCars(accountId: demoLogin.account!.id);
      expect(demoCars.length, greaterThanOrEqualTo(2));

      // Registering a new user creates an isolated account with empty cars.
      final regA = await storage.registerAccount(
        username: 'Ahmed99',
        displayName: 'أحمد',
        password: 'pass1234',
      );
      expect(regA.isSuccess, isTrue);
      expect(regA.account!.username, 'ahmed99');
      expect(await storage.loadCars(accountId: regA.account!.id), isEmpty);

      // Duplicate username (case-insensitive) is rejected.
      final dup = await storage.registerAccount(
        username: 'ahmed99',
        displayName: 'آخر',
        password: 'pass1234',
      );
      expect(dup.isSuccess, isFalse);

      // Save a car only under account A.
      final carA = OilReminderConfig.initial(id: 'car-a1').copyWith(
        carName: 'سيارة أحمد',
        make: 'كيا',
        model: 'K5',
        manufactureYear: 2024,
        plateNumber: 'أ أ أ 1111',
      );
      await storage.saveCars([carA], accountId: regA.account!.id);

      // Register account B and confirm it does not see account A's car.
      final regB = await storage.registerAccount(
        username: 'khalid',
        displayName: 'خالد',
        password: 'pass5678',
      );
      expect(regB.isSuccess, isTrue);
      expect(await storage.loadCars(accountId: regB.account!.id), isEmpty);

      // Wrong password fails login; valid password restores account A + its car.
      final badLogin = await storage.login(username: 'ahmed99', password: 'wrong');
      expect(badLogin.isSuccess, isFalse);

      final goodLogin = await storage.login(
        username: 'ahmed99',
        password: 'pass1234',
      );
      expect(goodLogin.isSuccess, isTrue);
      final loadedA = await storage.loadCars(accountId: goodLogin.account!.id);
      expect(loadedA, hasLength(1));
      expect(loadedA.first.id, 'car-a1');

      await storage.logout();
      expect(await storage.loadActiveAccount(), isNull);
    });
  });
}
