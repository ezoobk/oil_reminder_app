import '../../../models/oil_reminder_config.dart';
import '../models/workshop_models.dart';
import 'customer_workshop_remote.dart';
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

  /// Null until the car's history reaches this phone.
  OilHistoryEntry? get lastVisit => visits.isEmpty ? null : visits.first;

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

/// Everything «ورشتي» shows for one car.
///
/// With server data, the active link decides the workshop, and its counted
/// visits and rules drive the loyalty card; a workshop that only asked to
/// be linked is listed in [pending], never shown as the car's workshop.
/// Without server data (local mode), the car's history decides, as before.
class CustomerWorkshopView {
  const CustomerWorkshopView({
    this.link,
    this.profile,
    this.rules,
    this.countedVisits,
    this.pending = const [],
    this.active,
  });

  final CustomerWorkshopLink? link;

  /// From the server; null means load it from the device.
  final WorkshopProfile? profile;
  final List<LoyaltyRule>? rules;
  final int? countedVisits;
  final List<ServerWorkshopLink> pending;
  final ServerWorkshopLink? active;

  int get visitCount => countedVisits ?? link?.visitCount ?? 0;

  static CustomerWorkshopView resolve(
    OilReminderConfig car,
    List<ServerWorkshopLink>? serverLinks,
  ) {
    if (serverLinks == null) {
      return CustomerWorkshopView(link: CustomerWorkshopLink.fromCar(car));
    }
    final mine = serverLinks.where((l) => l.vehicleId == car.id).toList();
    final pending = mine.where((l) => l.isPending).toList();
    final active = mine.where((l) => l.isActive).firstOrNull;
    if (active == null) return CustomerWorkshopView(pending: pending);
    final visits = car.history
        .where((e) => e.workshopId == active.workshop.id)
        .toList()
      ..sort((a, b) => b.changedAt.compareTo(a.changedAt));
    return CustomerWorkshopView(
      link: CustomerWorkshopLink(
        workshopId: active.workshop.id,
        workshopName: active.workshop.shopName,
        mapsUrl: active.workshop.effectiveGoogleMapsUrl,
        visits: visits,
      ),
      profile: active.workshop,
      rules: active.rules,
      countedVisits: active.countedVisits,
      pending: pending,
      active: active,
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
