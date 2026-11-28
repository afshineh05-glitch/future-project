# Testing and run commands

`test/` holds 64 files: 62 Dart and 2 PowerShell. Two edge functions also have Deno tests.
Toolchain seen on the dev machine: Flutter/Dart at `C:\src\flutter\bin`; Deno is **not**
on PATH (2026-11-26).

## Test styles

| Style | What it does | Examples |
| --- | --- | --- |
| Engine unit tests | Pure Dart logic with fixed inputs | `unified_coach_context_test`, `today_mission_engine_test`, `weekly_coach_engine_test`, `behavior_pattern_learning_engine_test`, `recovery_context_engine_test`, `vision_*_test`, `journey_engine_test`, `grocery_deals_engine_test`, `proactive_coach_engine_test` † |
| Migration contract tests | Read SQL files and assert tables, RLS, policies, RPCs | `*_migration_test.dart`, `body_progress_test`, `my_why_privacy_contract_test`, `my_why_voice_history_test` |
| Source contract tests | Read Dart/TS source or JSON and assert strings/counts | `canonical_exercise_catalog_test`, `exercise_library_catalog_test`, `training_plan_stabilization_test`, `grocery_search_edge_security_test`, `four_platform_release_contract_test` † |
| Widget tests (`testWidgets`) | Render UI | `dashboard_visual_test`, `startup_splash_test`, `journey_screen_test`, `wearables_hub_ui_test`, `grocery_prices_panel_test`, `grocery_item_deals_controller_test`, `measurement_completion_test` †, `muscle_up_visual_system_test` (staged) |
| PowerShell | Anatomy pipeline/provider contracts | `anatomy_artwork_pipeline_test.ps1`, `openai_anatomy_image_provider_test.ps1` |
| Deno | Edge-function pure logic | `supabase/functions/grocery-search/logic_test.ts`, `supabase/functions/generate-future-self/logic_test.ts` |

Source-contract tests break when you rename strings they look for; update them with the code.

## Commands (repo root)

`flutter test` may resolve packages. `pubspec.yaml`/`pubspec.lock` have uncommitted changes:
never run `flutter pub upgrade`, and check `git status` afterwards.

```powershell
flutter test
```

```powershell
flutter test test/canonical_exercise_catalog_test.dart test/exercise_library_catalog_test.dart test/training_plan_stabilization_test.dart test/anatomy_production_service_test.dart
```

```powershell
flutter analyze
```

```powershell
powershell -ExecutionPolicy Bypass -File test/anatomy_artwork_pipeline_test.ps1
```

```powershell
deno test supabase/functions/grocery-search/logic_test.ts supabase/functions/generate-future-self/logic_test.ts
```

```powershell
git diff --check
```

Edge Function handler tests (Node 24 runs TypeScript directly; no Deno or network needed;
all AI/Supabase calls are faked):

```powershell
node --test supabase/functions/_tests/shared.test.ts supabase/functions/_tests/analyze_meal.test.ts supabase/functions/_tests/my_why_recovery.test.ts supabase/functions/_tests/todays_coach.test.ts
```

Last run 2026-11-26: 51 passed. Full `flutter test --no-pub`: 501 passed. The `index.ts` entry
files (Deno `npm:` imports) still need `deno check` in CI.

## Running the app

- VS Code: launch config "MuscleUp Windows" (`.vscode/launch.json`, `deviceId: windows`).
- `tool/run_windows.ps1` (untracked): sets a pinned MSVC toolchain path, then
  `flutter run -d windows --no-pub`.
- Journey V2 local access flag: see [journey_v2_internal_access.md](journey_v2_internal_access.md).

## Gaps (TODO)

- No test pins the Stair Climber publish exclusion or the slug ↔ ID rule.
- No tests for the edge functions missing from the repo (`todays-coach`, `analyze-meal`).
- No test covers a write path for `workout_sessions` (none found in the app).

Status: during the 2026-11-26 implementation the Node handler tests (51 passed) and the full
`flutter test --no-pub` suite (501 passed) were run; Deno and PowerShell suites were not.
