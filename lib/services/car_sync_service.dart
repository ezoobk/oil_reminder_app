import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/oil_reminder_config.dart';
import 'car_outbox.dart';
import 'storage_service.dart';

/// The server refused one specific row (as opposed to being unreachable).
class RowRejectedException implements Exception {
  const RowRejectedException(this.message);
  final String message;

  @override
  String toString() => 'RowRejectedException: $message';
}

/// Server side of car sync; replaced by a fake in tests.
abstract class CarRemote {
  /// Id of the signed-in server user, or null when there is no session.
  String? get userId;

  /// Throws [RowRejectedException] when the server refuses the row, and any
  /// other error when it could not be reached.
  Future<void> send(OutboxOp op);

  /// Live `vehicles` rows with their `maintenance_logs` nested.
  Future<List<Map<String, dynamic>>> fetchVehicles(String ownerId);
}

class SupabaseCarRemote implements CarRemote {
  const SupabaseCarRemote();

  static const Duration _timeout = Duration(seconds: 20);

  SupabaseClient get _client => SupabaseConfig.clientOrNull!;

  @override
  String? get userId => SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  @override
  Future<void> send(OutboxOp op) async {
    final deletedAt = {'deleted_at': DateTime.now().toUtc().toIso8601String()};
    try {
      await switch (op.kind) {
        OutboxKind.vehicle => _client.from('vehicles').upsert(op.row),
        OutboxKind.reading => _client
            .from('odometer_readings')
            .upsert(op.row, ignoreDuplicates: true),
        OutboxKind.log => _client.from('maintenance_logs').upsert(op.row),
        OutboxKind.deleteVehicle =>
          _client.from('vehicles').update(deletedAt).eq('id', op.rowId),
        OutboxKind.deleteLog =>
          _client.from('maintenance_logs').update(deletedAt).eq('id', op.rowId),
      }
          .timeout(_timeout);
    } on PostgrestException catch (e) {
      throw RowRejectedException('${op.kind.name} ${e.code}: ${e.message}');
    }
  }

  @override
  Future<List<Map<String, dynamic>>> fetchVehicles(String ownerId) => _client
      .from('vehicles')
      .select('*, maintenance_logs(*)')
      .eq('owner_id', ownerId)
      .isFilter('deleted_at', null)
      .order('created_at', ascending: true)
      .timeout(_timeout);
}

class CarSyncResult {
  const CarSyncResult({
    this.mergedCars,
    this.pendingCount = 0,
    this.reachedServer = false,
    this.refusedCarIds = const {},
  });

  /// Cars the server refused (invalid data): they wait for the owner to
  /// correct them, not for a connection.
  final Set<String> refusedCarIds;

  /// Cars after merging server data, or null when nothing was merged.
  final List<OilReminderConfig>? mergedCars;
  final int pendingCount;
  final bool reachedServer;
}

/// Sends queued car changes to the server, then merges what the server has.
///
/// The device copy is always written first, so every screen keeps working
/// offline. A car with unsent changes is never overwritten by the server copy.
class CarSyncService {
  CarSyncService({StorageService? storage, CarRemote? remote})
      : _storage = storage ?? StorageService(),
        _remote = remote ?? const SupabaseCarRemote();

  final StorageService _storage;
  final CarRemote _remote;

  Future<CarSyncResult>? _running;
  Future<CarSyncResult>? _queued;

  bool isEnabledFor(String accountId) => _remote.userId == accountId;

