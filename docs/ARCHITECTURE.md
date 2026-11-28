# Architecture

## Stack

- **Client:** Flutter, package `future_project`, Dart SDK `>=3.8.0 <4.0.0`. Key packages
  (`pubspec.yaml`): `supabase_flutter`, `http`, `shared_preferences`, `flutter_secure_storage`,
  `cryptography`, `image_picker`, `camera`(+`camera_windows`), `file_selector`, `desktop_drop`,
  `video_player`, `media_kit*`, `audioplayers`, `record`, `health`, `flutter_reactive_ble`,
  `bluetooth_low_energy`, `permission_handler`, `device_info_plus`, `url_launcher`, `flutter_svg`.
  Note: `pubspec.yaml` and `pubspec.lock` have uncommitted changes.
- **Backend:** Supabase: Auth, Postgres + RLS (`supabase/migrations/`, 29 files), Storage,
  Deno edge functions (`supabase/functions/`, 9 folders). No `supabase/config.toml` in the repo.
- **Third-party APIs (server-side only):** OpenAI (Responses, Images edits, Moderations),
  Serper, Google Maps Geocoding, Pexels, Pixabay, Spoonacular (test function), MoveKit
  (placeholder). See [AI_COACH.md](AI_COACH.md) and [SECURITY_PRIVACY.md](SECURITY_PRIVACY.md).
- **Offline tooling:** PowerShell scripts in `tool/` (catalog collection, metadata, anatomy
  generation/publish, Windows run helpers); `tools/static_server.js` (Node static server; purpose
  TODO).

## Code layout

| Folder | Role |
| --- | --- |
| `lib/main.dart` | Splash, Supabase init, auth-driven root |
| `lib/screens/` | 24 screens; most own their loading, Supabase queries and UI state |
| `lib/services/` | Pure engines (`*_engine.dart`, deterministic, unit-tested) and Supabase-backed services/stores (`Supabase*Store`, `*Service`) |
| `lib/services/ble/`, `lib/services/health/`, `lib/services/validation/` | Wearables, Apple Health, recovery context, plausibility checks |
| `lib/models/` | Plain data classes with `fromJson`/`fromMap` |
| `lib/widgets/` | Shared UI (`muscle_up_ui.dart` design primitives, coach cards, body map, My Why section) |
| `lib/theme/app_theme.dart` | Colors/typography (gold theme, `3e9ac4c`) |
| `lib/config/` | Supabase config constants (contain keys — never print), `feature_flags.dart`, `meal_photo_config.dart`. No Gemini config: Gemini is prohibited in v1 ([ADR 0028](decisions/0028-no-gemini-in-v1.md)) |
| `lib/platform/`, `lib/debug/` | Conditional imports for web/Windows (media object URLs, curator refresh key) |

### State management

No state-management package (no provider/riverpod/bloc). Screens are `StatefulWidget`s
using `setState`; a few services expose `ChangeNotifier`/`ValueNotifier`/streams
(`grocery_item_deals_controller.dart`, BLE device manager/transports). Engines are
`const` classes with `evaluate(...)`-style pure functions, which is what most tests target.

### Pattern: engine + store

Recurring structure (e.g. weekly coach, behavior patterns, proactive coach, daily activity):
`XEngine` (pure decision logic) + `SupabaseXStore` (I/O) + `XService` (wires both). Writes that
must be atomic or validated go through Postgres RPCs (`save_coach_weekly_plan`,
`save_coach_daily_decision`, `replace_behavior_patterns_v1`, `sync_daily_activity_state_v1`,
`sync_wearable_daily_record`, `start_measurement_completion_deadline`,
`archive_legacy_my_why_and_start_v2`).

## Sources of truth (local vs remote)

