/// Feature flags for the pilot release.
///
/// The pilot starts with workshops (see the launch plan), so the workshop
/// portal is on. The shops directory is replaced by "ورشتي" and stays off.
class FeatureFlags {
  const FeatureFlags._();

  static const bool enableWorkshopPortal = true;
  static const bool enableShopsTab = false;
  static const bool enableDemoShortcuts = false;
}
