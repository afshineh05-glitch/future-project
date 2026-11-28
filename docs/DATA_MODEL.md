# Data model and contracts

## 1. Supabase tables

Tables created by migrations in `supabase/migrations/` (27). All have RLS enabled; most
policies restrict rows to `auth.uid() = user_id`. Migrations marked † are **untracked**.

| Area | Tables (migration date prefix) |
| --- | --- |
| Nutrition | `nutrition_profiles` (20260818), `food_visuals` (20260819, RLS on, no policies → service role only), `nutrition_strategies`, `nutrition_food_logs` (20260820) |
| Vision | `vision_profiles` (20260823, + Future Self columns 0824/0826), `vision_daily_reflections` (20260823) |
| Training history | `workout_sessions`, `workout_exercise_performances`, `exercise_preference_events` (20260824) |
| My Why | `my_why_entries` (20260826), `my_why_key_envelopes` (20260901), `my_why_legacy_archives` (20260901), `my_why_voice_recordings` (20260904) |
| Body | `body_progress_checks` (20260830; cycle key 0830; duplicate cleanup 0831); measurement deadline † (20261113) |
| Fridge / commerce | `user_fridge_items`, `user_food_source_preferences`, `commerce_events` (20260905), `user_shopping_areas`, `grocery_search_rate_limits` (20260917) |
| Wearables | `wearable_daily_records` (20260909) |
| Coach | `coach_daily_decisions`, `coach_weekly_plans` (20260910), `behavior_patterns`, `daily_activity_state` (20260915), `proactive_coach_interventions` † (20260923) |
| Access | `internal_feature_access` (20260915) |
| Training | `training_strategy_drafts` † (20261113); FK drop on `training_exercises.exercise_id` † (20261115) |

**Used by the app but not created by any migration in this repo** (created elsewhere — UNKNOWN):
`user_foundations`, `meal_scans`, `training_plans`, `training_days`, `training_exercises`,
`coach_daily_history`, legacy `exercises`. Storage bucket `meal-images` is also not created here.
TODO: export their schema into a migration or document where it lives.

### Postgres functions (RPC)

`save_coach_daily_decision`, `save_coach_weekly_plan`, `replace_behavior_patterns_v1`,
`sync_daily_activity_state_v1`, `sync_wearable_daily_record`,
`start_measurement_completion_deadline` †, `archive_legacy_my_why_and_start_v2`
(security definer), `claim_grocery_search_request` (used by `grocery-search`),
`sync_my_why_voice_history_flag`, plus `set_*_updated_at` triggers.

### Storage buckets

| Bucket | Created in repo | Used by |
| --- | --- | --- |
| `my-why-private` | yes (private) | `my_why_service.dart` — encrypted blobs |
| `future-self-images` | yes | `future_self_image_service.dart`, `generate-future-self` |
| `ingredient-images` | referenced in `202609060001_extend_food_visual_cache_for_ingredients.sql` | `resolve-food-image` |
| `meal-images` | no | `meal_service.dart` (calorie scans) |

## 2. Edge functions (`supabase/functions/`)

All except `exercise-video` call `auth.getUser` on the caller's `Authorization` header
(grep). Secrets come from `Deno.env`.

| Function | Purpose (from code) | External | Tables |
| --- | --- | --- | --- |
| `generate-training-strategy` | Deterministic day templates (2–6 days; full-body ≤3, upper/lower split above) from `user_foundations`; upserts a draft. Modified in working tree | — | `user_foundations`, `training_strategy_drafts` |
| `generate-training-plan` | `mode: generate` / `adjust`; builds plan with OpenAI `gpt-5-mini`, JSON schema restricted to 412 IDs and 19 muscles; archives old plan, activates new | OpenAI Responses | `training_plans/days/exercises`, `user_foundations`, `training_strategy_drafts` |
| `nutrition-engine` | Deterministic nutrition strategy by goal/diet; `meal_builder` mode | — | `nutrition_strategies`, `nutrition_profiles`, `nutrition_food_logs`, `user_foundations` |
| `generate-future-self` | Future Self image: photo moderation (`omni-moderation-latest`), conservative photo validation (`gpt-5-mini`, "Do not identify the person…"), image edit | OpenAI | `vision_profiles`, `user_foundations` |
| `resolve-food-image` | Find/cache food & ingredient photos; strict keyword match | Pexels, Pixabay | `food_visuals` |
| `grocery-search` | Grocery deals/prices with retailer evidence verification, rate-limited | Serper, Google Maps | `grocery_search_rate_limits` via RPC |
| `my-why-recovery-key` | Store/fetch/delete encrypted key envelope | — | `my_why_key_envelopes` |
| `exercise-video` | Placeholder awaiting MoveKit official API | MoveKit (not called) | — |
| `test-spoonacular-food-images` | Test harness for Spoonacular images | Spoonacular | — |

