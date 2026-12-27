// Runs the app's Supabase clients against a real PostgREST on the local test
// database, as one flow: workshop A records, workshop B asks, the customer
// approves and reviews. Skipped unless ADDAD_PGRST_URL, ADDAD_WS_TOKEN,
// ADDAD_WS_ID, ADDAD_WS2_TOKEN and ADDAD_CUST_TOKEN are set
// (see supabase/README.md, «اختبار مع PostgREST»).
//
// Expects the seed in supabase/tests/pgrst_seed.sql: one active workshop,
// one customer with one car (30000000-…-0001) and no changes yet.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/features/workshop/models/workshop_models.dart';
import 'package:oil_reminder_app/features/workshop/services/customer_workshop_remote.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

void main() {
  final env = Platform.environment;
  final url = env['ADDAD_PGRST_URL'];
  final token = env['ADDAD_WS_TOKEN'];
  final workshopId = env['ADDAD_WS_ID'];
  final token2 = env['ADDAD_WS2_TOKEN'];
  final custToken = env['ADDAD_CUST_TOKEN'];
  final skip = url == null ||
          token == null ||
          workshopId == null ||
          token2 == null ||
          custToken == null
      ? 'no local PostgREST'
      : null;
  const customerId = '00000000-0000-0000-0000-0000000000a1';
  const carId = '30000000-0000-0000-0000-000000000001';

  late SupabaseWorkshopRemote remote;
  late SupabaseWorkshopRemote remote2;
  late SupabaseCustomerWorkshopRemote customer;
  setUpAll(() {
    if (skip != null) return;
    remote = SupabaseWorkshopRemote(
      client: SupabaseClient(url!, 'anon', accessToken: () async => token),
    );
    remote2 = SupabaseWorkshopRemote(
      client: SupabaseClient(url, 'anon', accessToken: () async => token2),
    );
    customer = SupabaseCustomerWorkshopRemote(
      client: SupabaseClient(url, 'anon', accessToken: () async => custToken),
      userId: customerId,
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

  test('the customer sees their workshop, its rules and counted visits',
      () async {
    final links = await customer.fetchLinks();
    expect(links, hasLength(1));
    final l = links.single;
    expect(l.isActive, isTrue);
    expect(l.vehicleId, carId);
    expect(l.workshop.shopName, 'ورشة أ');
    expect(l.countedVisits, 2);
    expect(l.rules.single.giftTitle, 'فلتر زيت مجاني');
  }, skip: skip);

  test('workshop B asks; the customer approves; the car moves', () async {
    final asked = await remote2.recordOilChange(
      logId: const Uuid().v4(),
      vehicleId: carId,
      odometerKm: 111000,
      performedOn: DateTime.now(),
      oilBrand: 'Shell',
      oilType: '5W-30',
      oilFilterChanged: true,
      airFilterChanged: false,
      nextIntervalKm: 5000,
      nextIntervalMonths: 6,
    );
    expect(asked.isPending, isTrue);

    var links = await customer.fetchLinks();
    final pending = links.singleWhere((l) => l.isPending);
    expect(pending.workshop.shopName, 'ورشة ب');
    expect(pending.countedVisits, 0);

    await customer.respond(pending.linkId, approve: true, reason: 'السعر');
    links = await customer.fetchLinks();
    expect(links, hasLength(1));
    expect(links.single.workshop.shopName, 'ورشة ب');
    expect(links.single.isActive, isTrue);
    expect(links.single.countedVisits, 1);
  }, skip: skip);

  test('a private review is saved, then changed, for a visited workshop',
      () async {
    await customer.submitReview(
      workshopId: workshopId!,
      rating: 3,
      comment: 'جيد',
    );
    await customer.submitReview(
      workshopId: workshopId,
      rating: 5,
      comment: 'ممتاز',
    );
  }, skip: skip);

  test('card rules: a tyre visit counts only once the workshop allows it',
      () async {
    // The car is now with workshop B (previous test).
    Future<RemoteServiceResult> tyres() => remote2.recordOilChange(
          logId: const Uuid().v4(),
          vehicleId: carId,
          odometerKm: 112000,
          performedOn: DateTime.now(),
          oilBrand: '',
          oilType: '',
          oilFilterChanged: false,
          airFilterChanged: false,
          nextIntervalKm: 5000,
          nextIntervalMonths: 6,
          kind: WorkshopServiceKind.tires,
        );
    final notCounted = await tyres();
    expect(notCounted.visitNumber, isNull);
    var links = await customer.fetchLinks();
    expect(links.single.countedVisits, 1);

    await remote2.saveCardSettings((
      scope: LoyaltyTrackingScope.perCar,
      anyService: true,
      expiryMonths: 12,
    ));
    final counted = await tyres();
    expect(counted.visitNumber, 2);
    links = await customer.fetchLinks();
    expect(links.single.countedVisits, 2);

    final ws2 = links.single.workshop.id;
    final data = await remote2.fetch(ws2);
    expect(data.settings?.anyService, isTrue);
    expect(data.settings?.expiryMonths, 12);
    expect(
      data.records.where((r) => r.serviceKind == WorkshopServiceKind.tires),
      hasLength(2),
    );
  }, skip: skip);

  test('a profile edit reaches the customer\'s «ورشتي»', () async {
    var links = await customer.fetchLinks();
    final ws2 = links.single.workshop;
    await remote2.saveProfile(ws2.copyWith(
      phoneNumber: '0921111111',
      workingHours: 'يومياً 9 ص - 9 م',
      description: 'زيوت أصلية',
    ));
    links = await customer.fetchLinks();
    expect(links.single.workshop.phoneNumber, '0921111111');
    expect(links.single.workshop.workingHours, 'يومياً 9 ص - 9 م');
    final data = await remote2.fetch(ws2.id);
    final mine = WorkshopRemoteData.applyProfileRow(ws2, data.workshopRow);
    expect(mine.description, 'زيوت أصلية');
  }, skip: skip);

  test('the car code: the owner reads and renews it, a workshop resolves it',
      () async {
    final owner =
        SupabaseClient(url!, 'anon', accessToken: () async => custToken);
    final row = await owner
        .from('vehicles')
        .select('qr_token')
        .eq('id', carId)
        .single();
    final token = row['qr_token'] as String;
    expect(token, matches(RegExp(r'^ADD-[A-Z0-9]{4}-[A-Z0-9]{4}$')));

    final car = await remote.resolveCarQr(token);
    expect(car.data.carId, carId);
    expect(car.data.plate, isNotEmpty);
    expect(car.data.vin, isEmpty);

    final fresh =
        await owner.rpc('rotate_car_qr', params: {'p_vehicle_id': carId});
    expect(fresh, isNot(token));
    await expectLater(
      remote.resolveCarQr(token),
      throwsA(isA<WorkshopRemoteRejected>()
          .having((e) => e.code, 'code', 'qr_not_found')),
    );
    expect((await remote.resolveCarQr(fresh as String)).data.carId, carId);

    // A customer account sees nothing.
    await expectLater(
      SupabaseWorkshopRemote(client: owner).resolveCarQr(fresh),
      throwsA(isA<WorkshopRemoteRejected>()
          .having((e) => e.code, 'code', 'workshop_only')),
    );
  }, skip: skip);

  test('a workshop finds the customer\'s cars by their registered phone',
      () async {
    final cars = await remote.findCarsByPhone('+218 91 234 5678');
    expect(cars.map((c) => c.data.carId), contains(carId));
    expect(cars.first.data.vin, isEmpty);
    expect(await remote.findCarsByPhone('0912345670'), isEmpty);
    await expectLater(
      remote.findCarsByPhone('5678'),
      throwsA(isA<WorkshopRemoteRejected>()
          .having((e) => e.code, 'code', 'invalid_phone')),
    );
  }, skip: skip);
}
