import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../config/supabase_config.dart';
import '../models/workshop_models.dart';
import 'workshop_remote.dart';

/// One workshop linked to one of the customer's cars, as the server has it.
class ServerWorkshopLink {
  const ServerWorkshopLink({
    required this.linkId,
    required this.vehicleId,
    required this.status,
    required this.workshop,
    required this.rules,
    required this.countedVisits,
  });

  final String linkId;
  final String vehicleId;

  /// `active` (the car's workshop) or `pending` (asks to become it).
  final String status;
  final WorkshopProfile workshop;
  final List<LoyaltyRule> rules;

  /// Visits the server counted for this car at this workshop.
  final int countedVisits;

  bool get isActive => status == 'active';
  bool get isPending => status == 'pending';
}

/// The customer's side of workshop links; replaced by a fake in tests.
abstract class CustomerWorkshopRemote {
  bool get isEnabled;

  /// Active and pending links of the signed-in customer's cars.
  Future<List<ServerWorkshopLink>> fetchLinks();

  /// Approves the pending [linkId] (the car moves) or refuses it.
  Future<void> respond(String linkId, {required bool approve, String reason});

  /// Saves the customer's private review of [workshopId] (one per workshop).
  Future<void> submitReview({
    required String workshopId,
    required int rating,
    required String comment,
  });
}

class SupabaseCustomerWorkshopRemote implements CustomerWorkshopRemote {
  /// [client] and [userId] are for tests against a local server.
  const SupabaseCustomerWorkshopRemote({SupabaseClient? client, String? userId})
      : _injected = client,
        _injectedUserId = userId;

  final SupabaseClient? _injected;
  final String? _injectedUserId;
  static const Duration _timeout = Duration(seconds: 20);

  SupabaseClient get _client => _injected ?? SupabaseConfig.clientOrNull!;

  String? get _userId =>
      _injectedUserId ?? SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  @override
  bool get isEnabled =>
      _injected != null ||
      SupabaseConfig.clientOrNull?.auth.currentUser != null;

  @override
  Future<List<ServerWorkshopLink>> fetchLinks() async {
    List<Map<String, dynamic>> links;
    try {
      links = await _linkRows(withProfile: true);
    } on PostgrestException catch (e) {
      // Before 0010 the hours, description and logo have no column yet.
      debugPrint('CustomerWorkshopRemote: links without profile: ${e.message}');
      links = await _linkRows(withProfile: false);
    }
    return parseLinks(links, await _visitRows());
  }

  Future<List<Map<String, dynamic>>> _linkRows({required bool withProfile}) =>
      _client
          .from('workshop_links')
          .select(
            'id, vehicle_id, status, created_at, '
            'workshops(id, shop_name, phone, city, address, maps_url, latitude, '
            'longitude, created_at, '
            '${withProfile ? 'working_hours, description, logo_url, ' : ''}'
            'loyalty_rules(*))',
          )
          .inFilter('status', ['active', 'pending'])
          .order('created_at', ascending: true)
          .timeout(_timeout);

  /// One row per counted visit, as [parseLinks] reads them. The server's
  /// `my_loyalty_cards` applies the workshop's card rules (what counts, when
  /// visits drop off, per car or per customer); without migration 0009 every
  /// counted visit is used.
  Future<List<Map<String, dynamic>>> _visitRows() async {
    try {
      final cards = await _client.rpc('my_loyalty_cards').timeout(_timeout);
      return cardRowsToVisits(cards);
    } on PostgrestException catch (e) {
      debugPrint('CustomerWorkshopRemote: no my_loyalty_cards: ${e.message}');
    }
    final visits = await _client
        .from('loyalty_visits')
        .select('vehicle_id, workshop_id')
        .eq('counted', true)
        .not('visit_number', 'is', null)
        .timeout(_timeout);
    return List<Map<String, dynamic>>.from(visits);
  }

  /// Expands `my_loyalty_cards` rows into one row per visit on the card.
  @visibleForTesting
  static List<Map<String, dynamic>> cardRowsToVisits(Object? cards) => [
        for (final c in (cards as List? ?? const []))
          for (var i = 0;
              i < (((c as Map)['visits'] as num?)?.toInt() ?? 0);
              i++)
            {'vehicle_id': c['vehicle_id'], 'workshop_id': c['workshop_id']},
      ];

