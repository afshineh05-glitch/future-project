import '../models/canonical_exercise.dart';
import 'exercise_name_normalizer.dart';

enum ExerciseResolutionKind {
  canonicalId,
  exactName,
  alias,
  legacyName,
  unknown,
  ambiguous,
}

class ExerciseResolution {
  final ExerciseResolutionKind kind;
  final CanonicalExercise? exercise;
  final List<CanonicalExercise> candidates;
  const ExerciseResolution(
    this.kind, {
    this.exercise,
    this.candidates = const [],
  });
}

class CanonicalExerciseResolver {
  final List<CanonicalExercise> exercises;
  late final Map<String, CanonicalExercise> _byId = {
    for (final item in exercises) item.canonicalId: item,
  };
  late final Map<String, List<CanonicalExercise>> _byName = _indexBy(
    (item) => <String>[
      item.normalizedName,
      item.displayName,
      item.sourceName,
      item.slug,
    ],
  );
  late final Map<String, List<CanonicalExercise>> _byAlias = _indexBy(
    (item) => item.aliases,
  );

  CanonicalExerciseResolver(this.exercises);

  Map<String, List<CanonicalExercise>> _indexBy(
    Iterable<String> Function(CanonicalExercise item) values,
  ) {
    final index = <String, List<CanonicalExercise>>{};
    for (final item in exercises) {
      for (final value in values(item)) {
        final key = ExerciseNameNormalizer.normalize(value);
        if (key.isEmpty) continue;
        final matches = index.putIfAbsent(key, () => <CanonicalExercise>[]);
        if (!matches.contains(item)) matches.add(item);
      }
    }
    return index;
  }

  ExerciseResolution resolve({String? canonicalId, String? name}) {
    final rawId = canonicalId?.trim() ?? '';
    final normalizedId = rawId.toLowerCase().replaceAll('-', '_');
    final byId =
        _byId[rawId] ??
        _byId[normalizedId] ??
        (normalizedId.isEmpty
            ? null
            : _byId[normalizedId.startsWith('mu_ex_')
                  ? normalizedId
                  : 'mu_ex_$normalizedId']);
    if (byId != null) {
      return ExerciseResolution(
        ExerciseResolutionKind.canonicalId,
        exercise: byId,
      );
    }
    final key = ExerciseNameNormalizer.normalize(name ?? '');
    if (key.isEmpty) {
      return const ExerciseResolution(ExerciseResolutionKind.unknown);
    }
    final exact = _byName[key] ?? const <CanonicalExercise>[];
    if (exact.length == 1) {
      return ExerciseResolution(
        ExerciseResolutionKind.exactName,
        exercise: exact.single,
      );
    }
    final aliases = _byAlias[key] ?? const <CanonicalExercise>[];
    if (aliases.length == 1) {
      return ExerciseResolution(
        ExerciseResolutionKind.alias,
        exercise: aliases.single,
      );
    }
    if (aliases.length > 1 || exact.length > 1) {
      return ExerciseResolution(
        ExerciseResolutionKind.ambiguous,
        candidates: <CanonicalExercise>[...exact, ...aliases],
      );
    }
    return const ExerciseResolution(ExerciseResolutionKind.unknown);
  }
}
