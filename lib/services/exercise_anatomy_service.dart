enum ExerciseAnatomyProfile { male, female }

class ExerciseAnatomyService {
  static final RegExp _canonicalIdPattern = RegExp(r'^mu_ex_[a-z0-9_]+$');

  static ExerciseAnatomyProfile? profileFromFoundationValue(dynamic value) {
    return switch (value?.toString().trim().toLowerCase()) {
      'male' => ExerciseAnatomyProfile.male,
      'female' => ExerciseAnatomyProfile.female,
      _ => null,
    };
  }

  static String? resolve({
    required ExerciseAnatomyProfile? profile,
    String? maleAsset,
    String? femaleAsset,
  }) {
    if (profile == null) return null;
    if (profile == ExerciseAnatomyProfile.female) {
      final asset = femaleAsset?.trim();
      return asset == null || asset.isEmpty ? null : asset;
    }
    final asset = maleAsset?.trim();
    return asset == null || asset.isEmpty ? null : asset;
  }

  static String? resolveApproved({
    required ExerciseAnatomyProfile? profile,
    String? maleAsset,
    String? maleStatus,
    String? femaleAsset,
    String? femaleStatus,
  }) {
    if (profile == null) return null;
    final asset = profile == ExerciseAnatomyProfile.male
        ? maleAsset?.trim()
        : femaleAsset?.trim();
    final status = profile == ExerciseAnatomyProfile.male
        ? maleStatus
        : femaleStatus;
    final folder = profile.name;
    final isProductionAsset =
        asset != null &&
        RegExp(
          '^assets/exercises/anatomy/$folder/mu_ex_[a-z0-9_]+[.]png\$',
        ).hasMatch(asset);
    return status?.startsWith('approved') == true && isProductionAsset
        ? asset
        : null;
  }

  /// Resolves the new canonical artwork used by My Training.
  ///
  /// Training artwork describes the exercise, rather than the signed-in
  /// user's body. It therefore uses the reviewed male production set until a
  /// complete reviewed female set exists. Legacy, non-canonical anatomy paths
  /// are deliberately rejected.
  static String? resolveTrainingArtwork({
    required String canonicalId,
    String? asset,
    String? status,
  }) {
    final normalizedId = canonicalId.trim();
    if (!_canonicalIdPattern.hasMatch(normalizedId)) return null;

    final expectedPath = 'assets/exercises/anatomy/male/$normalizedId.png';
    return status == 'approved' && asset?.trim() == expectedPath
        ? expectedPath
        : null;
  }
}
