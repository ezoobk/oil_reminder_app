import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';

/// Standard pilot analytics event names logged to `app_events`.
class AnalyticsEvents {
  const AnalyticsEvents._();

  static const String userSignedUp = 'user_signed_up';
  static const String paywallHitCarLimit = 'paywall_hit_car_limit';
  static const String upgradeRequested = 'upgrade_requested';
  static const String reviewSubmitted = 'review_submitted';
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
}
