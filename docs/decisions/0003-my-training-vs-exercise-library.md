# ADR 0003: My Training is personal; Exercise Library is the full catalog

Status: Accepted

## Decision

`TrainingPlanScreen` has two surfaces: My Training renders only the signed-in user's
saved plan (Supabase `training_*` tables), and the Exercise Library sheet lists all 412
catalog exercises. The library loads even when the user has no plan.

## Evidence

`dffe0c0` comment "This keeps Exercise Library complete even when the user has no plan";
test "Training screen keeps plan and full library as separate surfaces"
(`exercise_library_catalog_test.dart`).
