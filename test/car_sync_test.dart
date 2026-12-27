import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oil_reminder_app/models/oil_reminder_config.dart';
import 'package:oil_reminder_app/models/user_settings.dart';
import 'package:oil_reminder_app/screens/main_shell.dart';
import 'package:oil_reminder_app/services/car_outbox.dart';
import 'package:oil_reminder_app/services/car_sync_service.dart';
import 'package:oil_reminder_app/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _user = '00000000-0000-4000-8000-00000000000a';

/// In-memory stand-in for the server, following the rules in 0003_car_sync.sql.
class _FakeRemote implements CarRemote {
  bool online = true;
  String? rejectVehicleId;
  Future<void> Function(OutboxOp op)? onSend;
  final sent = <OutboxOp>[];
  final vehicles = <String, Map<String, dynamic>>{};
  final readings = <String, Map<String, dynamic>>{};
  final logs = <String, Map<String, dynamic>>{};

  @override
  String? userId = _user;

  @override
  Future<void> send(OutboxOp op) async {
    if (!online) throw TimeoutException('offline');
    await onSend?.call(op);
    if (op.vehicleId == rejectVehicleId) {
      throw const RowRejectedException('check');
    }
    sent.add(op);
    switch (op.kind) {
      case OutboxKind.vehicle:
        (vehicles[op.rowId] ??= {'deleted_at': null}).addAll(op.row);
      case OutboxKind.reading:
        if (!vehicles.containsKey(op.vehicleId)) {
          throw const RowRejectedException('no vehicle');
        }
        readings.putIfAbsent(op.rowId, () => op.row);
      case OutboxKind.log:
        (logs[op.rowId] ??= {'deleted_at': null}).addAll(op.row);
      case OutboxKind.deleteVehicle:
        vehicles[op.rowId]?['deleted_at'] = 'now';
      case OutboxKind.deleteLog:
        logs[op.rowId]?['deleted_at'] = 'now';
    }
  }

  int _odometer(String vehicleId) {
    final own = readings.values.where((r) => r['vehicle_id'] == vehicleId);
    var since = '';
    for (final r in own) {
      final at = r['recorded_at'] as String;
      if (r['is_correction'] == true && at.compareTo(since) > 0) since = at;
    }
    return own
        .where((r) => (r['recorded_at'] as String).compareTo(since) >= 0)
        .fold(0, (m, r) => (r['reading_km'] as int) > m ? r['reading_km'] : m);
  }

  @override
  Future<List<Map<String, dynamic>>> fetchVehicles(String ownerId) async {
    if (!online) throw TimeoutException('offline');
    return [
      for (final v in vehicles.values)
        if (v['deleted_at'] == null)
          {
            ...v,
            'current_odometer_km': _odometer(v['id'] as String),
            'maintenance_logs': [
              for (final l in logs.values)
                if (l['vehicle_id'] == v['id']) {...l},
            ],
          },
    ];
  }
}

OilReminderConfig _car({String? id, int km = 50000, DateTime? at}) =>
    OilReminderConfig.initial(id: id ?? CarOutbox.newId()).copyWith(
      carName: 'كامري',
      make: 'تويوتا',
      currentKm: km,
      lastChangeKm: 48000,
      currentKmUpdatedAt: at ?? DateTime(2026, 12, 1),
    );

OilHistoryEntry _entry({String? id, String? receipt}) => OilHistoryEntry(
      id: id ?? CarOutbox.newId(),
      changedAt: DateTime(2026, 11, 20, 14, 30),
      odometerKm: 48000,
      costLyd: 120.5,
      receiptImagePath: receipt,
    );