  /// Gives cars created before sync existed a server-compatible id and queues
  /// them. Call before loading cars for the screens.
  Future<void> prepare(String accountId) async {
    if (!isEnabledFor(accountId)) return;
    await CarOutbox.synchronized(() async {
      final prefs = await SharedPreferences.getInstance();
      final cars = _storage.readCars(prefs, accountId);
      final isLegacy = cars.any((car) =>
          !CarOutbox.isServerId(car.id) ||
          car.history.any((entry) => !CarOutbox.isServerId(entry.id)));
      if (!isLegacy) return;

      final newIds = <String, String>{};
      final upgraded = [
        for (final car in cars)
          car.copyWith(
            id: CarOutbox.isServerId(car.id)
                ? car.id
                : newIds[car.id] = CarOutbox.newId(),
            history: [
              for (final entry in car.history)
                CarOutbox.isServerId(entry.id)
                    ? entry
                    : OilHistoryEntry.fromJson({
                        ...entry.toJson(),
                        'id': CarOutbox.newId(),
                      }),
            ],
          ),
      ];
      final reminders = await _storage.loadCustomReminders(
        cars: cars,
        accountId: accountId,
      );
      await _storage.saveCustomReminders(
        [
          for (final reminder in reminders)
            newIds.containsKey(reminder.carId)
                ? reminder.copyWith(carId: newIds[reminder.carId])
                : reminder,
        ],
        accountId: accountId,
      );
      await CarOutbox.recordChanges(
        prefs,
        accountId: accountId,
        before: [
          for (final car in cars)
            if (CarOutbox.isServerId(car.id)) car,
        ],
        after: upgraded,
      );
      await _storage.writeCars(prefs, accountId, upgraded);
    });
  }

  /// Pushes then pulls. A call made while another is running waits for it and
  /// then runs again, so changes saved meanwhile are not left behind.
  ///
  /// [canMerge] is checked just before server data replaces local data; return
  /// false while a form is open, so it does not save over newer data.
  Future<CarSyncResult> sync(String accountId, {bool Function()? canMerge}) {
    final running = _running;
    if (running != null) {
      return _queued ??= running.then((_) {
        _queued = null;
        return sync(accountId, canMerge: canMerge);
      });
    }
    return _running =
        _sync(accountId, canMerge).whenComplete(() => _running = null);
  }

  Future<CarSyncResult> _sync(
    String accountId,
    bool Function()? canMerge,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    int pending() => CarOutbox.read(prefs, accountId).length;
    if (!isEnabledFor(accountId)) return CarSyncResult(pendingCount: pending());

    try {
      final refused = await _push(prefs, accountId);
      final rows = await _remote.fetchVehicles(accountId);
      final merged = await CarOutbox.synchronized(() async {
        if (canMerge != null && !canMerge()) return null;
        final cars = _merge(
          local: _storage.readCars(prefs, accountId),
          rows: rows,
          pending: CarOutbox.read(prefs, accountId),
        );
        await _storage.writeCars(prefs, accountId, cars);
        return cars;
      });
      return CarSyncResult(
        mergedCars: merged,
        pendingCount: pending(),
        reachedServer: true,
        refusedCarIds: refused,
      );
    } catch (e) {
      debugPrint('CarSyncService: will retry later: $e');
      return CarSyncResult(pendingCount: pending());
    }
  }

  /// Sends ops in order. A refused row stays queued and holds back only the
  /// rest of its own car; losing the connection stops the whole push.
  /// Returns the cars the server refused.
  Future<Set<String>> _push(SharedPreferences prefs, String accountId) async {
    final blockedCars = <String>{};
    for (final op in CarOutbox.read(prefs, accountId)) {
      if (blockedCars.contains(op.vehicleId)) continue;
      try {
        await _remote.send(op);
      } on RowRejectedException catch (e) {
        debugPrint('CarSyncService: $e');
        blockedCars.add(op.vehicleId);
        continue;
      }
      await CarOutbox.synchronized(() => CarOutbox.write(
            prefs,
            accountId,
            CarOutbox.read(prefs, accountId)
                .where((o) => o.opId != op.opId)
                .toList(),
          ));
    }
    return blockedCars;
  }

  static List<OilReminderConfig> _merge({
    required List<OilReminderConfig> local,
    required List<Map<String, dynamic>> rows,
    required List<OutboxOp> pending,
  }) {
    final pendingCars = {for (final op in pending) op.vehicleId};
    final localById = {for (final car in local) car.id: car};
    final rowById = {for (final row in rows) row['id'] as String: row};
    return [
      // Keep the order the user already sees, then add cars from other devices.
      for (final car in local)
        if (pendingCars.contains(car.id))
          car
        else if (rowById[car.id] case final row?)
          CarOutbox.carFromRow(row, local: car),
      for (final row in rows)
        if (!localById.containsKey(row['id']) &&
            !pendingCars.contains(row['id']))
          CarOutbox.carFromRow(row),
    ];
  }
}
