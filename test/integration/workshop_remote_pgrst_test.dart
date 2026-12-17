// Runs SupabaseWorkshopRemote against a real PostgREST on the local test
// database. Skipped unless ADDAD_PGRST_URL, ADDAD_WS_TOKEN and
// ADDAD_WS_ID are set (see supabase/README.md, «اختبار مع PostgREST»).
//
// Expects the seed in supabase/tests/pgrst_seed.sql: one active workshop,
// one customer with one car (30000000-…-0001) and no changes yet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

void main() {
  final env = Platform.environment;
  final url = env['ADDAD_PGRST_URL'];
  final token = env['ADDAD_WS_TOKEN'];
  final workshopId = env['ADDAD_WS_ID'];
  final skip = url == null || token == null || workshopId == null
      ? 'no local PostgREST'
      : null;
  const carId = '30000000-0000-0000-0000-000000000001';

  late SupabaseWorkshopRemote remote;
  setUpAll(() {
    if (skip != null) return;
    remote = SupabaseWorkshopRemote(
      client: SupabaseClient(url!, 'anon', accessToken: () async => token),
    );
  });

  test('rules: saved with server ids, replaced, read back', () async {
    final saved = await remote.saveRules(workshopId!, [
      LoyaltyRule(
        id: 'rule-local-1',
        workshopId: 'old',
        title: 'هدية',
        requiredVisits: 2,
        isRecurring: false,
        rewardType: LoyaltyRewardType.freeGift,
        giftTitle: 'فلتر زيت مجاني',
        createdAt: DateTime(2026),
      ),
      LoyaltyRule(
        id: 'rule-local-2',
        workshopId: 'old',
        title: 'مؤقت',
        requiredVisits: 7,
        rewardType: LoyaltyRewardType.fixedDiscount,
        discountValue: 5,
        createdAt: DateTime(2026),
      ),
    ]);
    expect(saved.every((r) => Uuid.isValidUUID(fromString: r.id)), isTrue);

    // Dropping the second rule deletes it on the server.
    await remote.saveRules(workshopId, [saved.first]);
    final data = await remote.fetch(workshopId);
    expect(data.rules, hasLength(1));
    expect(data.rules.single.giftTitle, 'فلتر زيت مجاني');
    expect(data.rules.single.rewardType, LoyaltyRewardType.freeGift);
  }, skip: skip);

  test('records two changes; the second earns the gift', () async {
    final first = await remote.recordOilChange(
      logId: const Uuid().v4(),
      vehicleId: carId,
      odometerKm: 101000,
      performedOn: DateTime.now().subtract(const Duration(days: 120)),
      oilBrand: 'Castrol',
      oilType: '5W-30',
      oilFilterChanged: true,
      airFilterChanged: false,
      nextIntervalKm: 5000,
      nextIntervalMonths: 6,
    );
    expect(first.linkStatus, 'active');
    expect(first.visitNumber, 1);
    expect(first.rewards, isEmpty);

    final logId = const Uuid().v4();
    Future<RemoteServiceResult> second() => remote.recordOilChange(
          logId: logId,
          vehicleId: carId,
          odometerKm: 106000,
          performedOn: DateTime.now(),
          oilBrand: 'Castrol',
          oilType: '5W-30',
          oilFilterChanged: true,
          airFilterChanged: true,
          nextIntervalKm: 5000,
          nextIntervalMonths: 6,
          costLyd: 120,
        );
    final r2 = await second();
    expect(r2.visitNumber, 2);
    expect(r2.rewards, ['فلتر زيت مجاني']);

    // A retry after a lost connection returns the same answer.
    final retry = await second();
    expect(retry.visitNumber, 2);
    expect(retry.rewards, ['فلتر زيت مجاني']);
  }, skip: skip);

  test('fetch builds records and the customer contact', () async {
    final data = await remote.fetch(workshopId!);
    expect(data.records, hasLength(2));
    final latest = data.records.first;
    expect(latest.carId, carId);
    expect(latest.carSummary, 'تويوتا كورولا 2021');
    expect(latest.plateNumber, '4821 أ ب ج');
    expect(latest.odometerKm, 106000);
    expect(latest.visitNumber, 2);
    expect(latest.appliedRewardLabel, 'فلتر زيت مجاني');
    expect(latest.airFilterChanged, isTrue);
    expect(latest.price, 120);
    expect(latest.customerUsername, 'cust_one');
    expect(data.contacts['cust_one']?.name, 'أحمد محمد');
    expect(data.contacts['cust_one']?.phone, '0912345678');
  }, skip: skip);

  test('an unknown car is refused with a clear reason', () async {
    await expectLater(
      remote.recordOilChange(
        logId: const Uuid().v4(),
        vehicleId: const Uuid().v4(),
        odometerKm: 1,
        performedOn: DateTime.now(),
        oilBrand: '',
        oilType: '',
        oilFilterChanged: false,
        airFilterChanged: false,
        nextIntervalKm: 5000,
        nextIntervalMonths: 6,
      ),
      throwsA(isA<WorkshopRemoteRejected>()
          .having((e) => e.code, 'code', 'vehicle_not_found')),
    );
  }, skip: skip);
}
