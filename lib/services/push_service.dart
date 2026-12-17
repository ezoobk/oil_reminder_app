import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';
import 'notification_service.dart';

/// Notifications sent by the server (FCM): a workshop asks to link the car,
/// the admin activates a workshop. Android only, and only when
/// android/app/google-services.json exists; otherwise it stays off and the
/// app works with local reminders as before.
class PushService {
  PushService._();

  static final PushService instance = PushService._();

  bool _ready = false;
  String? _token;
  StreamSubscription<String>? _refresh;
  StreamSubscription<RemoteMessage>? _foreground;

  bool get isAvailable =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<bool> _ensureFirebase() async {
    if (_ready) return true;
    if (!isAvailable) return false;
    try {
      await Firebase.initializeApp();
      _ready = true;
    } catch (e) {
      debugPrint('PushService: Firebase غير مُعدّ، إشعارات الخادم متوقفة: $e');
    }
    return _ready;
  }

  /// Saves this phone's token for the signed-in server account.
  Future<void> registerCurrentUser() async {
    final client = SupabaseConfig.clientOrNull;
    final userId = client?.auth.currentUser?.id;
    if (client == null || userId == null) return;
    if (!await _ensureFirebase()) return;
    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final token = await messaging.getToken();
      if (token == null) return;
      Future<void> save(String t) async {
        _token = t;
        await client.from('device_tokens').upsert({
          'token': t,
          'user_id': userId,
          'platform': 'android',
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }

      await save(token);
      await _refresh?.cancel();
      _refresh = messaging.onTokenRefresh.listen(save);
      // With the app open, Android does not show the notification itself.
      await _foreground?.cancel();
      _foreground = FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        NotificationService.instance.showImmediateAlert(
          title: n.title ?? 'عدّاد',
          body: n.body ?? '',
        );
      });
    } catch (e) {
      debugPrint('PushService: تعذّر تسجيل الجهاز: $e');
    }
  }

  /// Stops sending this account's notifications to this phone.
  Future<void> unregister() async {
    final client = SupabaseConfig.clientOrNull;
    final token = _token;
    await _refresh?.cancel();
    await _foreground?.cancel();
    _refresh = null;
    _foreground = null;
    _token = null;
    if (client == null || token == null) return;
    try {
      await client.from('device_tokens').delete().eq('token', token);
    } catch (_) {}
  }
}
