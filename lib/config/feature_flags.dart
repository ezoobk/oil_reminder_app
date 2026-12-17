/// Feature flags for the pilot release.
///
/// The pilot starts with workshops (see the launch plan), so the workshop
/// portal is on. The shops directory is replaced by "ورشتي" and stays off.
class FeatureFlags {
  const FeatureFlags._();

  static const bool enableWorkshopPortal = true;

  /// Staff sub-accounts per workshop. Off: the plan starts with one
  /// account per workshop.
  static const bool enableStaffAccounts = false;

  /// The shops directory is replaced by «ورشتي» (see the launch plan).
  static const bool enableShopsTab = false;

  /// Demo accounts and sample data, for automated tests only:
  /// `flutter test --dart-define=ADDAD_DEMO=true`. Always off in release builds.
  static const bool enableDemoShortcuts =
      !bool.fromEnvironment('dart.vm.product') &&
          bool.fromEnvironment('ADDAD_DEMO');
}
