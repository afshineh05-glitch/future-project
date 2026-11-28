# ADR 0001: Bundled 412-item canonical catalog is the exercise source of truth

Status: Accepted (encoded in code/tests by 2026-11-22; author intent beyond that is UNKNOWN)

## Decision

- `assets/data/exercise_library/movekit_complete_catalog.json` (412 exercises, stable
  `mu_ex_*` IDs, unique slugs) is authoritative for the app.
- The plan generator only accepts these IDs (`canonical-exercise-catalog.ts` allowlist,
  synced by test) and rewrites `exercise_name` to the canonical name.
- `training_exercises.exercise_id` stores canonical IDs; the FK to the legacy `exercises`
  table is dropped (untracked migration `202611150001`, which states the legacy table
  "is no longer authoritative").

## Evidence

Commits `4db1ef3`, `dffe0c0`; `ExerciseCatalogRepository`; `canonical_exercise_catalog_test.dart`.

## Consequences

Catalog edits must keep the server allowlist and count tests in sync. Old free-text plan
rows need name/alias resolution or remain unmatched.