  @visibleForTesting
  static List<ServerWorkshopLink> parseLinks(
    List<Map<String, dynamic>> links,
    List<Map<String, dynamic>> visits,
  ) {
    final counts = <String, int>{};
    for (final v in visits) {
      final key = '${v['vehicle_id']}|${v['workshop_id']}';
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return [
      for (final l in links)
        if (l['workshops'] case final Map w)
          ServerWorkshopLink(
            linkId: l['id'] as String,
            vehicleId: l['vehicle_id'] as String,
            status: l['status'] as String,
            workshop: WorkshopProfile(
              id: w['id'] as String,
              shopName: w['shop_name'] as String? ?? '',
              phoneNumber: w['phone'] as String? ?? '',
              city: w['city'] as String? ?? '',
              address: w['address'] as String? ?? '',
              googleMapsUrl: w['maps_url'] as String? ?? '',
              latitude: (w['latitude'] as num?)?.toDouble(),
              longitude: (w['longitude'] as num?)?.toDouble(),
              workingHours: w['working_hours'] as String? ?? '',
              description: w['description'] as String? ?? '',
              logoUrl: w['logo_url'] as String? ?? '',
              createdAt: DateTime.tryParse(w['created_at'] as String? ?? '') ??
                  DateTime.now(),
            ),
            rules: [
              for (final r in (w['loyalty_rules'] as List? ?? const []))
                SupabaseWorkshopRemote.ruleFromRow(
                  (r as Map).cast<String, dynamic>(),
                ),
            ],
            countedVisits: counts['${l['vehicle_id']}|${w['id']}'] ?? 0,
          ),
    ];
  }

  @override
  Future<void> respond(
    String linkId, {
    required bool approve,
    String reason = '',
  }) async {
    await _client.rpc('respond_workshop_change', params: {
      'p_link_id': linkId,
      'p_approve': approve,
      'p_reason': reason,
    }).timeout(_timeout);
  }

  @override
  Future<void> submitReview({
    required String workshopId,
    required int rating,
    required String comment,
  }) async {
    final authorId = _userId;
    if (authorId == null) throw StateError('not signed in');
    try {
      await _client.from('reviews').insert({
        'workshop_id': workshopId,
        'author_id': authorId,
        'rating': rating,
        'comment': comment,
      }).timeout(_timeout);
    } on PostgrestException catch (e) {
      // Already reviewed: change it (one review per customer and workshop).
      if (e.code != '23505') rethrow;
      await _client
          .from('reviews')
          .update({
            'rating': rating,
            'comment': comment,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('workshop_id', workshopId)
          .eq('author_id', authorId)
          .timeout(_timeout);
    }
  }
}

/// Reviews written without a connection, sent at the next refresh.
/// One per workshop: a newer review replaces a waiting one.
class PendingReviews {
  const PendingReviews();

  static const _key = 'oil_pending_reviews_v1';

  Future<Map<String, ({int rating, String comment})>> read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return {};
    return {
      for (final e in (jsonDecode(raw) as Map).entries)
        e.key as String: (
          rating: ((e.value as Map)['rating'] as num).toInt(),
          comment: (e.value as Map)['comment'] as String? ?? '',
        ),
    };
  }

  Future<void> _write(Map<String, ({int rating, String comment})> m) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode({
        for (final e in m.entries)
          e.key: {'rating': e.value.rating, 'comment': e.value.comment},
      }),
    );
  }

  Future<void> add(String workshopId, int rating, String comment) async {
    final m = await read();
    m[workshopId] = (rating: rating, comment: comment);
    await _write(m);
  }

  /// Sends what waits; keeps what still cannot be sent. Returns how many went.
  Future<int> flush(CustomerWorkshopRemote remote) async {
    final m = await read();
    if (m.isEmpty) return 0;
    var sent = 0;
    for (final e in [...m.entries]) {
      try {
        await remote.submitReview(
          workshopId: e.key,
          rating: e.value.rating,
          comment: e.value.comment,
        );
        m.remove(e.key);
        sent++;
      } on PostgrestException {
        // Refused (for example, no visit to that workshop): do not retry.
        m.remove(e.key);
      } catch (_) {
        break;
      }
    }
    await _write(m);
    return sent;
  }
}
