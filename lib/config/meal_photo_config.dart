/// Meal-photo storage switch (ADR 0017).
///
/// Photo storage stays OFF until the production `meal-images` bucket is
/// verified private with owner-only policies, signed URLs, deletion and consent
/// workflows (docs/BACKEND_AUDIT_2026-11-26.md, LAUNCH_SCOPE L14).
/// While off, meal scans keep their nutrition results but no photo is uploaded.
abstract final class MealPhotoConfig {
  static const bool storeMealPhotos = false;

  /// Signed URLs for private meal photos expire after 5 minutes (ADR 0017).
  static const int signedUrlSeconds = 300;

  static const String bucket = 'meal-images';
}
