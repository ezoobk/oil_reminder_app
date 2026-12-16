import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads Supabase configuration from compile-time `--dart-define` variables.
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String anonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool _initialized = false;

  static bool get isConfigured =>
      url.trim().isNotEmpty && anonKey.trim().isNotEmpty;

  static bool get isInitialized => _initialized;

  static void markInitialized() {
    _initialized = true;
  }

  /// Throws a clear error when required Supabase `--dart-define` values are missing.
  static void assertConfigured() {
    if (!isConfigured) {
      throw StateError(
        'إعدادات Supabase غير مكتملة. يرجى تمرير SUPABASE_URL و SUPABASE_ANON_KEY عبر --dart-define.',
      );
    }
  }

  /// Returns the active [SupabaseClient] if initialized, or `null` in local/test mode.
  static SupabaseClient? get clientOrNull {
    if (!_initialized) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }
}
