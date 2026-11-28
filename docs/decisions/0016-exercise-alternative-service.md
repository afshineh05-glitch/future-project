# ADR 0016: Repurpose repair scoring into a deterministic `ExerciseAlternativeService`

Status: Accepted by owner (2026-11-26) as a **future implementation decision**. No code,
tests or schema change now.

## Decision

- Remove from `training_plan_screen.dart`: the dead repair banner, obsolete state
  (`_catalogRepairRequired`, `_rejectedExerciseCount`, `_unknownExerciseCount`,
  `_anatomyRepairTargets`, `_AnatomyRepairTarget`), `_repairTrainingPlanCatalog`,
  `_replaceUnavailableAnatomyExercises`.
- Keep the scoring from `TrainingAnatomyRepairService` and refactor it into a reusable,
  deterministic engine, tentatively **`ExerciseAlternativeService`**.
- **Remove the anatomy-ready filter.** Missing anatomy never affects eligibility
  ([ADR 0014](0014-anatomy-cards-v1.md)).

## Engine behavior

Matches movement pattern, primary and secondary muscles, available equipment; considers
difficulty, experience level and user preferences; returns consistently ranked eligible
alternatives **without an AI call**.

## Mandatory rules (revised 2026-11-27 by [ADR 0027](0027-simple-discomfort-adaptation.md))

1. Filters (age restrictions, Foundation restrictions, exercises the user skipped/disliked,
   unavailable equipment) are applied **before** scoring.
2. An active **area limitation** (simple body area, no severity or side) down-weights exercises
   that heavily involve that area and supports "make it lighter" (fewer sets/reps, less load).
3. Discomfort-related and dislike-related replacements are separate, simple paths.
4. ~~Severe pain bypasses the engine and ends the workout~~ — **removed**: the user always
   chooses (lighter / replace / skip / next / end).
5. Exercises the user skipped or replaced because of discomfort are remembered as preferences;
   the user can clear the limitation at any time (no "approved workflow").
6. Filters are never overridden to get a higher score.
7. No eligible alternative → **return nothing**; never force a replacement.
8. Exercise similarity is **not** proof of medical safety; wording stays non-medical.
9. ~~Professional medical review of pain replacement rules before launch (L10)~~ — **removed as
   a gate**; a general content review is optional.
10. Discomfort-related adaptations are **free** for all users ([ADR 0010](0010-freemium-membership.md)).

## Testing

- Update the two existing tests in `canonical_exercise_catalog_test.dart`.
- Add tests for: filters, equipment restrictions, area limitations (down-weighting and lighter
  volume), deterministic ranking, missing anatomy cards, no eligible alternative.
- Verify existing workout history is preserved when exercises are replaced.

## Known data gap

Catalog `alternative_ids`, `regression_ids`, `progression_ids` are empty for all 412 and
contraindication tags are generic. Area limitations use a small area → muscles / movement
pattern mapping in code (ADR 0027), not an expert-reviewed medical dataset.
