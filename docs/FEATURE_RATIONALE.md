# Feature rationale

Only rationale that is written in code comments, tests, migrations or commit subjects is
recorded here. Commit messages have no bodies, so most "why" is UNKNOWN. Each entry
cites its evidence; owner questions follow.

| Choice | Evidence-backed reason | Evidence |
| --- | --- | --- |
| One canonical 412-exercise catalog with stable IDs | Legacy `exercises` table "is no longer authoritative"; generator must "Never invent, rename, approximate" exercises | migration `202611150001` †, plan prompt, [ADR 0001](decisions/0001-canonical-exercise-catalog.md) |
| "Anatomy coming soon" instead of substitute art | "Legacy, non-canonical anatomy paths are deliberately rejected"; client "never substitutes unrelated artwork" | `exercise_anatomy_service.dart`, `generate-training-plan/index.ts`, [ADR 0002](decisions/0002-anatomy-no-substitutes.md) |
| Anatomy readiness does not limit plan generation | "Every canonical exercise is eligible for a personal plan. Anatomy readiness is presentation metadata only" | `generate-training-plan/index.ts`, `dffe0c0` |
| Keep unmatched saved plan rows (working tree) | "Missing anatomy is a presentation state, not a reason to rebuild or hide the user's saved plan" | `training_plan_screen.dart` (uncommitted) |
| Two-stage training generation | Stage 2 "DO NOT redo user analysis … DO NOT contradict the supplied strategy" | `generate-training-plan/index.ts`, `generate-training-strategy` |
| Deterministic coaching decisions; AI only for wording | Proactive engine "never asks an AI model to decide whether a concern exists"; Today mission "never records completion or alters a plan"; local priority is "a safe fallback" | engines, `todays_coach_screen.dart`, [ADR 0005](decisions/0005-deterministic-coach-engines.md) |
| User-reported condition outranks data | "How you feel matters more than positive wearable or training signals today." | `unified_coach_context_engine.dart` |
| Daily decisions only on explicit choice | "Call only in response to an explicit user choice." | `coach_daily_decision_service.dart` |
| Measurements never gate training | "Circumference measurements are optional progress metadata, never a gate." | `generate-training-strategy/index.ts` (modified) |
| Body Progress needs measurements first | Snackbar "Add your measurements before opening Body Progress." | `intelligent_coach_screen.dart` |
| Conservative health-data validation | "Central conservative sanity and freshness rules … reject impossible/contextually unusable values" | `wearable_validation_service.dart`, `medical_validation_library.dart` (`5476c5c`) |
| Wearables hidden but kept | "Wearables stays compiled and its backend remains untouched so it can be re-enabled without restoring deleted code or migrations." | `lib/config/feature_flags.dart` †, [ADR 0006](decisions/0006-wearables-feature-flag.md) |
| Generic BLE only | "Generic support for the Bluetooth SIG Heart Rate Service only." | `ble_wearable_adapter.dart` |
| Client-side encryption for My Why | Private journal; minimizes operator access to plaintext | [my_why_v1_privacy.md](my_why_v1_privacy.md) |
| Journey V2 off by default | "disabled unless the authenticated user has an explicit server-side grant" | [journey_v2_internal_access.md](journey_v2_internal_access.md) |
| Third-party keys behind edge functions | "Keeps Serper credentials and provider-specific behavior behind the Edge Function." | `serper_grocery_search_provider.dart`, [ADR 0007](decisions/0007-provider-secrets-server-side.md) |
| Grocery deals need retailer evidence | Commits "verify retailer evidence", "show verified online grocery listings"; "Verified Nearby Deals retain the existing strict organic/page-evidence path" | `3f1f8e4`, `929f2bb`, `grocery-search/index.ts` |
| Offers separate from guidance | "Optional savings, separate from nutrition guidance" | `nutrition_home_screen.dart` |
| Strict food-image matching | "This prevents … a chicken result from being stored for turkey" | `resolve-food-image/index.ts` |
| No guessed video endpoint | "Do not guess the final endpoint or schema." | `exercise-video/index.ts` |
| Stair Climber card excluded | Edge cache had two copies; wait for a separately reviewed source | `tool/publish_training_anatomy.ps1`, [ADR 0004](decisions/0004-exclude-duplicate-stair-climber-card.md) |

## Rationale stated by the owner (2026-11-26)

| Choice | Owner's reason |
| --- | --- |
| Teen/beginner focus with simple, guided, low-risk design | Main audience doesn't know where to start; avoid confusing users with charts and data |
| Today's Coach = one concrete daily action | Avoid repeating generic Training / Hydration / Recovery / Nutrition cards |
| Skippable measurements (7 days, no fake values, app stays open) | Don't block beginners; limit only features that need measurements |
| Deterministic engines decide, AI explains | AI must not make medical or high-risk decisions |
| Nutrition inside coaching | It is part of one lifestyle coach, not a separate app |
| Vision / Future Self / My Why | Motivation and building a future identity |
| Body Progress beyond weight | Track real body change |
| Wearables kept for v2 | v1 focuses on core exercise experience on mobile and web |
| Windows not a v1 target | It is the development environment |
| Mixed revenue | Affiliate + membership + ads ([ROADMAP.md](ROADMAP.md) Phase 7) |
| Workout logging first | Without it Coach, Vision, Journey and Progress cannot learn from real behavior |
| Event log + online-first offline queue | Final results are not enough to understand behavior; no workout may be lost to connectivity ([ADR 0008](decisions/0008-workout-event-log-online-first.md)) |
| Pain stops the exercise and leads the Coach | Safety for beginners and teens; no diagnosis |
| Health data never reaches ads | Teen audience; minimal, consented data |

## Still open (rationale UNKNOWN)

1. Why MoveKit as the exercise source, and what are its licensing terms (video `pending_license`)?
2. Why a 21-day Body Progress cycle? (The 7-day measurement window is now owner-confirmed.)
3. Why OpenAI `gpt-5-mini` for plans, and is there a cost/latency budget?
4. Why is Journey limited (quality, privacy, or scope)?
5. Remaining product decisions in [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) §4. Decisions taken on
   2026-11-26 are recorded as ADRs 0008–0016 in [decisions/](decisions/).
