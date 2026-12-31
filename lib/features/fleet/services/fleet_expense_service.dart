import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../config/supabase_config.dart';
import '../../../services/photo_service.dart';
import '../../../services/car_outbox.dart';
import '../models/fleet_expense.dart';

/// Where expenses go on the server; replaced in tests.
abstract class FleetExpenseRemote {
  String? get userId;
  Future<void> upsert(FleetExpense expense);
  Future<void> delete(String id);
  Future<List<FleetExpense>> fetchAll();
}

class SupabaseFleetExpenseRemote implements FleetExpenseRemote {
  const SupabaseFleetExpenseRemote();

  static const Duration _timeout = Duration(seconds: 20);

  @override
  String? get userId => SupabaseConfig.clientOrNull?.auth.currentUser?.id;

  @override
  Future<void> upsert(FleetExpense expense) => SupabaseConfig.clientOrNull!
      .from('vehicle_expenses')
      .upsert(expense.toRow())
      .timeout(_timeout);

  @override
  Future<void> delete(String id) => SupabaseConfig.clientOrNull!
      .from('vehicle_expenses')
      .delete()
      .eq('id', id)
      .timeout(_timeout);

  @override
  Future<List<FleetExpense>> fetchAll() async {
    // RLS returns only the expenses on this account's vehicles.
    final rows = await SupabaseConfig.clientOrNull!
        .from('vehicle_expenses')
        .select()
        .order('spent_on', ascending: false)
        .limit(2000)
        .timeout(_timeout);
    return [for (final r in rows) FleetExpense.fromRow(r)];
  }
}

/// A fleet's expenses: saved on the phone first, then sent to the server.
///
/// An expense the server has not taken yet (offline, or its vehicle is not
/// on the server yet) stays marked unsynced and is sent on the next [sync].
class FleetExpenseService extends ChangeNotifier {
  FleetExpenseService({
    required this.accountId,
    FleetExpenseRemote? remote,
    Future<String> Function(Uint8List jpeg)? uploadPhoto,
  })  : _remote = remote ?? const SupabaseFleetExpenseRemote(),
        _uploadPhoto = uploadPhoto ?? PhotoService.instance.upload;

  final String accountId;
  final FleetExpenseRemote _remote;
  final Future<String> Function(Uint8List jpeg) _uploadPhoto;

  /// Invoice photos waiting to be sent, by expense id.
  Map<String, String> _pendingPhotos = {};

  bool hasPendingPhoto(String expenseId) =>
      _pendingPhotos.containsKey(expenseId);

  List<FleetExpense> _items = const [];
  Set<String> _deletedIds = {};

  /// Newest first.
  List<FleetExpense> get items => _items;

  bool get _onServer => _remote.userId == accountId;

  /// False in local mode, where nothing is ever sent.
  bool get isOnServer => _onServer;

  String get _key => 'fleet_expenses_$accountId';
  String get _deletedKey => 'fleet_expenses_deleted_$accountId';
  String get _photosKey => 'fleet_expense_photos_$accountId';

  List<FleetExpense> forVehicle(String vehicleId) =>
      _items.where((e) => e.vehicleId == vehicleId).toList(growable: false);

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw != null) {
      try {
        _items = _sorted([
          for (final e in jsonDecode(raw) as List)
            FleetExpense.fromJson((e as Map).cast<String, dynamic>()),
        ]);
      } catch (e) {
        debugPrint('FleetExpenseService: local copy unreadable: $e');
      }
    }
    _deletedIds = (prefs.getStringList(_deletedKey) ?? const []).toSet();
    try {
      _pendingPhotos = ((jsonDecode(prefs.getString(_photosKey) ?? '{}') as Map)
          .cast<String, String>());
    } catch (_) {
      _pendingPhotos = {};
    }
    notifyListeners();
  }

  /// Sends the photos that waited; each one then goes with its expense.
  Future<void> _sendPendingPhotos() async {
    for (final entry in [..._pendingPhotos.entries]) {
      final i = _items.indexWhere((e) => e.id == entry.key);
      if (i < 0) {
        _pendingPhotos.remove(entry.key);
        continue;
      }
      final path = await _uploadPhoto(base64Decode(entry.value));
      _items = [
        for (final e in _items)
          e.id == entry.key ? e.copyWith(receiptPath: path, synced: false) : e,
      ];
      _pendingPhotos.remove(entry.key);
      await _save();
    }
  }

  /// Sends what the server lacks, then takes the server's list.
  /// Returns false when the server could not be reached.
  Future<bool> sync() async {
    if (!_onServer) return true;
    try {
      await _sendPendingPhotos();
      for (final id in [..._deletedIds]) {
        await _remote.delete(id);
        _deletedIds.remove(id);
      }
      for (final e in _items.where((e) => !e.synced)) {
        try {
          await _remote.upsert(e);
        } catch (err) {
          // Usually a vehicle not on the server yet: try again next time.
          debugPrint('FleetExpenseService: not sent yet: $err');
        }
      }
      final pending = {
        for (final e in _items)
          if (!e.synced) e.id: e,
      };
      final server = await _remote.fetchAll();
      final serverIds = {for (final e in server) e.id};
      _items = _sorted([
        ...server.where((e) => !_deletedIds.contains(e.id)),
        ...pending.values.where((e) => !serverIds.contains(e.id)),
      ]);
      await _save();
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('FleetExpenseService: server not reached: $e');
      await _save();
      return false;
    }
  }

  Future<void> add(FleetExpense expense) async {
    if (expense.pendingPhoto case final photo?) {
      _pendingPhotos[expense.id] = base64Encode(photo);
    }
    _items = _sorted([..._items.where((e) => e.id != expense.id), expense]);
    await _save();
    notifyListeners();
    if (!_onServer) return;
    try {
      await _remote.upsert(expense);
      _items = [
        for (final e in _items)
          e.id == expense.id ? e.copyWith(synced: true) : e,
      ];
      await _save();
      notifyListeners();
    } catch (e) {
      debugPrint('FleetExpenseService: kept for later: $e');
    }
  }

  Future<void> remove(String id) async {
    final wasSynced = _items.any((e) => e.id == id && e.synced);
    _items = _items.where((e) => e.id != id).toList(growable: false);
    _pendingPhotos.remove(id);
    if (wasSynced) _deletedIds.add(id);
    await _save();
    notifyListeners();
    if (wasSynced && _onServer) {
      try {
        await _remote.delete(id);
        _deletedIds.remove(id);
        await _save();
      } catch (e) {
        debugPrint('FleetExpenseService: delete kept for later: $e');
      }
    }
  }

  static String newId() => CarOutbox.newId();

  static List<FleetExpense> _sorted(List<FleetExpense> list) =>
      [...list]..sort((a, b) => b.spentOn.compareTo(a.spentOn));

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode([for (final e in _items) e.toJson()]),
    );
    await prefs.setStringList(_deletedKey, _deletedIds.toList());
    await prefs.setString(_photosKey, jsonEncode(_pendingPhotos));
  }
}
