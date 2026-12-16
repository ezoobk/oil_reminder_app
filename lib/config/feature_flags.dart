import 'package:flutter/foundation.dart';

/// Feature flags for the pilot release.
///
/// The pilot starts with workshops (see the launch plan), so the workshop
/// portal is on. The shops directory is replaced by "ورشتي" and stays off.
class FeatureFlags {
  const FeatureFlags._();

  static const bool enableWorkshopPortal = true;
  static const bool enableShopsTab = false;
  /// Demo accounts and sample data. Off in every build; tests switch it on
  /// to exercise the local flows without a server.
  @visibleForTesting
  static bool enableDemoShortcuts = false;
}
