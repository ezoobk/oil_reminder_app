/// Feature flags for the pilot release.
///
/// The pilot starts with workshops (see the launch plan), so the workshop
/// portal is on. The shops directory is replaced by "ورشتي" and stays off.
class FeatureFlags {
  const FeatureFlags._();

  static const bool enableWorkshopPortal = true;
  /// Demo accounts, sample data and the old shops tab, for automated tests only:
  /// `flutter test --dart-define=ADDAD_DEMO=true`. Always off in release builds.
  static const bool _demoMode = !bool.fromEnvironment('dart.vm.product') &&
      bool.fromEnvironment('ADDAD_DEMO');

  static const bool enableShopsTab = _demoMode;
  static const bool enableDemoShortcuts = _demoMode;
}
