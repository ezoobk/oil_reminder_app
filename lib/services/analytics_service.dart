import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/supabase_config.dart';
import '../models/oil_reminder_config.dart';
import 'reminder_calculator.dart';

/// Standard pilot analytics event names logged to `app_events`.
class AnalyticsEvents {
  const AnalyticsEvents._();

  static const String userSignedUp = 'user_signed_up';
  static const String paywallHitCarLimit = 'paywall_hit_car_limit';
  static const String upgradeRequested = 'upgrade_requested';
  static const String reviewSubmitted = 'review_submitted';
  static const String reminderSent = 'reminder_sent';
  // reminder_returned is written by the server (0007_reminder_events.sql).
  // car_added و odometer_updated و oil_change_logged يسجّلها الخادم نفسه
  // (supabase/migrations/0003_car_sync.sql)، فلا تُرسل من التطبيق.
}

/// Lightweight fire-and-forget analytics service backed by Supabase `app_events`.
class AnalyticsService {
  AnalyticsService._();

  static final AnalyticsService instance = AnalyticsService._();

  static const String _tableName = 'app_events';

  Future<void> trackEvent(
    String eventName, {
    Map<String, dynamic>? properties,
    String? userId,
  }) async {
    final client = SupabaseConfig.clientOrNull;
    if (client == null) return;

    try {
      final resolvedUserId = userId ?? client.auth.currentUser?.id;
      await client.from(_tableName).insert({
        'event_name': eventName,
        if (resolvedUserId != null && resolvedUserId.isNotEmpty)
          'user_id': resolvedUserId,
        'properties': properties ?? const <String, dynamic>{},
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (e) {
      debugPrint('AnalyticsService.trackEvent($eventName) failed silently: $e');
    }
  }

  Future<void> trackUserSignedUp({String? userId, String? city}) => trackEvent(
        AnalyticsEvents.userSignedUp,
        userId: userId,
        properties: {
          if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
        },
      );

  Future<void> trackPaywallHitCarLimit({required int currentCarCount}) =>
      trackEvent(
        AnalyticsEvents.paywallHitCarLimit,
        properties: {'current_car_count': currentCarCount},
      );

  Future<void> trackUpgradeRequested({String? planName}) => trackEvent(
        AnalyticsEvents.upgradeRequested,
        properties: {
          if (planName != null && planName.isNotEmpty) 'plan_name': planName,
        },
      );

  Future<void> trackReviewSubmitted({
    required String workshopId,
    required int rating,
  }) =>
      trackEvent(
        AnalyticsEvents.reviewSubmitted,
        properties: {
          'workshop_id': workshopId,
          'rating': rating,
        },
      );

  /// Logs `reminder_sent` once per car and due date, when the car enters its
  /// warning window or is overdue. The server pairs it with the next
  /// workshop change within 14 days (`reminder_returned`).
  ///
  /// [send] is replaced in tests; it defaults to [trackEvent].
  Future<int> logDueReminders(
    List<OilReminderConfig> cars, {
    DateTime? now,
    Future<void> Function(Map<String, dynamic> properties)? send,
  }) async {
    if (send == null && SupabaseConfig.clientOrNull == null) return 0;
    final prefs = await SharedPreferences.getInstance();
    final logged = prefs.getStringList(_remindersKey)?.toSet() ?? <String>{};
    var count = 0;
    for (final car in cars) {
      final estimate = ReminderCalculator.estimateOdometer(car, now: now);
      final status = ReminderCalculator.evaluate(
        estimate.isEstimate ? car.copyWith(currentKm: estimate.km) : car,
        now: now,
      );
      if (status.urgency == ReminderUrgency.ok) continue;
      final due = status.nextDueDate;
      // One per change cycle: the due date moves when the oil is changed.
      final key =
          '${car.id}|${car.lastChangeDate.toIso8601String().substring(0, 10)}';
      if (logged.contains(key)) continue;
      final props = {
        'car_id': car.id,
        'due_date': due.toIso8601String().substring(0, 10),
        'urgency': status.urgency.name,
        'trigger': status.trigger.name,
        'km_remaining': status.kmRemaining,
        'days_remaining': status.daysRemaining,
      };
      await (send ??
          (p) =>
              trackEvent(AnalyticsEvents.reminderSent, properties: p))(props);
      logged.add(key);
      count++;
    }
    await prefs.setStringList(_remindersKey, logged.toList());
    return count;
  }

  static const String _remindersKey = 'oil_reminder_sent_cycles_v1';
}
