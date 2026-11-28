import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:future_project/services/exercise_anatomy_service.dart';
import 'package:future_project/services/exercise_catalog_repository.dart';

void main() {
  test('Exercise Library exposes the complete unique catalog', () async {
    final text = await File(ExerciseCatalogRepository.assetPath).readAsString();
    final repository = ExerciseCatalogRepository((_) async => text);
    final exercises = await repository.load(refresh: true);

    expect(exercises, hasLength(412));
    expect(
      exercises.map((exercise) => exercise.canonicalId).toSet(),
      hasLength(412),
    );
    expect(exercises.map((exercise) => exercise.slug).toSet(), hasLength(412));
  });

  test('library uses only approved canonical male anatomy', () async {
    final text = await File(ExerciseCatalogRepository.assetPath).readAsString();
    final exercises = await ExerciseCatalogRepository(
      (_) async => text,
    ).load(refresh: true);

    var approvedCount = 0;
    for (final exercise in exercises) {
      final resolved = ExerciseAnatomyService.resolveTrainingArtwork(
        canonicalId: exercise.canonicalId,
        asset: exercise.maleAnatomyAsset,
        status: exercise.maleAnatomyStatus,
      );
      if (resolved == null) {
        expect(
          exercise.maleAnatomyStatus == 'approved' &&
              exercise.maleAnatomyAsset != null,
          isFalse,
          reason: exercise.canonicalId,
        );
        continue;
      }
      approvedCount++;
      expect(File(resolved).existsSync(), isTrue, reason: exercise.canonicalId);
    }

    expect(approvedCount, 172);
  });

  test('refresh and invalidate bypass the in-memory catalog cache', () async {
    final text = await File(ExerciseCatalogRepository.assetPath).readAsString();
    var loads = 0;
    final repository = ExerciseCatalogRepository((_) async {
      loads++;
      return text;
    });

    await repository.load();
    await repository.load();
    expect(loads, 1);

    await repository.load(refresh: true);
    expect(loads, 2);

    repository.invalidate();
    await repository.load();
    expect(loads, 3);
  });

  test('catalog repository rejects duplicate identities', () async {
    const duplicateCatalog = '''
      {"exercises":[
        {"canonical_id":"mu_ex_duplicate","slug":"duplicate"},
        {"canonical_id":"mu_ex_duplicate","slug":"duplicate-two"}
      ]}
    ''';
    final repository = ExerciseCatalogRepository((_) async => duplicateCatalog);

    await expectLater(
      repository.load(refresh: true),
      throwsA(isA<FormatException>()),
    );
  });

  test('Training screen keeps plan and full library as separate surfaces', () {
    final source = File(
      'lib/screens/training_plan_screen.dart',
    ).readAsStringSync();

    expect(source, contains("Key('exercise-library-button')"));
    expect(source, contains("Key('exercise-library-list')"));
    expect(source, contains('Anatomy coming soon'));
    expect(source, contains('resolveTrainingArtwork'));
    expect(source, contains('refresh: true'));
    expect(source, contains('clearLiveImages'));
    expect(source, contains("exercise['library_matched'] = false"));
    expect(source, isNot(contains('Hide those rows and request plan repair')));
  });
}
