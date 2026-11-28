/// User-facing feature availability.
///
/// Wearables stays compiled and its backend remains untouched so it can be
/// re-enabled without restoring deleted code or migrations.
abstract final class FeatureFlags {
  static const bool enableWearables = false;
}
