import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'strategy function is deployable TypeScript and measurements are optional',
    () async {
      final source = await File(
        'supabase/functions/generate-training-strategy/index.ts',
      ).readAsString();

      expect(source, startsWith('import { createClient }'));
      expect(source, contains('Deno.serve'));
      expect(source, contains('training_strategy_drafts'));
      expect(source, contains('Circumference measurements are optional'));
      expect(source, isNot(contains("import 'package:flutter")));
      expect(source, isNot(contains('waist_cm == null')));
    },
  );

  test('plan generation has bounded backend and client waits', () async {
    final backend = await File(
      'supabase/functions/generate-training-plan/index.ts',
    ).readAsString();
    final screen = await File(
      'lib/screens/training_plan_screen.dart',
    ).readAsString();

    expect(backend, contains('AbortSignal.timeout(65_000)'));
    expect(screen, contains(".timeout(_generationTimeout)"));
    expect(screen, contains("Key('training-plan-retry')"));
  });

  test(
    'My Training keeps catalog exercises and never substitutes anatomy',
    () async {
      final screen = await File(
        'lib/screens/training_plan_screen.dart',
      ).readAsString();
      final backend = await File(
        'supabase/functions/generate-training-plan/index.ts',
      ).readAsString();

      expect(
        screen,
        contains("exercise['resolved_anatomy_asset'] = anatomyAsset"),
      );
      expect(screen, contains('Anatomy coming soon'));
      expect(screen, contains('resolveTrainingArtwork'));
      expect(screen, contains("exercise['library_matched'] = false"));
      expect(screen, contains('return exercise;'));
      expect(
        screen,
        isNot(contains('Hide those rows and request plan repair')),
      );
      expect(backend, contains('const TRAINING_EXERCISES'));
      expect(
        backend,
        contains('const TRAINING_EXERCISES = CANONICAL_EXERCISES;'),
      );
      expect(backend, isNot(contains('.filter((item) => item.anatomyReady)')));
    },
  );

  test('wearables remain implemented but are disabled centrally', () async {
    final flags = await File('lib/config/feature_flags.dart').readAsString();
    final dashboard = await File(
      'lib/screens/dashboard_screen.dart',
    ).readAsString();

    expect(flags, contains('enableWearables = false'));
    expect(dashboard, contains('FeatureFlags.enableWearables'));
    expect(
      await File('lib/screens/wearables_hub_screen.dart').exists(),
      isTrue,
    );
  });

  test(
    'Foundation drafts persist and resume without clearing completed data',
    () async {
      final source = await File(
        'lib/screens/my_foundation_screen.dart',
      ).readAsString();

      expect(source, contains('await _saveFoundationDraft(nextStep)'));
      expect(source, contains("(row['current_section'] as num?)?.round()"));
      expect(
        source,
        contains('_upsertFoundationWithSchemaFallback(supabase, draft)'),
      );
      expect(source, contains('_upsertFoundationWithSchemaFallback'));
      expect(source, contains("'measurements_completed_at'"));
      expect(source, contains('missingOptionalColumn'));

      final draftStart = source.indexOf(
        'Future<bool> _saveFoundationDraft(int nextStep)',
      );
      final draftEnd = source.indexOf(
        'Future<void> _skipMeasurements()',
        draftStart,
      );
      final draftSource = source.substring(draftStart, draftEnd);
      expect(draftSource, isNot(contains("'is_completed': false")));
    },
  );
}
