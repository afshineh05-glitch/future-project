# Feature map

Derived from `Navigator.push` / `MaterialPageRoute` calls, `functions.invoke(...)`,
Supabase `.from(...)` calls and service imports. Line counts are a size hint (working tree).

## App entry and auth

`lib/main.dart`: `MuscleUpStartup` shows `assets/images/muscleup_splash.png` for at least
1.8 s while `Supabase.initialize` runs → `FutureProjectApp` listens to
`onAuthStateChange`:
- no session → `WelcomeScreen` → `SignupScreen` / `LoginScreen`;
- session → `DashboardScreen`;
- `passwordRecovery` event or web path `/reset-password` → `UpdatePasswordScreen`
  (`password_recovery_screen.dart`). Auth/recovery fixed in `b1648c9`.

## Navigation tree

```
DashboardScreen (745)
├─ IntelligentCoachScreen (564)
│  ├─ MyFoundationScreen (3840)           8-step profile / onboarding
│  ├─ TodaysCoachScreen (2158)
│  │   └─ proactive actions → Training / Nutrition / Weekly / Body Progress
│  ├─ TrainingPlanScreen (2933)            "My Training" + Exercise Library sheet
│  ├─ NutritionHomeScreen (2949)
│  │   ├─ NutritionProfileScreen (466)
│  │   ├─ CookForGoalRecipeScreen (182)
│  │   ├─ SupplementDetailScreen (315)     via smart_supplement_section.dart
│  │   └─ IntelligentFridgeScreen (1120)
│  │       └─ IngredientImageCuratorScreen (1291)  kDebugMode only
│  ├─ WeeklyCoachScreen (340)
│  └─ BodyProgressScreen (505)             blocked until measurements exist
├─ WearablesHubScreen (1407)               hidden: FeatureFlags.enableWearables = false
├─ VisionScreen (2361)                     My Vision
│  ├─ VisionMilestonesScreen (240)
│  └─ actions → Training / Nutrition / Body Progress
├─ CalorieScannerScreen (768)              "AI Calorie Magnifier"
│  └─ MealAnalysisResultScreen (284)
└─ MyFoundationScreen                      profile
```

Not reachable from any `Navigator` call: `JourneyScreen` (375, gated by
`internal_feature_access` or the debug define `ENABLE_JOURNEY_V2`; see
[journey_v2_internal_access.md](journey_v2_internal_access.md)) and `WearableDebugScreen`
("Apple Health Test", 316). Both dashboard entries were removed in `3e9ac4c`; the debug
screen's removal is asserted by `wearables_hub_ui_test.dart`.

## Features: code, data, backend

