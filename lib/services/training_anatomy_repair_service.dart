import '../models/canonical_exercise.dart';
import 'exercise_anatomy_service.dart';

class TrainingAnatomyRepairService {
  const TrainingAnatomyRepairService._();

  static bool hasReviewedArtwork(CanonicalExercise exercise) {
    return ExerciseAnatomyService.resolveTrainingArtwork(
          canonicalId: exercise.canonicalId,
          asset: exercise.maleAnatomyAsset,
          status: exercise.maleAnatomyStatus,
        ) !=
        null;
  }

  static CanonicalExercise? bestReplacement({
    required CanonicalExercise source,
    required Iterable<CanonicalExercise> library,
    Set<String> excludedIds = const <String>{},
  }) {
    final candidates =
        library
            .where(
              (candidate) =>
                  candidate.canonicalId != source.canonicalId &&
                  !excludedIds.contains(candidate.canonicalId) &&
                  candidate.isCoachSelectable &&
                  hasReviewedArtwork(candidate),
            )
            .map(
              (candidate) =>
                  (exercise: candidate, score: _score(source, candidate)),
            )
            .where((candidate) => candidate.score > 0)
            .toList()
          ..sort((a, b) {
            final scoreOrder = b.score.compareTo(a.score);
            return scoreOrder != 0
                ? scoreOrder
                : a.exercise.canonicalId.compareTo(b.exercise.canonicalId);
          });

    return candidates.isEmpty ? null : candidates.first.exercise;
  }

  static CanonicalExercise? bestReplacementForMuscles({
    required Iterable<String> primaryMuscles,
    required Iterable<String> secondaryMuscles,
    required Iterable<CanonicalExercise> library,
    Set<String> excludedIds = const <String>{},
  }) {
    final primary = primaryMuscles.toSet();
    final secondary = secondaryMuscles.toSet();
    final candidates =
        library
            .where(
              (candidate) =>
                  !excludedIds.contains(candidate.canonicalId) &&
                  candidate.isCoachSelectable &&
                  hasReviewedArtwork(candidate),
            )
            .map((candidate) {
              final candidateMuscles = <String>{
                ...candidate.primaryMuscles,
                ...candidate.secondaryMuscles,
              };
              final primaryOverlap = primary
                  .intersection(candidateMuscles)
                  .length;
              final secondaryOverlap = secondary
                  .intersection(candidateMuscles)
                  .length;
              return (
                exercise: candidate,
                score: primaryOverlap * 130 + secondaryOverlap * 35,
              );
            })
            .where((candidate) => candidate.score > 0)
            .toList()
          ..sort((a, b) {
            final scoreOrder = b.score.compareTo(a.score);
            return scoreOrder != 0
                ? scoreOrder
                : a.exercise.canonicalId.compareTo(b.exercise.canonicalId);
          });

    return candidates.isEmpty ? null : candidates.first.exercise;
  }

  static int _score(CanonicalExercise source, CanonicalExercise candidate) {
    var score = 0;
    final sourcePrimary = source.primaryMuscles.toSet();
    final sourceSecondary = source.secondaryMuscles.toSet();
    final candidateMuscles = <String>{
      ...candidate.primaryMuscles,
      ...candidate.secondaryMuscles,
    };
    final primaryOverlap = sourcePrimary.intersection(candidateMuscles);
    final secondaryOverlap = sourceSecondary.intersection(candidateMuscles);
    final equipmentOverlap = source.equipment.toSet().intersection(
      candidate.equipment.toSet(),
    );

    if (source.alternativeIds.contains(candidate.canonicalId) ||
        source.regressionIds.contains(candidate.canonicalId) ||
        source.progressionIds.contains(candidate.canonicalId) ||
        candidate.alternativeIds.contains(source.canonicalId) ||
        candidate.regressionIds.contains(source.canonicalId) ||
        candidate.progressionIds.contains(source.canonicalId)) {
      score += 1000;
    }
    if (source.movementPattern != null &&
        source.movementPattern == candidate.movementPattern) {
      score += 260;
    }
    if (source.bodyRegion != null &&
        source.bodyRegion == candidate.bodyRegion) {
      score += 120;
    }
    score += primaryOverlap.length * 130;
    score += secondaryOverlap.length * 35;
    score += equipmentOverlap.length * 30;
    if (source.exerciseType != null &&
        source.exerciseType == candidate.exerciseType) {
      score += 25;
    }
    if (source.mechanics != null && source.mechanics == candidate.mechanics) {
      score += 20;
    }
    if (source.laterality != null &&
        source.laterality == candidate.laterality) {
      score += 10;
    }
    if (source.difficulty != null &&
        source.difficulty == candidate.difficulty) {
      score += 5;
    }

    // A replacement must preserve either the intended movement or at least
    // one primary muscle. This prevents an arbitrary artwork-only swap.
    final preservesIntent =
        primaryOverlap.isNotEmpty ||
        (source.movementPattern != null &&
            source.movementPattern == candidate.movementPattern);
    return preservesIntent ? score : 0;
  }
}
