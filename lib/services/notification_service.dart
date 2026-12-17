import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../models/oil_reminder_config.dart';
import '../models/user_settings.dart';
import 'reminder_calculator.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  static const int _weeklyCheckInId = 9001;
  static const int _instantAlertId = 9002;

  static const String _channelId = 'oil_change_alarms';
  static const String _channelName = 'تذكير الصيانة';
  static const String _channelDescription =
      'تنبيهات موعد تغيير زيت السيارة وتحديث عداد المسافة';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  bool get isSupportedPlatform => !kIsWeb;

  NotificationDetails get _notificationDetails => const NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: _channelDescription,
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: true,
          presentSound: true,
        ),
      );

  Future<void> initialize() async {
    if (_initialized || !isSupportedPlatform) return;

    try {
      _configureTimezone();

      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const iosSettings = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );

      const settings = InitializationSettings(
        android: androidSettings,
        iOS: iosSettings,
      );

      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (e) {
      debugPrint('NotificationService.initialize skipped: $e');
    }
  }

  void _configureTimezone() {
    tz.initializeTimeZones();
    final localOffsetMs = DateTime.now().timeZoneOffset.inMilliseconds;
    for (final location in tz.timeZoneDatabase.locations.values) {
      if (location.currentTimeZone.offset == localOffsetMs) {
        tz.setLocalLocation(location);
        return;
      }
    }
    tz.setLocalLocation(tz.UTC);
  }

  Future<bool> requestPermissions() async {
    if (!isSupportedPlatform) return false;
    await initialize();
    if (!_initialized) return false;

    bool granted = true;

    try {
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (androidImpl != null) {
        final notifGranted = await androidImpl.requestNotificationsPermission();
        if (notifGranted != null) {
          granted = notifGranted;
        }
        await androidImpl.requestExactAlarmsPermission();
      }

      final iosImpl = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (iosImpl != null) {
        final iosGranted = await iosImpl.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        if (iosGranted != null) {
          granted = iosGranted;
        }
      }
    } catch (e) {
      debugPrint('NotificationService.requestPermissions error: $e');
      return false;
    }

    return granted;
  }

  Future<void> rescheduleAllCars(
    List<OilReminderConfig> cars, {
    List<CustomReminder> customReminders = const [],
    bool notificationsEnabled = true,
  }) async {
    if (!isSupportedPlatform) return;
    await initialize();
    if (!_initialized) return;

    try {
      await _plugin.cancelAll();
      if (!notificationsEnabled) return;
      if (cars.isEmpty && customReminders.isEmpty) return;

      final now = DateTime.now();

      for (int i = 0; i < cars.length; i++) {
        final config = cars[i];
        final baseId = (i + 1) * 100;
        final status = ReminderCalculator.evaluate(config, now: now);

        if (config.earlyWarningDays > 0) {
          final earlyDate = DateTime(
            status.earlyWarningDate.year,
            status.earlyWarningDate.month,
            status.earlyWarningDate.day,
            config.reminderHour,
            config.reminderMinute,
          );

          if (earlyDate.isAfter(now)) {
            await _scheduleZoned(
              id: baseId + 1,
              title: 'اقترب موعد تغيير زيت ${config.carName}',
              body:
                  'متبقي ${config.earlyWarningDays} أيام على موعد التغيير (${ReminderCalculator.formatArabicDate(status.nextDueDate)}) أو عند ${ReminderCalculator.formatNumber(status.nextDueKm)} كم.',
              localDateTime: earlyDate,
            );
          }
        }

        final dueDate = DateTime(
          status.nextDueDate.year,
          status.nextDueDate.month,
          status.nextDueDate.day,
          config.reminderHour,
          config.reminderMinute,
        );

        if (dueDate.isAfter(now)) {
          await _scheduleZoned(
            id: baseId + 2,
            title: 'حان موعد تغيير زيت ${config.carName}!',
            body:
                'موعد تغيير الزيت اليوم أو عند وصول العداد إلى ${ReminderCalculator.formatNumber(status.nextDueKm)} كم.',
            localDateTime: dueDate,
          );
        }

        await _scheduleDocumentExpiryNotifications(
          baseId: baseId,
          config: config,
          now: now,
        );
      }

      final weeklyCars =
          cars.where((c) => c.weeklyOdometerCheckIn).toList(growable: false);
      if (weeklyCars.isNotEmpty) {
        final first = weeklyCars.first;
        var nextCheckIn = DateTime(
          now.year,
          now.month,
          now.day,
          first.reminderHour,
          first.reminderMinute,
        ).add(const Duration(days: 7));

        if (!nextCheckIn.isAfter(now)) {
          nextCheckIn = nextCheckIn.add(const Duration(days: 7));
        }

        final bodyText = weeklyCars.length == 1
            ? 'تذكير أسبوعي: حدّث قراءة عداد ${first.carName} لمتابعة المسافة المتبقية لتغيير الزيت.'
            : 'تذكير أسبوعي: حدّث قراءة العداد لسياراتك (${weeklyCars.map((c) => c.carName).join('، ')}) لمتابعة موعد تغيير الزيت.';

        await _scheduleZoned(
          id: _weeklyCheckInId,
          title: 'تحديث قراءة العداد',
          body: bodyText,
          localDateTime: nextCheckIn,
          matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        );
      }

      await _scheduleCustomReminders(
        cars: cars,
        customReminders: customReminders,
        now: now,
      );
    } catch (e) {
      debugPrint('NotificationService.rescheduleAllCars error: $e');
    }
  }

  Future<void> _scheduleCustomReminders({
    required List<OilReminderConfig> cars,
    required List<CustomReminder> customReminders,
    required DateTime now,
  }) async {
    final carById = {for (final car in cars) car.id: car};

    for (int i = 0; i < customReminders.length; i++) {
      final reminder = customReminders[i];
      if (!reminder.isEnabled ||
          reminder.isCompleted ||
          !reminder.usesDate ||
          reminder.targetDate == null) {
        continue;
      }

      final baseId = 10000 + (i * 10);
      final target = reminder.targetDate!;
      final car = reminder.carId != null ? carById[reminder.carId] : null;
      final carSuffix = car != null ? ' - ${car.carName}' : '';

      if (reminder.earlyWarningDays > 0) {
        final earlyDay =
            target.subtract(Duration(days: reminder.earlyWarningDays));
        final earlyDateTime = DateTime(
          earlyDay.year,
          earlyDay.month,
          earlyDay.day,
          reminder.reminderHour,
          reminder.reminderMinute,
        );

        if (earlyDateTime.isAfter(now)) {
          await _scheduleZoned(
            id: baseId + 1,
            title: 'اقترب موعد: ${reminder.title}$carSuffix',
            body: reminder.usesMileage && reminder.targetKm != null
                ? 'الموعد بتاريخ ${ReminderCalculator.formatArabicDate(target)} أو عند ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم.'
                : 'الموعد بتاريخ ${ReminderCalculator.formatArabicDate(target)}.',
            localDateTime: earlyDateTime,
          );
        }
      }

      final dueDateTime = DateTime(
        target.year,
        target.month,
        target.day,
        reminder.reminderHour,
        reminder.reminderMinute,
      );

      if (dueDateTime.isAfter(now)) {
        await _scheduleZoned(
          id: baseId + 2,
          title: 'تذكير: ${reminder.title}$carSuffix',
          body: reminder.usesMileage && reminder.targetKm != null
              ? 'حان الموعد المحدد اليوم (أو عند وصول العداد إلى ${ReminderCalculator.formatNumber(reminder.targetKm!)} كم).'
              : 'حان الموعد المحدد اليوم.',
          localDateTime: dueDateTime,
        );
      }
    }
  }

  Future<void> _scheduleDocumentExpiryNotifications({
    required int baseId,
    required OilReminderConfig config,
    required DateTime now,
  }) async {
    final documents = <({int offset, String label, DateTime? date})>[
      (offset: 10, label: 'التأمين', date: config.insuranceExpiryDate),
      (offset: 20, label: 'الفحص الفني', date: config.inspectionExpiryDate),
      (offset: 30, label: 'دمغة الجول', date: config.roadStampExpiryDate),
    ];

    for (final doc in documents) {
      final expiry = doc.date;
      if (expiry == null) continue;

      final earlyDays =
          config.earlyWarningDays > 0 ? config.earlyWarningDays : 7;
      final earlyDate = DateTime(
        expiry.year,
        expiry.month,
        expiry.day,
        config.reminderHour,
        config.reminderMinute,
      ).subtract(Duration(days: earlyDays));

      if (earlyDate.isAfter(now)) {
        await _scheduleZoned(
          id: baseId + doc.offset,
          title: 'اقترب انتهاء ${doc.label} - ${config.carName}',
          body:
              'تنتهي صلاحية ${doc.label} بتاريخ ${ReminderCalculator.formatArabicDate(expiry)}.',
          localDateTime: earlyDate,
        );
      }

      final dueDate = DateTime(
        expiry.year,
        expiry.month,
        expiry.day,
        config.reminderHour,
        config.reminderMinute,
      );

      if (dueDate.isAfter(now)) {
        await _scheduleZoned(
          id: baseId + doc.offset + 1,
          title: 'انتهت صلاحية ${doc.label} - ${config.carName}',
          body: 'تنتهي صلاحية ${doc.label} لسيارة ${config.carName} اليوم.',
          localDateTime: dueDate,
        );
      }
    }
  }

  Future<void> _scheduleZoned({
    required int id,
    required String title,
    required String body,
    required DateTime localDateTime,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    final scheduledDate = tz.TZDateTime.fromMillisecondsSinceEpoch(
      tz.local,
      localDateTime.millisecondsSinceEpoch,
    );

    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    } catch (e) {
      debugPrint('Exact alarm fallback to inexact: $e');
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledDate,
        notificationDetails: _notificationDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: matchDateTimeComponents,
      );
    }
  }

  Future<bool> showImmediateAlert({
    required String title,
    required String body,
  }) async {
    if (!isSupportedPlatform) return false;
    await initialize();
    if (!_initialized) return false;

    try {
      await _plugin.show(
        id: _instantAlertId,
        title: title,
        body: body,
        notificationDetails: _notificationDetails,
      );
      return true;
    } catch (e) {
      debugPrint('NotificationService.showImmediateAlert error: $e');
      return false;
    }
  }
}