Invoked by the app, **deployed** (verified 2026-11-26) but **absent from the repo**:
`todays-coach`, `analyze-meal`. Note: HEAD's `generate-training-strategy/index.ts` holds Dart
code; the description above is the uncommitted TypeScript version.

## 3. Canonical exercise catalog

File `assets/data/exercise_library/movekit_complete_catalog.json`: `schema_version` 1,
`source_catalog` "movekit_complete_2026", `expected_count` = `collected_count` = 412,
`collection_complete` true. Model `lib/models/canonical_exercise.dart`.

Per-exercise fields: `canonical_id`, `slug`, `display_name`, `normalized_name`, `aliases`,
`source_name`, `source_public_url`, `active`, `metadata_status`, `validation_status`,
`category`, `body_region`, `movement_pattern`, `equipment`, `exercise_type`, `mechanics`,
`laterality`, `difficulty`, primary/secondary/stabilizer muscles, `training_goals`,
`suitable_locations`, `contraindication_tags`, regression/progression/alternative IDs,
coaching cues, mistakes, safety notes, default sets/reps/rest, `tempo_guidance`,
video fields (`video_status: pending_license` for all), male/female anatomy asset + status,
`metadata_sources`, timestamps. Built by `tool/collect_movekit_catalog.ps1`,
`tool/exercise_metadata_agent.ps1`, `tool/exercise_metadata_review_agent.ps1`
(`5b19c63`, `b4133ad`).

### Identity contracts

| Contract | Enforced by |
| --- | --- |
| 412 entries; unique `canonical_id`, `slug`, `source_name` | `canonical_exercise_catalog_test.dart`, `exercise_library_catalog_test.dart` |
| No duplicate id/slug at load | `ExerciseCatalogRepository.load` throws `FormatException` |
| `canonical_id` matches `^mu_ex_[a-z0-9_]+$` | `ExerciseAnatomyService`; all 412 match |
| `slug` = id stem with `_`→`-` (`mu_ex_arnold_press` ↔ `arnold-press`) | holds for all 412 (checked 2026-11-26); no dedicated test (TODO) |
| Server allowlist IDs == catalog IDs | test "Training Plan server allowlist stays synced with all 412 IDs" |
| Server `anatomyReady` set == approved male set (172) | test "server anatomy metadata stays synced…" |
| Generated plan IDs ∈ catalog; name rewritten to canonical | `generate-training-plan` throws "Generated exercise is outside the canonical catalog" |
| Male art path == `assets/exercises/anatomy/male/<id>.png`, status `approved` | `resolveTrainingArtwork`; library test checks files exist |

### Name resolution (saved rows → catalog)

`CanonicalExerciseResolver.resolve`: (1) id as-is / lowercased with `-`→`_` / `mu_ex_`
prefixed; (2) normalized name vs `normalized_name`, `display_name`, `source_name`, `slug`
if exactly one match; (3) aliases if exactly one; otherwise `ambiguous` / `unknown`.

### Coach-selectable subset

`isCoachSelectable` = `active && validation_status == 'verified' && metadata_status ==
'metadata_validated'` → 392 of 412. The plan generator allowlist is all 412
(`TRAINING_EXERCISES = CANONICAL_EXERCISES`). UNKNOWN whether non-selectable exercises
should be offered to the model.

## 4. Other models

`lib/models/` holds 42 data classes (one per feature area, e.g. `weekly_coach_plan.dart`,
`recovery_context.dart`, `grocery_deals.dart`, `proactive_coach.dart` †).
`exercise_library_item.dart` is an older exercise model; whether it is still authoritative
anywhere is UNKNOWN.
