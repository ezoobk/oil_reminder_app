import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/oil_reminder_config.dart';

enum OutboxKind { vehicle, reading, log, deleteVehicle, deleteLog }

/// One server write waiting to be sent. Every op is safe to send twice.
class OutboxOp {
  const OutboxOp({
    required this.opId,
    required this.kind,
    required this.vehicleId,
    required this.rowId,
    this.row = const {},
  });

  final String opId;
  final OutboxKind kind;
  final String vehicleId;

  /// Primary key of the affected server row.
  final String rowId;
  final Map<String, dynamic> row;

  Map<String, dynamic> toJson() => {
        'opId': opId,
        'kind': kind.name,
        'vehicleId': vehicleId,
        'rowId': rowId,
        'row': row,
      };

  static OutboxOp? fromJson(Map<String, dynamic> json) {
    final kind = OutboxKind.values.asNameMap()[json['kind']];
    if (kind == null) return null;
    return OutboxOp(
      opId: json['opId'] as String,
      kind: kind,
      vehicleId: json['vehicleId'] as String,
      rowId: json['rowId'] as String,
      row: (json['row'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
  }
}

/// Persistent queue of car changes, one per account, kept on the device until
/// the server accepts them.
class CarOutbox {
  const CarOutbox._();

  static const Uuid _uuid = Uuid();

  static String newId() => _uuid.v4();

  static bool isServerId(String id) => Uuid.isValidUUID(fromString: id);

  static String _keyFor(String accountId) => 'oil_sync_outbox_acc_$accountId';

  static Future<void>? _tail;

  /// Runs [action] alone: saving cars and merging server data both
  /// read-modify-write the same keys, so they must never interleave.
  static Future<T> synchronized<T>(Future<T> Function() action) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    try {
      if (previous != null) await previous;
      return await action();
    } finally {
      if (identical(_tail, done.future)) _tail = null;
      done.complete();
    }
  }

  static List<OutboxOp> read(SharedPreferences prefs, String accountId) {
    final raw = prefs.getString(_keyFor(accountId));
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List)
        .whereType<Map<String, dynamic>>()
        .map(OutboxOp.fromJson)
        .whereType<OutboxOp>()
        .toList();
  }

  static Future<void> write(
    SharedPreferences prefs,
    String accountId,
    List<OutboxOp> ops,
  ) =>
      prefs.setString(
        _keyFor(accountId),
        jsonEncode(ops.map((op) => op.toJson()).toList()),
      );

  /// Queues whatever changed between [before] and [after].
  ///
  /// Deletions are passed explicitly, never inferred from a missing row: a
  /// screen holding an older copy must not delete data added elsewhere.
  static Future<void> recordChanges(
    SharedPreferences prefs, {
    required String accountId,
    required List<OilReminderConfig> before,
    required List<OilReminderConfig> after,
    Set<String> deletedCarIds = const {},
    Set<String> deletedEntryIds = const {},
  }) async {
    final ops = read(prefs, accountId);
    final oldById = {for (final car in before) car.id: car};

    for (final car in after) {
      final old = oldById[car.id];
      final row = vehicleRow(car, ownerId: accountId);
      if (old == null ||
          jsonEncode(vehicleRow(old, ownerId: accountId)) != jsonEncode(row)) {
        _put(ops, OutboxKind.vehicle, car.id, car.id, row);
      }
      if (old == null || old.currentKm != car.currentKm) {
        final readingId = newId();
        _put(ops, OutboxKind.reading, car.id, readingId, {
          'id': readingId,
          'vehicle_id': car.id,
          'reading_km': car.currentKm,
          'source': 'manual',
          'recorded_by': accountId,
          'recorded_at': car.currentKmUpdatedAt.toUtc().toIso8601String(),
          'is_correction': old != null && car.currentKm < old.currentKm,
          if (car.currentOdometerPhoto != null)
            'photo_url': car.currentOdometerPhoto,
        });
      }
      final oldLogs = {
        for (final entry in old?.history ?? const <OilHistoryEntry>[])
          entry.id: jsonEncode(logRow(entry, vehicleId: car.id)),
      };
      for (final entry in car.history) {
        if (deletedEntryIds.contains(entry.id)) continue;
        final logData = logRow(entry, vehicleId: car.id);
        if (oldLogs[entry.id] != jsonEncode(logData)) {
          _put(ops, OutboxKind.log, car.id, entry.id, logData);
        }
      }
    }

    for (final car in before) {
      for (final entry in car.history) {
        if (deletedEntryIds.contains(entry.id)) {
          _put(ops, OutboxKind.deleteLog, car.id, entry.id, const {});
        }
      }
    }
    for (final id in deletedCarIds) {
      _put(ops, OutboxKind.deleteVehicle, id, id, const {});
    }
    await write(prefs, accountId, ops);
  }

  /// Adds an op, or refreshes a pending one for the same row in its original
  /// place so that a car is always sent before its readings. The new opId keeps
  /// a push already in flight from clearing the newer version.
  static void _put(
    List<OutboxOp> ops,
    OutboxKind kind,
    String vehicleId,
    String rowId,
    Map<String, dynamic> row,
  ) {
    final op = OutboxOp(
      opId: newId(),
      kind: kind,
      vehicleId: vehicleId,
      rowId: rowId,
      row: row,
    );
    final index = ops.indexWhere((o) => o.kind == kind && o.rowId == rowId);
    if (index >= 0) {
      ops[index] = op;
    } else {
      ops.add(op);
    }
  }

  // ------------------------------------------------------------------
  // Row mapping
  // ------------------------------------------------------------------

  static String? _date(DateTime? d) => d == null
      ? null
      : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parse(Object? value) =>
      value is String ? DateTime.tryParse(value)?.toLocal() : null;

  /// The odometer is left out: the server derives it from the readings.
  static Map<String, dynamic> vehicleRow(
    OilReminderConfig car, {
    required String ownerId,
  }) =>
      {
        'id': car.id,
        'owner_id': ownerId,
        'nickname': car.carName,
        'make': car.make,
        'model': car.model,
        'manufacture_year': car.manufactureYear,
        'vin': car.vin,
        'plate_number': car.plateNumber,
        'insurance_expiry': _date(car.insuranceExpiryDate),
        'inspection_expiry': _date(car.inspectionExpiryDate),
        'road_tax_expiry': _date(car.roadStampExpiryDate),
        'last_change_date': _date(car.lastChangeDate),
        'last_change_odometer_km': car.lastChangeKm,
        'interval_months': car.intervalMonths,
        'interval_km': car.intervalKm,
        'early_warning_days': car.earlyWarningDays,
        'early_warning_km': car.earlyWarningKm,
        'reminder_hour': car.reminderHour,
        'reminder_minute': car.reminderMinute,
        'weekly_check_in': car.weeklyOdometerCheckIn,
        'oil_brand': car.oilBrand,
        'oil_viscosity': car.oilType,
        // Only once set (fleets, migration 0019): other cars send no new column.
        if (car.groupLabel != null) 'group_label': car.groupLabel!.trim(),
      };

  static Map<String, dynamic> logRow(
    OilHistoryEntry entry, {
    required String vehicleId,
  }) =>
      {
        'id': entry.id,
        'vehicle_id': vehicleId,
        'kind': 'oil_change',
        'performed_on': _date(entry.changedAt),
        'odometer_km': entry.odometerKm,
        'oil_brand': entry.oilBrand,
        'oil_viscosity': entry.oilType,
        'oil_filter': entry.oilFilterChanged,
        'air_filter': entry.airFilterChanged,
        'cost_lyd': entry.costLyd,
        'notes': entry.notes,
        'workshop_name': entry.workshopName,
        // Storage path of the invoice photo (private bucket car-photos).
        if (entry.receiptImagePath != null &&
            entry.receiptImagePath!.isNotEmpty)
          'receipt_url': entry.receiptImagePath,
      };

  /// Builds a car from a `vehicles` row with nested `maintenance_logs`.
  /// [local] supplies the fields that exist only on this device.
  static OilReminderConfig carFromRow(
    Map<String, dynamic> row, {
    OilReminderConfig? local,
  }) {
    final localEntries = {
      for (final entry in local?.history ?? const <OilHistoryEntry>[])
        entry.id: entry,
    };
    final now = DateTime.now();
    final history = [
      for (final log in (row['maintenance_logs'] as List? ?? const [])
          .whereType<Map<String, dynamic>>())
        if (log['deleted_at'] == null && log['kind'] == 'oil_change')
          _entryFromRow(log, localEntries[log['id']]),
    ]..sort((a, b) {
        final byDate = b.changedAt.compareTo(a.changedAt);
        return byDate != 0 ? byDate : b.odometerKm.compareTo(a.odometerKm);
      });
    final lastChange = _parse(row['last_change_date']);

    return OilReminderConfig(
      id: row['id'] as String,
      carName: OilReminderConfig.cleanCarName(row['nickname'] as String? ?? ''),
      make: row['make'] as String? ?? '',
      model: row['model'] as String? ?? '',
      manufactureYear: (row['manufacture_year'] as num?)?.toInt(),
      vin: row['vin'] as String? ?? '',
      plateNumber: row['plate_number'] as String? ?? '',
      insuranceExpiryDate: _parse(row['insurance_expiry']),
      inspectionExpiryDate: _parse(row['inspection_expiry']),
      roadStampExpiryDate: _parse(row['road_tax_expiry']),
      lastChangeDate: lastChange ?? local?.lastChangeDate ?? now,
      lastChangeKm: (row['last_change_odometer_km'] as num?)?.toInt() ?? 0,
      currentKm: (row['current_odometer_km'] as num?)?.toInt() ?? 0,
      currentKmUpdatedAt: _parse(row['odometer_updated_at']) ??
          local?.currentKmUpdatedAt ??
          now,
      intervalMonths: (row['interval_months'] as num?)?.toInt() ?? 6,
      intervalKm: (row['interval_km'] as num?)?.toInt() ?? 5000,
      earlyWarningDays: (row['early_warning_days'] as num?)?.toInt() ?? 7,
      earlyWarningKm: (row['early_warning_km'] as num?)?.toInt() ?? 500,
      reminderHour: (row['reminder_hour'] as num?)?.toInt() ?? 9,
      reminderMinute: (row['reminder_minute'] as num?)?.toInt() ?? 0,
      weeklyOdometerCheckIn: row['weekly_check_in'] as bool? ?? true,
      oilBrand: row['oil_brand'] as String? ?? '',
      oilType: row['oil_viscosity'] as String? ?? '',
      history: history,
      odometerPhotoPath: local?.odometerPhotoPath,
      odometerPhotoKm: local?.odometerPhotoKm,
      // Server-made (0014); never sent back in vehicleRow.
      qrToken: row['qr_token'] as String? ?? local?.qrToken,
      groupLabel: row['group_label'] as String? ?? local?.groupLabel,
    );
  }

  static OilHistoryEntry _entryFromRow(
    Map<String, dynamic> row,
    OilHistoryEntry? local,
  ) {
    final performedOn = _parse(row['performed_on']) ?? DateTime.now();
    final sameDay =
        local != null && _date(local.changedAt) == _date(performedOn);
    return OilHistoryEntry(
      id: row['id'] as String,
      changedAt: sameDay ? local.changedAt : performedOn,
      odometerKm: (row['odometer_km'] as num?)?.toInt() ?? 0,
      oilBrand: row['oil_brand'] as String? ?? '',
      oilType: row['oil_viscosity'] as String? ?? '',
      oilFilterChanged: row['oil_filter'] as bool? ?? false,
      airFilterChanged: row['air_filter'] as bool? ?? false,
      notes: row['notes'] as String? ?? '',
      costLyd: (row['cost_lyd'] as num?)?.toDouble(),
      workshopName: row['workshop_name'] as String? ?? '',
      receiptImagePath:
          row['receipt_url'] as String? ?? local?.receiptImagePath,
      workshopId: row['workshop_id'] as String? ?? local?.workshopId ?? '',
      workshopMapsUrl: local?.workshopMapsUrl ?? '',
      appliedRewardLabel: local?.appliedRewardLabel ?? '',
      recordedByStaffName: local?.recordedByStaffName ?? '',
    );
  }
}