| Data | Source of truth | Notes |
| --- | --- | --- |
| User profile | Supabase `user_foundations` (one row per `user_id`) | Created outside repo migrations (UNKNOWN) |
| Exercise catalog (412) | Bundled `assets/data/exercise_library/movekit_complete_catalog.json` | Server copy of IDs in `generate-training-plan/canonical-exercise-catalog.ts`, test-synced |
| Exercise anatomy art | Bundled `assets/exercises/anatomy/male/*.png` + catalog status | [ANATOMY_PIPELINE.md](ANATOMY_PIPELINE.md) |
| Training plan | Supabase `training_plans` (`status` active/archived) → `training_days` → `training_exercises` | Written by `generate-training-plan` (service-role client); the app itself only updates `training_exercises` in the repair path, which is dead code in the working tree |
| Training strategy | Supabase `training_strategy_drafts` (`status: ready`) | Written by `generate-training-strategy` (untracked migration) |
| Nutrition strategy | Supabase `nutrition_strategies` | Written by `nutrition-engine` |
| Coach decisions / weekly plan | Supabase via RPCs | Engines compute, DB persists |
| Food images | Supabase `food_visuals` + bucket `ingredient-images` | Edge function cache |
| My Why plaintext | Device only (encrypted before upload) | Key in secure storage |
| BLE paired devices | Device secure storage (`SecureBleDeviceRepository`) | |
| Recovery nutrition prefs | `shared_preferences` (`recovery_nutrition_service.dart`) | Only `SharedPreferences` user |
| Recipes, supplements, food catalogs | Dart code (`LocalCookForGoalRecipeProvider`, `supplement_catalog.dart`, `food_search_catalog.dart`, `FridgeFoodCatalog`) | `assets/nutrition/*` folders hold only `.gitkeep` |

## Caching

- **Exercise catalog:** in-memory cache in `ExerciseCatalogRepository`; `refresh: true` on every
  Training screen load; `_refreshAll` also clears `PaintingBinding.instance.imageCache`
  (`clear()` + `clearLiveImages()`). `rootBundle.loadString` has its own string cache; bundled
  assets only change on rebuild/restart.
- **Food images:** server-side cache in `food_visuals` (+ storage); refresh guarded by
  `x-image-refresh-key` header (debug curator only).
- **Grocery search:** server rate limiting via `grocery_search_rate_limits` and
  `claim_grocery_search_request`.
- **Today's Coach:** the client comment mentions an "AI/cache request" for Smart Priority; the
  cache lives in the missing `todays-coach` function (UNKNOWN).

## Platforms and build

Owner input: **v1 targets are iOS, Android and Web**; Windows is the development environment.

- Identity `io.muscleup.app` on Android (namespace/applicationId; `MainActivity` moved to
  `io/muscleup/app/`, uncommitted), iOS bundle id, Windows binary `MuscleUp` + MSIX
  (`msix_config`, protocol `io.muscleup.app`), Web manifest name "MuscleUp". Android `minSdk = 24`.
- `test/four_platform_release_contract_test.dart` (untracked) asserts Windows, Web, Android and
  iOS targets and consistent branding. linux/macos folders exist but are not covered.
- Windows dev: `.vscode/launch.json` "MuscleUp Windows"; `tool/run_windows.ps1` pins an MSVC
  toolchain path; `tool/register_windows_protocol.ps1` (untracked) presumably registers the
  `io.muscleup.app` protocol (used for auth redirects? UNKNOWN). `windows/compat/atlstr.h`
  (untracked) is a build shim (purpose TODO).
- `build/` (~1.7 GB) is git-ignored. `anatomy_batches/` (~258 MB) is tracked except
  untracked additions.

## AI cost control (decided 2026-11-27, not built)

Target architecture from [ADR 0030](decisions/0030-training-ai-spending-controls.md):

- **Rules first:** simple training adjustments and all pain substitutions run as deterministic server logic (reusing `TrainingAnatomyRepairService`, `AdaptiveTrainingService`, `ExerciseProgressionService` ideas and the planned `ExerciseAlternativeService`); OpenAI only for new cycles, full redesigns and explanations.
- **AI gateway helper** in `supabase/functions/_shared/`: rate limit → idempotency → in-flight lock → budget reservation → OpenAI call → usage reconciliation. Reused later by Today's Coach, Nutrition and other AI features.
- **Four-week cycles:** next plan generated on demand when the user returns; no background AI generation.
- Details: [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md).

## Training plan integrity (decided 2026-11-27, not built)

- **Invariant:** one `active` row per user in `training_plans` (unique partial index).
- **Writes:** Edge Function validates (server-side 412 catalog, anatomy mappings, equipment, exclusions, ADR 0027) → single RPC transaction saves plan/days/exercises, archives the previous plan and activates the new one; per-user advisory lock; stale requests (`based_on_plan_id` mismatch) rejected.
- **Concurrency:** ADR 0030 gateway (in-flight lock, idempotency) in front; app polls request status after a timeout.
- Details: [ADR 0031](decisions/0031-single-active-training-plan.md), [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md).