| Feature | Screens / services | Supabase tables (read/write) | Edge function / external |
| --- | --- | --- | --- |
| Profile / onboarding (My Foundation) | `my_foundation_screen.dart`, `models/user_profile.dart` | `user_foundations` (upsert by `user_id`, with a "schema fallback" retry) | — |
| Dashboard | `dashboard_screen.dart`, `widgets/dashboard_card.dart`, `widgets/muscle_up_ui.dart` | — | — |
| Today's Coach | `todays_coach_screen.dart`, `today_mission_engine`, `today_coach_recovery_advisor`, `today_weekly_mission_advisor`, `end_of_day_coach_service`, `unified_coach_context_engine`, `proactive_coach_*` (untracked) | `user_foundations`, `coach_daily_history`, `coach_daily_decisions` (RPC `save_coach_daily_decision`), `workout_sessions`, `proactive_coach_interventions`, `daily_activity_state` (RPC) | `todays-coach` (deployed; **source not in repo**) |
| Weekly Coach | `weekly_coach_screen.dart`, `weekly_coach_engine.dart`, `weekly_coach_service.dart` | `coach_weekly_plans` (RPC `save_coach_weekly_plan`), `wearable_daily_records`, `workout_sessions` | — |
| Training plan (My Training) | `training_plan_screen.dart`, `adaptive_training_*`, `exercise_progression_service`, `exercise_preference_service`, `training_behavior_service` | `training_plans`, `training_days`, `training_exercises`, `training_strategy_drafts`, `workout_exercise_performances`, `exercise_preference_events` | `generate-training-strategy`, `generate-training-plan` (OpenAI) |
| Exercise Library + catalog | `exercise_catalog_repository`, `canonical_exercise_resolver`, `coach_exercise_catalog`, `exercise_catalog_validation_service`, `muscle_taxonomy` | bundled JSON (no table) | — |
| Exercise anatomy | `exercise_anatomy_service`, `anatomy_production_service`, `training_anatomy_repair_service` | bundled assets | `tool/*.ps1` pipeline — see [ANATOMY_PIPELINE.md](ANATOMY_PIPELINE.md) |
| Exercise video | `exercise_video_service`, `licensed_video_matcher`, `widgets/exercise_video_player.dart` | — | `exercise-video` (MoveKit placeholder; "Do not guess the final endpoint") |
| Nutrition strategy & log | `nutrition_home_screen.dart`, `nutrition_engine_service`, `nutrition_profile_service`, `nutrition_food_log_service` | `nutrition_profiles`, `nutrition_strategies`, `nutrition_food_logs` | `nutrition-engine` (deterministic; `meal_builder` mode) |
| Meal builder / recipes / supplements | `meal_builder_substitution_service`, `cook_for_goal_recipe_service` (`LocalCookForGoalRecipeProvider`), `smart_supplement_service`, `recovery_nutrition_service` | `user_food_source_preferences` | — (local logic) |
| Calorie scanner | `calorie_scanner_screen.dart`, `ai_service.dart`, `meal_service.dart` | `meal_scans`; storage bucket `meal-images` | `analyze-meal` (deployed; **source not in repo**; client sends anon key as Bearer; function has no user auth — audit §6e) |
| Food images | `food_visual_service`, `ingredient_image_service`, `widgets/nutrition_asset_image.dart` | `food_visuals` (service-role only) | `resolve-food-image` (Pexels, Pixabay; bucket `ingredient-images`) |
| Intelligent Fridge & grocery deals | `intelligent_fridge_*`, `grocery_deals_engine`, `grocery_item_deals_controller`, `serper_grocery_search_provider`, `deals_location_service` | `user_fridge_items`, `user_shopping_areas`, `commerce_events`, `grocery_search_rate_limits` | `grocery-search` (Serper, Google Maps geocode) |
| My Vision / Future Self | `vision_screen.dart`, `future_vision_service`, `future_self_*`, `vision_*_engine`, `future_body_template_resolver` | `vision_profiles`, `vision_daily_reflections`; bucket `future-self-images` | `generate-future-self` (OpenAI images + moderation) |
| My Why | `widgets/my_why_section.dart`, `my_why_*` services | `my_why_entries`, `my_why_voice_recordings`, `my_why_key_envelopes`, `my_why_legacy_archives`; bucket `my-why-private` | `my-why-recovery-key` |
| Body Progress | `body_progress_screen.dart`, `body_progress_service`, `vision_body_progress_engine`, `measurement_completion_service` (untracked) | `body_progress_checks`; RPC `start_measurement_completion_deadline` (untracked) | — |
| Journey V2 | `journey_screen.dart`, `journey_engine`, `journey_service`, `journey_access_service` | reads many tables; `internal_feature_access` | — |
| Behavior learning | `behavior_pattern_learning_engine`, `behavior_pattern_service` | `behavior_patterns` (RPC `replace_behavior_patterns_v1`) | — |
| Wearables / health / BLE | `wearables_hub_*`, `services/ble/*`, `services/health/*`, `validation/medical_validation_library.dart` | `wearable_daily_records` (RPC `sync_wearable_daily_record`) | Apple Health via `health` package; BLE Heart Rate Service |

## How the parts connect

- **My Foundation is the hub.** `user_foundations` is read by Today's Coach, Weekly Coach,
  Intelligent Coach (gating), and by the `generate-training-strategy`, `generate-training-plan`,
  `nutrition-engine` and `generate-future-self` functions.
- **Training → Coaching → Vision.** Plans and `workout_sessions` feed adaptive training,
  weekly/daily coaching, behavior patterns, daily activity state, Vision progress and Journey.
- **Wearables → Recovery → Coaching.** `wearable_daily_records` → `RecoveryContextEngine` →
  Today's Coach recovery advice and `UnifiedCoachContextEngine` priority.
- **Nutrition ↔ Training.** Recovery nutrition uses the day's workout status
  ("Followed my Training Plan / Different Workout / Rest Day").
- **Body Progress ↔ Vision.** `VisionBodyProgressEngine` and milestones read body checks.

Gap: no app code was found that **writes** `workout_sessions` or
`workout_exercise_performances` (grep for insert/upsert). Many features read them.
UNKNOWN how they get populated (see [CURRENT_STATE.md](CURRENT_STATE.md)).
