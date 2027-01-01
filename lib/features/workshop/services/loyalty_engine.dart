import '../../../services/reminder_calculator.dart';
import '../models/workshop_models.dart';

class LoyaltyEngine {
  static String trackingKeyFor({
    required LoyaltyTrackingScope scope,
    required String carCode,
    required String carId,
    required String customerUsername,
  }) {
    switch (scope) {
      case LoyaltyTrackingScope.perCustomer:
        final user = customerUsername.trim().toLowerCase();
        if (user.isNotEmpty) return 'user:$user';
        return _carKey(carCode: carCode, carId: carId);
      case LoyaltyTrackingScope.perCar:
        return _carKey(carCode: carCode, carId: carId);
    }
  }

  static String _carKey({required String carCode, required String carId}) {
    final normalizedCode = carCode.trim().toUpperCase();
    if (normalizedCode.isNotEmpty) return 'car:$normalizedCode';
    final normalizedId = carId.trim();
    return 'carid:$normalizedId';
  }

  static bool matchesRecordScope(
    WorkshopServiceRecord record, {
    required LoyaltyTrackingScope scope,
    required String carCode,
    required String carId,
    required String customerUsername,
  }) {
    switch (scope) {
      case LoyaltyTrackingScope.perCustomer:
        final user = customerUsername.trim().toLowerCase();
        if (user.isNotEmpty && record.customerUsername.trim().isNotEmpty) {
          return record.customerUsername.trim().toLowerCase() == user;
        }
        return _matchesCar(record, carCode: carCode, carId: carId);
      case LoyaltyTrackingScope.perCar:
        return _matchesCar(record, carCode: carCode, carId: carId);
    }
  }

  static bool _matchesCar(
    WorkshopServiceRecord record, {
    required String carCode,
    required String carId,
  }) {
    final codeA = record.carCode.trim().toUpperCase();
    final codeB = carCode.trim().toUpperCase();
    if (codeA.isNotEmpty && codeB.isNotEmpty && codeA == codeB) {
      return true;
    }
    final idA = record.carId.trim();
    final idB = carId.trim();
    return idA.isNotEmpty && idB.isNotEmpty && idA == idB;
  }

  /// Whether [record] is on the loyalty card today, as the server counts it:
  /// oil changes only unless [anyService], and not older than [expiryMonths].
  static bool countsOnCard(
    WorkshopServiceRecord record, {
    bool anyService = false,
    int? expiryMonths,
    DateTime? now,
  }) {
    if (!anyService && !record.serviceKind.isOilChange) return false;
    if (expiryMonths == null) return true;
    final today = now ?? DateTime.now();
    final cutoff = DateTime(today.year, today.month - expiryMonths, today.day);
    final day = DateTime(
      record.servicedAt.year,
      record.servicedAt.month,
      record.servicedAt.day,
    );
    return day.isAfter(cutoff);
  }

  static int countCompletedVisits({
    required List<WorkshopServiceRecord> records,
    required LoyaltyTrackingScope scope,
    required String carCode,
    required String carId,
    required String customerUsername,
    bool anyService = false,
    int? expiryMonths,
    DateTime? now,
  }) {
    return records
        .where(
          (r) =>
              matchesRecordScope(
                r,
                scope: scope,
                carCode: carCode,
                carId: carId,
                customerUsername: customerUsername,
              ) &&
              countsOnCard(
                r,
                anyService: anyService,
                expiryMonths: expiryMonths,
                now: now,
              ),
        )
        .length;
  }

  static LoyaltyEvaluationResult evaluate({
    required List<LoyaltyRule> rules,
    required int completedVisits,
  }) {
    final upcomingVisit = completedVisits + 1;
    final activeRules = rules.where((r) => r.isActive).toList();

    final earned = activeRules
        .where((rule) => rule.matchesVisitNumber(upcomingVisit))
        .toList();

    LoyaltyRule? nearestRule;
    int? nearestRemaining;
    for (final rule in activeRules) {
      final remaining = rule.visitsUntilTrigger(completedVisits);
      if (remaining == null) continue;
      if (nearestRemaining == null || remaining < nearestRemaining) {
        nearestRemaining = remaining;
        nearestRule = rule;
      }
    }

    return LoyaltyEvaluationResult(
      completedVisits: completedVisits,
      upcomingVisitNumber: upcomingVisit,
      earnedRewards: earned,
      nextRule: nearestRule,
      visitsUntilNextRule: nearestRemaining,
    );
  }

  static List<WorkshopCustomerSummary> buildCustomerSummaries({
    required List<WorkshopServiceRecord> records,
    required List<LoyaltyRule> rules,
    required LoyaltyTrackingScope scope,
    bool anyService = false,
    int? expiryMonths,
    DateTime? now,
  }) {
    final grouped = <String, List<WorkshopServiceRecord>>{};
    for (final record in records) {
      final key = trackingKeyFor(
        scope: scope,
        carCode: record.carCode,
        carId: record.carId,
        customerUsername: record.customerUsername,
      );
      grouped.putIfAbsent(key, () => []).add(record);
    }

    final summaries = <WorkshopCustomerSummary>[];
    for (final entry in grouped.entries) {
      final list = entry.value
        ..sort((a, b) => b.servicedAt.compareTo(a.servicedAt));
      final latest = list.first;
      final completedCount = list
          .where(
            (r) => countsOnCard(
              r,
              anyService: anyService,
              expiryMonths: expiryMonths,
              now: now,
            ),
          )
          .length;
      final evaluation = evaluate(
        rules: rules,
        completedVisits: completedCount,
      );
      final rewardsCount = list.where((r) => r.hasAppliedReward).length;
      summaries.add(
        WorkshopCustomerSummary(
          trackingKey: entry.key,
          customerUsername: latest.customerUsername,
          carId: latest.carId,
          carCode: latest.carCode,
          carSummary: latest.carSummary,
          plateNumber: latest.plateNumber,
          completedVisits: completedCount,
          lastVisitAt: latest.servicedAt,
          lastOdometerKm: latest.odometerKm,
          lastOilSummary: ReminderCalculator.formatOilSummary(
            latest.oilBrand,
            latest.oilType,
          ),
          earnedRewardsCount: rewardsCount,
          evaluation: evaluation,
        ),
      );
    }

    summaries.sort((a, b) => b.lastVisitAt.compareTo(a.lastVisitAt));
    return summaries;
  }
}
