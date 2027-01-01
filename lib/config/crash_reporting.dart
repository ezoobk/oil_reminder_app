import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Crash reports go to Sentry when SENTRY_DSN is passed at build time
/// (for example in supabase.env.json). Without it, nothing is sent.
class CrashReporting {
  const CrashReporting._();

  static const String dsn = String.fromEnvironment('SENTRY_DSN');

  static bool get isEnabled => dsn.isNotEmpty;

  /// Runs [app] with crash reporting when it is enabled.
  static Future<void> run(Future<void> Function() app) async {
    if (!isEnabled) {
      await app();
      return;
    }
    await SentryFlutter.init(
      (o) {
        o.dsn = dsn;
        o.environment = const bool.fromEnvironment('dart.vm.product')
            ? 'production'
            : 'debug';
        // No screenshots or user details: crash traces only.
        o.sendDefaultPii = false;
        o.tracesSampleRate = 0;
      },
      appRunner: app,
    );
  }

  /// Wraps the widget tree so navigation is attached to reports.
  static Widget wrap(Widget child) =>
      isEnabled ? SentryWidget(child: child) : child;
}
