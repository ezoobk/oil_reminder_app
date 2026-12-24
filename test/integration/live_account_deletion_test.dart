// Account deletion against a real Supabase project, with trial accounts only.
// Skipped unless ADDAD_LIVE_STATE is set. Two phases, because a new workshop
// waits for the admin to activate it:
//
//   flutter test --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=... \
//     test/integration/live_account_deletion_test.dart
//   with ADDAD_LIVE_STATE=/path/state.json and ADDAD_LIVE_PHASE=1, then =2.
//
// Phase 1: customer test (steps 1-4), then a trial workshop is created and
//          left pending. Phase 2 (after activation): the workshop serves a
//          trial customer and deletes itself; the customer's log stays.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/config/supabase_config.dart';
import 'package:oil_reminder_app/features/workshop/services/workshop_remote.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/services/photo_service.dart';
import 'package:oil_reminder_app/services/remote_auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

void main() {
  final statePath = Platform.environment['ADDAD_LIVE_STATE'];
  final phase = Platform.environment['ADDAD_LIVE_PHASE'] ?? '1';
  final skip = statePath == null || !SupabaseConfig.isConfigured
      ? 'no live project'
      : null;
  final auth = RemoteAuthService.instance;
  const password = 'Trial-pass-2026';
  final rand = Random().nextInt(1 << 32).toRadixString(36);

  Map<String, dynamic> readState() {
    final f = File(statePath!);
    return f.existsSync()
        ? (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>()
        : <String, dynamic>{};
  }

  void writeState(Map<String, dynamic> s) =>
      File(statePath!).writeAsStringSync(jsonEncode(s));

  SupabaseClient client() => Supabase.instance.client;

  Future<String> signUp(String username, AccountRole role) async {
    final r = await auth.signUp(
      username: username,
      password: password,
      displayName: 'تجربة حذف',
      role: role,
      shopName: role == AccountRole.workshop ? 'ورشة تجربة الحذف' : '',
    );
    expect(r.error, isNull, reason: 'sign-up $username');
    return client().auth.currentUser!.id;
  }

  Future<String> addCar(String ownerId) async {
    final id = const Uuid().v4();
    await client().from('vehicles').insert({
      'id': id,
      'owner_id': ownerId,
      'make': 'تويوتا',
      'model': 'كورولا',
      'nickname': 'سيارة تجربة',
    });
    return id;
  }

  setUpAll(() async {
    if (skip != null) return;
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: SupabaseConfig.url,
      anonKey: SupabaseConfig.anonKey,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    SupabaseConfig.markInitialized();
  });

  test('phase 1: a customer deletes their account', () async {
    final s = readState();
    final user = 'test_del_c_$rand';
    final uid = await signUp(user, AccountRole.customer);
    s['customer'] = user;
    writeState(s);
    debugPrint('step 1: signed up $user');

    final car = await addCar(uid);
    final photo = await PhotoService.instance.upload(
      Uint8List.fromList(base64Decode(
          '/9j/4AAQSkZJRgABAQEASABIAAD/2wBDAAMCAgICAgMCAgIDAwMDBAYEBAQEBAgGBgUGCQgKCgkICQkKDA8MCgsOCwkJDRENDg8QEBEQCgwSExIQEw8QEBD/yQALCAABAAEBAREA/8wABgAQEAX/2gAIAQEAAD8A0s8g/9k=')),
    );
    await client().from('maintenance_logs').insert({
      'id': const Uuid().v4(),
      'vehicle_id': car,
      'kind': 'oil_change',
      'performed_on': DateTime.now().toIso8601String().substring(0, 10),
      'odometer_km': 50000,
      'oil_brand': 'Total',
      'oil_viscosity': '5W-30',
      'receipt_url': photo,
    });
    final files = await client().storage.from('car-photos').list(path: uid);
    expect(files.where((f) => f.id != null), hasLength(1));
    debugPrint('step 1: car, oil change and invoice photo saved ($photo)');

    final wrong =
        await auth.deleteMyAccount(username: user, password: 'nope-123');
    expect(wrong, 'كلمة المرور غير صحيحة');
    final still = await client().storage.from('car-photos').list(path: uid);
    expect(still.where((f) => f.id != null), hasLength(1));
    debugPrint('step 2: wrong password refused, nothing deleted');

    final ok = await auth.deleteMyAccount(username: user, password: password);
    expect(ok, isNull);
    debugPrint('step 3: deleted with the right password');

    final again = await auth.signIn(username: user, password: password);
    expect(again.error, isNotNull);
    s['customer_deleted'] = true;
    s['customer_uid'] = uid;
    writeState(s);
    debugPrint('step 4: the deleted account can no longer sign in');

    // Prepare phase 2: a trial workshop, left pending for the admin.
    final ws = 'test_del_w_$rand';
    await signUp(ws, AccountRole.workshop);
    s['workshop'] = ws;
    writeState(s);
    await auth.signOut();
    debugPrint('phase 1 done; activate workshop $ws');
  }, skip: skip == null && phase == '1' ? null : (skip ?? 'phase 2 run'));

  test('phase 2: a workshop deletes itself; its log stays with the customer',
      () async {
    final s = readState();
    final ws = s['workshop'] as String;

    final cust = 'test_del_c2_$rand';
    final custUid = await signUp(cust, AccountRole.customer);
    s['customer2'] = cust;
    writeState(s);
    final car = await addCar(custUid);
    await auth.signOut();

    final signedIn = await auth.signIn(username: ws, password: password);
    expect(signedIn.error, isNull);
    final wsRow = await client()
        .from('workshops')
        .select('id, status')
        .eq('owner_id', client().auth.currentUser!.id)
        .single();
    expect(wsRow['status'], 'active', reason: 'activate $ws first');
    final remote = SupabaseWorkshopRemote(client: client());
    final res = await remote.recordOilChange(
      logId: const Uuid().v4(),
      vehicleId: car,
      odometerKm: 60000,
      performedOn: DateTime.now(),
      oilBrand: 'Shell',
      oilType: '5W-30',
      oilFilterChanged: true,
      airFilterChanged: false,
      nextIntervalKm: 5000,
      nextIntervalMonths: 6,
    );
    expect(res.linkStatus, 'active');
    debugPrint('step 5: trial workshop recorded an oil change');

    final deleted = await auth.deleteMyAccount(
      username: ws,
      password: password,
      workshopId: wsRow['id'] as String,
    );
    expect(deleted, isNull);
    s['workshop_deleted'] = true;
    writeState(s);
    debugPrint('step 5: workshop deleted itself');

    final back = await auth.signIn(username: cust, password: password);
    expect(back.error, isNull);
    final logs = await client()
        .from('maintenance_logs')
        .select('workshop_id, workshop_name, odometer_km')
        .eq('vehicle_id', car);
    expect(logs, hasLength(1));
    expect(logs.single['workshop_id'], isNull);
    expect(logs.single['workshop_name'], 'ورشة تجربة الحذف');
    final links = await client().from('workshop_links').select('id');
    expect(links, isEmpty);
    debugPrint('step 5: the oil change stays in the customer history');

    final gone = await auth.deleteMyAccount(username: cust, password: password);
    expect(gone, isNull);
    s['customer2_deleted'] = true;
    writeState(s);
    debugPrint('cleanup: trial customer 2 deleted');
  }, skip: skip == null && phase == '2' ? null : (skip ?? 'phase 1 run'));
}
