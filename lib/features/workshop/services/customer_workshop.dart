import '../../../models/oil_reminder_config.dart';
import '../models/workshop_models.dart';
import 'loyalty_engine.dart';

/// The workshop a customer's car is linked to, as seen from the customer app.
///
/// Until `workshop_links` moves to the server, the link is derived from the
/// car's own history: the workshop that recorded the latest oil change is the
/// car's workshop, and its visits are the history entries it recorded.
class CustomerWorkshopLink {
  const CustomerWorkshopLink({
    required this.workshopId,
    required this.workshopName,
    required this.mapsUrl,
    required this.visits,
  });

  final String workshopId;
  final String workshopName;
  final String mapsUrl;

  /// Visits recorded by this workshop, newest first.
  final List<OilHistoryEntry> visits;

  int get visitCount => visits.length;

  OilHistoryEntry get lastVisit => visits.first;

  /// Returns null when no workshop has recorded a change for [car].
  static CustomerWorkshopLink? fromCar(OilReminderConfig car) {
    final recorded = car.history
        .where((e) => e.workshopId.trim().isNotEmpty)
        .toList()
      ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    if (recorded.isEmpty) return null;

    final latest = recorded.first;
    final visits =
        recorded.where((e) => e.workshopId == latest.workshopId).toList();
    final name = latest.workshopName.trim();
    return CustomerWorkshopLink(
      workshopId: latest.workshopId,
      workshopName: name.isEmpty ? 'ورشتي' : name,
      mapsUrl: latest.workshopMapsUrl.trim(),
      visits: visits,
    );
  }
}

/// What the loyalty card shows: the nearest reward and how far the car is.
class LoyaltyCardProgress {
  const LoyaltyCardProgress({
    required this.rule,
    required this.slots,
    required this.filled,
    required this.remaining,
    this.otherRule,
  });

  final LoyaltyRule rule;

  /// Number of stamps on the card (the rule's required visits).
  final int slots;

  /// Stamps already earned towards [rule].
  final int filled;

  /// Visits left until [rule] is earned.
  final int remaining;

  /// A second active rule, shown as "وأيضاً".
  final LoyaltyRule? otherRule;

  /// Returns null when the workshop has no active rule the car can still earn.
  static LoyaltyCardProgress? build({
    required List<LoyaltyRule> rules,
    required int completedVisits,
  }) {
    final evaluation = LoyaltyEngine.evaluate(
      rules: rules,
      completedVisits: completedVisits,
    );
    final rule = evaluation.nextRule;
    final remaining = evaluation.visitsUntilNextRule;
    if (rule == null || remaining == null) return null;

    final slots = rule.requiredVisits;
    LoyaltyRule? other;
    for (final r in rules) {
      if (r.isActive && r.id != rule.id) {
        other = r;
        break;
      }
    }
    return LoyaltyCardProgress(
      rule: rule,
      slots: slots,
      filled: (slots - remaining).clamp(0, slots),
      remaining: remaining,
      otherRule: other,
    );
  }
}

/// Arabic count of visits; the noun agrees with the last two digits:
/// «زيارة واحدة»، «زيارتان»، «3 زيارات»، «11 زيارة»، «105 زيارات».
String arabicVisitCount(int n) {
  if (n == 1) return 'زيارة واحدة';
  if (n == 2) return 'زيارتان';
  final r = n % 100;
  if (r >= 3 && r <= 10) return '$n زيارات';
  return '$n زيارة';
}