void main() {
  late StorageService storage;
  late _FakeRemote remote;
  late CarSyncService sync;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService();
    remote = _FakeRemote();
    sync = CarSyncService(storage: storage, remote: remote);
  });

  Future<int> pending() async =>
      CarOutbox.read(await SharedPreferences.getInstance(), _user).length;
  Future<List<OilReminderConfig>> cars() => storage.loadCars(accountId: _user);

  /// Simulates a second, freshly installed phone on the same account.
  Future<List<OilReminderConfig>> loadOnNewPhone() async {
    SharedPreferences.setMockInitialValues({});
    await CarSyncService(storage: StorageService(), remote: remote).sync(_user);
    return StorageService().loadCars(accountId: _user);
  }

  test('changes made offline stay on the phone and are sent later', () async {
    remote.online = false;
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    final offline = await sync.sync(_user);

    expect(offline.reachedServer, isFalse);
    expect(offline.pendingCount, 2); // car + first reading
    expect((await cars()).single.currentKm, 50000);

    remote.online = true;
    final online = await sync.sync(_user);
    expect(online.pendingCount, 0);
    expect(remote.vehicles.keys, [car.id]);
    expect(remote.readings, hasLength(1));
  });

  test('a new phone gets the car, its odometer and its history', () async {
    final car = _car().copyWith(
      history: [_entry()],
      insuranceExpiryDate: DateTime(2027, 3, 5),
    );
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);

    final restored = (await loadOnNewPhone()).single;
    expect(restored.id, car.id);
    expect(restored.carName, 'كامري');
    expect(restored.currentKm, 50000);
    expect(restored.insuranceExpiryDate, DateTime(2027, 3, 5));
    expect(restored.history.single.costLyd, 120.5);
    expect(restored.history.single.changedAt, DateTime(2026, 11, 20));
  });

  test('saving without changes queues nothing', () async {
    final car = _car().copyWith(history: [_entry()]);
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    await storage.saveCars(await cars(), accountId: _user);
    expect(await pending(), 0);
  });

  test('higher reading from another phone wins; a correction lowers it',
      () async {
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    remote.readings['other'] = {
      'vehicle_id': car.id,
      'reading_km': 52000,
      'recorded_at': DateTime(2026, 12, 5).toUtc().toIso8601String(),
      'is_correction': false,
    };

    await storage.saveCars(
      [
        car.copyWith(
            currentKm: 51000, currentKmUpdatedAt: DateTime(2026, 12, 3))
      ],
      accountId: _user,
    );
    await sync.sync(_user);
    expect((await cars()).single.currentKm, 52000);

    await storage.saveCars(
      [
        (await cars()).single.copyWith(
              currentKm: 51500,
              currentKmUpdatedAt: DateTime(2026, 12, 6),
            ),
      ],
      accountId: _user,
    );
    await sync.sync(_user);
    expect((await cars()).single.currentKm, 51500);
  });

  test('deletes reach the server; a missing row alone deletes nothing',
      () async {
    final entry = _entry();
    final a = _car().copyWith(history: [entry]);
    final b = _car();
    await storage.saveCars([a, b], accountId: _user);
    await sync.sync(_user);

    // A stale screen saves without the history entry and without car b.
    await storage.saveCars([a.copyWith(history: [])], accountId: _user);
    await sync.sync(_user);
    expect(await cars(), hasLength(2));
    expect((await cars()).first.history, hasLength(1));

    await storage.saveCars(
      [a.copyWith(history: [])],
      accountId: _user,
      deletedCarIds: {b.id},
      deletedEntryIds: {entry.id},
    );
    await sync.sync(_user);
    expect((await cars()).single.history, isEmpty);
    expect(remote.vehicles[b.id]!['deleted_at'], isNotNull);
  });

  test('a car deleted on another phone disappears here', () async {
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    remote.vehicles[car.id]!['deleted_at'] = 'now';
    await sync.sync(_user);
    expect(await cars(), isEmpty);
  });

  test('a refused car is kept locally and does not block other cars', () async {
    final bad = _car();
    final good = _car();
    remote.rejectVehicleId = bad.id;
    await storage.saveCars([bad, good], accountId: _user);
    final result = await sync.sync(_user);

    expect(remote.vehicles.keys, [good.id]);
    expect(result.pendingCount, 2);
    expect((await cars()).map((c) => c.id), [bad.id, good.id]);
    // Reported as refused, not as waiting for a connection.
    expect(result.reachedServer, isTrue);
    expect(result.refusedCarIds, {bad.id});
  });

  test('an edit made while the car is being sent is not lost', () async {
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    remote.onSend = (op) async {
      remote.onSend = null;
      await storage.saveCars(
        [car.copyWith(carName: 'الاسم الجديد')],
        accountId: _user,
      );
    };
    final first = await sync.sync(_user);
    expect(first.pendingCount, 1);
    expect((await cars()).single.carName, 'الاسم الجديد');
    await sync.sync(_user);
    expect(remote.vehicles[car.id]!['nickname'], 'الاسم الجديد');
  });

  test('server data is not merged while a form is open', () async {
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    remote.vehicles[car.id]!['nickname'] = 'من هاتف آخر';
    final result = await sync.sync(_user, canMerge: () => false);
    expect(result.mergedCars, isNull);
    expect((await cars()).single.carName, 'كامري');
  });

  test('receipt photo path, which only this phone has, survives a merge',
      () async {
    final car = _car().copyWith(history: [_entry(receipt: '/photo.jpg')]);
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    final entry = (await cars()).single.history.single;
    expect(entry.receiptImagePath, '/photo.jpg');
    expect(entry.changedAt, DateTime(2026, 11, 20, 14, 30));
  });

  test('the invoice photo path reaches a new phone', () async {
    final car =
        _car().copyWith(history: [_entry(receipt: '$_user/receipt-1.jpg')]);
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    expect(remote.logs.values.single['receipt_url'], '$_user/receipt-1.jpg');
    final other = await loadOnNewPhone();
    expect(
        other.single.history.single.receiptImagePath, '$_user/receipt-1.jpg');
  });

  test('an odometer photo goes with its own reading only', () async {
    final car = _car(km: 50000);
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    final withPhoto = car.copyWith(
      currentKm: 50400,
      currentKmUpdatedAt: DateTime(2026, 12, 5),
      odometerPhotoPath: '$_user/odo-1.jpg',
      odometerPhotoKm: 50400,
    );
    await storage.saveCars([withPhoto], accountId: _user);
    await sync.sync(_user);
    final later = (await cars()).single.copyWith(
          currentKm: 50900,
          currentKmUpdatedAt: DateTime(2026, 12, 9),
        );
    await storage.saveCars([later], accountId: _user);
    await sync.sync(_user);
    final photos = {
      for (final r in remote.readings.values) r['reading_km']: r['photo_url'],
    };
    expect(photos[50400], '$_user/odo-1.jpg');
    expect(photos[50900], isNull);
  });

  test('cars saved before sync existed are upgraded and uploaded', () async {
    final old = _car(id: 'car-123').copyWith(history: [_entry(id: '1700')]);
    final prefs = await SharedPreferences.getInstance();
    await storage.writeCars(prefs, _user, [old]);

    await sync.prepare(_user);
    await sync.prepare(_user);
    await sync.sync(_user);

    final car = (await cars()).single;
    expect(CarOutbox.isServerId(car.id), isTrue);
    expect(remote.vehicles.keys, [car.id]);
    expect(remote.logs.keys, [car.history.single.id]);
  });

  test('another account or no session is never synced', () async {
    await storage.saveCars([_car()], accountId: _user);
    remote.userId = null;
    await sync.sync(_user);
    expect(remote.sent, isEmpty);
    expect(await cars(), hasLength(1));

    await storage.saveCars([_car()], accountId: 'acc-local');
    expect(
      CarOutbox.read(await SharedPreferences.getInstance(), 'acc-local'),
      isEmpty,
    );
  });

  testWidgets('main screen restores cars, and shows when changes are unsent',
      (tester) async {
    final car = _car();
    await storage.saveCars([car], accountId: _user);
    await sync.sync(_user);
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MainShell(
          account: UserAccount(
            id: _user,
            username: 'user_a',
            passwordHash: '',
            salt: '',
            profile: UserProfile.initial(),
            createdAt: DateTime(2026),
          ),
          onAccountUpdated: (_) {},
          onLoggedOut: () {},
          carSync: sync,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('كامري'), findsWidgets);
    expect(find.textContaining('محفوظة على الهاتف'), findsNothing);

    remote.online = false;
    await tester.ensureVisible(find.text('تحديث قراءة العداد'));
    await tester.tap(find.text('تحديث قراءة العداد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '50700');
    await tester.tap(find.text('حفظ القراءة'));
    await tester.pumpAndSettle();
    expect(find.textContaining('محفوظة على الهاتف'), findsOneWidget);

    // Connection returns: the automatic retry sends it and clears the notice.
    remote.online = true;
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(find.textContaining('محفوظة على الهاتف'), findsNothing);
    expect(remote.readings.values.map((r) => r['reading_km']), contains(50700));

    await tester.pumpWidget(const SizedBox());
  });
}
