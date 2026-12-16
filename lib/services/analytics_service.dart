import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';

/// Standard pilot analytics event names logged to `app_events`.
class AnalyticsEvents {
  const AnalyticsEvents._();

  static const String userSignedUp = 'user_signed_up';
  static const String carAdded = 'car_added';
  static const String paywallHitCarLimit = 'paywall_hit_car_limit';
  static const String upgradeRequested = 'upgrade_requested';
  static const String oilChangeLogged = 'oil_change_logged';
  static const String odometerUpdated = 'odometer_updated';
  static const String reviewSubmitted = 'review_submitted';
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

  Future<void> trackCarAdded({
    required String carId,
    String? make,
    String? model,
    int? manufactureYear,
  }) =>
      trackEvent(
        AnalyticsEvents.carAdded,
        properties: {
          'car_id': carId,
          if (make != null && make.isNotEmpty) 'make': make,
          if (model != null && model.isNotEmpty) 'model': model,
          if (manufactureYear != null) 'manufacture_year': manufactureYear,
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

  Future<void> trackOilChangeLogged({
    required String carId,
    required int odometerKm,
    double? costLyd,
  }) =>
      trackEvent(
        AnalyticsEvents.oilChangeLogged,
        properties: {
          'car_id': carId,
          'odometer_km': odometerKm,
          if (costLyd != null) 'cost_lyd': costLyd,
        },
      );

  Future<void> trackOdometerUpdated({
    required String carId,
    required int odometerKm,
    String source = 'manual',
  }) =>
      trackEvent(
        AnalyticsEvents.odometerUpdated,
        properties: {
          'car_id': carId,
          'odometer_km': odometerKm,
          'source': source,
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
