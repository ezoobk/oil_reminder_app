import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workshop_models.dart';
import 'workshop_remote.dart';

/// A change the workshop recorded while offline, waiting to be sent.
class QueuedChange {
  const QueuedChange({
    required this.logId,
    required this.vehicleId,
    required this.carSummary,
    required this.odometerKm,
    required this.performedOn,
    required this.oilBrand,
    required this.oilType,
    required this.oilFilterChanged,
    required this.airFilterChanged,
    required this.nextIntervalKm,
    required this.nextIntervalMonths,
    this.notes = '',
    this.costLyd,
    this.kind = WorkshopServiceKind.oilChange,
  });

  /// The same id is sent every time, so the server records it once.
  final String logId;
  final String vehicleId;
  final String carSummary;
  final int odometerKm;
  final DateTime performedOn;
  final String oilBrand;
  final String oilType;
  final bool oilFilterChanged;
  final bool airFilterChanged;
  final int nextIntervalKm;
  final int nextIntervalMonths;
  final String notes;
  final double? costLyd;
  final WorkshopServiceKind kind;

  Map<String, dynamic> toJson() => {
        'logId': logId,
        'vehicleId': vehicleId,
        'carSummary': carSummary,
        'odometerKm': odometerKm,
        'performedOn': performedOn.toIso8601String(),
        'oilBrand': oilBrand,
        'oilType': oilType,
        'oilFilterChanged': oilFilterChanged,
        'airFilterChanged': airFilterChanged,
        'nextIntervalKm': nextIntervalKm,
        'nextIntervalMonths': nextIntervalMonths,
        'notes': notes,
        'costLyd': costLyd,
        'kind': kind.name,
      };

  static QueuedChange fromJson(Map<String, dynamic> j) => QueuedChange(
        logId: j['logId'] as String,
        vehicleId: j['vehicleId'] as String,
        carSummary: j['carSummary'] as String? ?? '',
        odometerKm: (j['odometerKm'] as num).toInt(),
        performedOn: DateTime.parse(j['performedOn'] as String),
        oilBrand: j['oilBrand'] as String? ?? '',
        oilType: j['oilType'] as String? ?? '',
        oilFilterChanged: j['oilFilterChanged'] == true,
        airFilterChanged: j['airFilterChanged'] == true,
        nextIntervalKm: (j['nextIntervalKm'] as num?)?.toInt() ?? 5000,
        nextIntervalMonths: (j['nextIntervalMonths'] as num?)?.toInt() ?? 6,
        notes: j['notes'] as String? ?? '',
        costLyd: (j['costLyd'] as num?)?.toDouble(),
        kind: WorkshopServiceKind.fromServer(j['kind'] as String?),
      );
}

/// What sending the queue did.
class OutboxFlushResult {
  const OutboxFlushResult({
    this.sent = 0,
    this.refused = const [],
    this.remaining = 0,
  });

  final int sent;

  /// Changes the server refused (unknown car, inactive workshop…), removed
  /// from the queue so they are not retried forever.
  final List<(QueuedChange, WorkshopRemoteRejected)> refused;
  final int remaining;
}

/// The workshop's changes waiting for a connection, kept on the device.
class WorkshopOutbox {
  const WorkshopOutbox();

  static String _key(String workshopId) => 'oil_workshop_outbox_$workshopId';

  Future<List<QueuedChange>> read(String workshopId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(workshopId));
    if (raw == null || raw.isEmpty) return [];
    return [
      for (final j in (jsonDecode(raw) as List))
        QueuedChange.fromJson((j as Map).cast<String, dynamic>()),
    ];
  }

  Future<void> _write(String workshopId, List<QueuedChange> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(workshopId),
      jsonEncode([for (final c in items) c.toJson()]),
    );
  }

  Future<void> add(String workshopId, QueuedChange change) async {
    final items = await read(workshopId);
    if (items.any((c) => c.logId == change.logId)) return;
    await _write(workshopId, [...items, change]);
  }

  /// Sends queued changes in order. Stops at the first lost connection.
  Future<OutboxFlushResult> flush(
    String workshopId,
    WorkshopRemote remote,
  ) async {
    var items = await read(workshopId);
    if (items.isEmpty) return const OutboxFlushResult();
    var sent = 0;
    final refused = <(QueuedChange, WorkshopRemoteRejected)>[];
    for (final c in [...items]) {
      try {
        await remote.recordOilChange(
          logId: c.logId,
          vehicleId: c.vehicleId,
          odometerKm: c.odometerKm,
          performedOn: c.performedOn,
          oilBrand: c.oilBrand,
          oilType: c.oilType,
          oilFilterChanged: c.oilFilterChanged,
          airFilterChanged: c.airFilterChanged,
          nextIntervalKm: c.nextIntervalKm,
          nextIntervalMonths: c.nextIntervalMonths,
          notes: c.notes,
          costLyd: c.costLyd,
          kind: c.kind,
        );
        sent++;
      } on WorkshopRemoteRejected catch (e) {
        refused.add((c, e));
      } catch (_) {
        break;
      }
      items = items.where((i) => i.logId != c.logId).toList();
      await _write(workshopId, items);
    }
    return OutboxFlushResult(
      sent: sent,
      refused: refused,
      remaining: items.length,
    );
  }
}
