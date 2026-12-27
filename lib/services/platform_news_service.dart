import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';

import '../config/supabase_config.dart';
import '../models/platform_news_item.dart';

class PlatformNewsService {
  static const String _newsKey = 'oil_platform_news_v1';
  static const String _seededKey = 'oil_platform_news_seeded_v1';

  Future<void> _ensureSeeded(SharedPreferences prefs) async {
    if (prefs.getBool(_seededKey) == true || prefs.containsKey(_newsKey)) {
      return;
    }
    final defaults = PlatformNewsItem.defaultSamples();
    await prefs.setString(
      _newsKey,
      jsonEncode(defaults.map((e) => e.toJson()).toList()),
    );
    await prefs.setBool(_seededKey, true);
  }

  List<PlatformNewsItem> _sortNews(List<PlatformNewsItem> items) {
    final sorted = [...items]..sort((a, b) {
        if (a.isPinned != b.isPinned) {
          return a.isPinned ? -1 : 1;
        }
        return b.publishedAt.compareTo(a.publishedAt);
      });
    return sorted;
  }

  Future<List<PlatformNewsItem>> loadAllNews() async {
    final prefs = await SharedPreferences.getInstance();
    await _ensureSeeded(prefs);
    final raw = prefs.getString(_newsKey);
    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final parsed = decoded
            .whereType<Map<String, dynamic>>()
            .map(PlatformNewsItem.fromJson)
            .where((item) => item.title.isNotEmpty)
            .toList();
        return _sortNews(parsed);
      }
    } catch (_) {}
    return [];
  }

  /// Published news. Signed in to the server, it reads `platform_news`
  /// (what the admin publishes, 0015) and keeps a copy for offline; the
  /// sample news on the device is only for local demo accounts.
  Future<List<PlatformNewsItem>> loadPublishedNews() async {
    final client = SupabaseConfig.clientOrNull;
    if (client != null && client.auth.currentUser != null) {
      try {
        final rows = await client
            .from('platform_news')
            .select()
            .eq('is_published', true)
            .order('is_pinned', ascending: false)
            .order('published_at', ascending: false)
            .limit(50)
            .timeout(const Duration(seconds: 15));
        final items = [for (final r in rows) PlatformNewsItem.fromRow(r)];
        await saveAllNews(items);
        return _sortNews(items);
      } catch (e) {
        debugPrint('PlatformNewsService: server news unavailable: $e');
      }
    }
    final all = await loadAllNews();
    return all.where((item) => item.isPublished).toList();
  }

  Future<void> saveAllNews(List<PlatformNewsItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final sorted = _sortNews(items);
    await prefs.setString(
      _newsKey,
      jsonEncode(sorted.map((e) => e.toJson()).toList()),
    );
    await prefs.setBool(_seededKey, true);
  }

  Future<List<PlatformNewsItem>> upsertNews(PlatformNewsItem item) async {
    final existing = await loadAllNews();
    final index = existing.indexWhere((e) => e.id == item.id);
    final next = [...existing];
    if (index >= 0) {
      next[index] = item;
    } else {
      next.insert(0, item);
    }
    await saveAllNews(next);
    return _sortNews(next);
  }

  Future<List<PlatformNewsItem>> deleteNews(String id) async {
    final existing = await loadAllNews();
    final next = existing.where((e) => e.id != id).toList();
    await saveAllNews(next);
    return next;
  }
}
