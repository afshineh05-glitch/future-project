# Current state

Snapshot 2026-11-26 at HEAD `dffe0c0` on `main` (remote `origin` on GitHub). Re-verify
before relying on any of it.

## 1. Dirty-worktree warning

Before these docs were added, `git status --short` listed **89** entries: staged, unstaged,
mixed (`MM`) and untracked files across `lib/`, `test/`, `supabase/`, platform folders,
`pubspec.yaml`/`pubspec.lock`, `anatomy_batches/` and `assets/`. None of it is committed and
it is the owner's in-progress work. **Never reset, revert, stash, clean, checkout over, or
delete it.** Docs say whether each behavior comes from HEAD or the working tree († = untracked).

Main uncommitted themes:
- **Visual identity**: staged `lib/widgets/muscle_up_ui.dart`, `app_theme.dart`, `muscle_up_visual_system_test.dart`; many screens restyled; `desktop_readable.dart` staged as deleted but present again untracked.
- **Release identity**: Android/iOS ids → `io.muscleup.app`, `MainActivity` moved, Windows `MuscleUp` binary, web manifest, `four_platform_release_contract_test.dart` †.
- **Proactive coach** †: model, engine, service, tests, migration `202609230001`.
- **Measurement completion** †: service, test, migration `202611130001`.
- **Training**: strategy drafts migration †, FK decouple migration †, `generate-training-strategy` modified, `training_plan_screen.dart` keeps unmatched rows.
- **Wearables hidden** via `lib/config/feature_flags.dart` †.
- Config file `supabase_config.dart` modified (contains keys). `gemini_config.dart` (newline-only
  change) was **deleted from the working tree on 2026-11-27** under the Gemini removal
  ([ADR 0028](decisions/0028-no-gemini-in-v1.md)); guard test `test/no_gemini_dependency_test.dart` added.

## 2. What is built (by milestone)

| Period | Milestones (commits) |
| --- | --- |
| Jul–Aug 2026 | Project start `9c4d2c4`; meal image storage/scans `6550f25`; My Foundation onboarding `b2e1eb7`, `f69622b`; auth/dashboard `2d52eb2`; Today's Coach `52d14c8`, `c661d20` |
| Aug 2026 | Training plan + anatomy foundation `4ceb553`; training strategy `746a450`; Nutrition foundation `e10991b`; Nutrition smart systems + supplements `f0ad069`; My Vision, adaptive training, Future Self, progress `f6156b1` |
| Sep 1–12 | Body Progress + My Why V2 recovery `cbce615`; Vision intelligence/milestones `dd2ce86`; ingredient image curator `c6561fe`; Apple Health `9449d8b`; wearable validation, Medical Validation Library, wearable sync, Recovery Context `071d1d8`…`2ca944a`; Coach daily decisions, Weekly Coach, End-of-Day, Wearables Hub, Unified Coach Context `c6dee54`…`c2b0483`; BLE + canonical exercise library `8c2478a`; exercise metadata `5b19c63`, `b4133ad` |
| Sep 15–23 | Behavior patterns `beb4af7`; Today's mission + daily activity `2d84fa5`; Journey V2 `aefaa58`, `74fbdbf`; Intelligent Fridge deals `5099878`; anatomy pipeline `b29eeb2`, `948ffd3`; Serper grocery search and price tiers `ae9f5da`…`790bf72`; gold dashboard theme `3e9ac4c` |
| Nov 12 | Auth + password recovery fix `b1648c9`; VS Code config `bdc3b40` |
| Nov 22 | Reviewed male anatomy `d1f6abe`; My Training ↔ library `4db1ef3`; count updates `b01ceb1`, `bb672ca`; full catalog `dffe0c0` |

## 3. Verified training/catalog facts

| Claim | Evidence |
| --- | --- |
| Full exercise catalog = 412 | catalog JSON (412 unique ids/slugs); tests; server allowlist 412 |
| 392 coach-selectable | `isCoachSelectable` over catalog |
| 172 approved male anatomy cards; 0 female | catalog statuses; 172 PNGs in `assets/exercises/anatomy/male/`; 172 `anatomyReady: true`; `b01ceb1`, `bb672ca` |
| Missing anatomy → "Anatomy coming soon", no substitute art | `resolveTrainingArtwork`; `_NoCanonicalAnatomy`; tests |
| My Training personal, Exercise Library = full catalog | `training_plan_screen.dart`; library test |
| Stair Climber duplicate excluded from publishing | `tool/publish_training_anatomy.ps1`; copies in `anatomy_batches/batch_014/rejected/` † |

Details: [DATA_MODEL.md](DATA_MODEL.md), [ANATOMY_PIPELINE.md](ANATOMY_PIPELINE.md).

## 4. Known risks and technical debt

| # | Item | Evidence / impact |
| --- | --- | --- |
| R1 | Schema outside repo: `user_foundations`, `meal_scans`, `training_plans/days/exercises`, `coach_daily_history`, legacy `exercises`, bucket `meal-images` | Used in code, not created by any migration. `202608240001` even has foreign keys to `training_plans`/`training_days`, so a fresh Supabase project cannot be rebuilt from the repo |
| R2 | Edge functions `todays-coach` and `analyze-meal` are **deployed** (verified 2026-11-26) but their source is in no commit and nowhere on this machine | **Recovered 2026-11-26** from the reviewed deployed copies into `supabase/functions/todays-coach/` and `supabase/functions/analyze-meal/` (hardened, uncommitted, not deployed) ([BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §1) |
| R3 | Nothing in the app writes `workout_sessions` / `workout_exercise_performances` | Tables + RLS exist (`202608240001`) and many engines read them, but there is no workout logging UI. Owner: this core loop is the top v1 priority ([ROADMAP.md](ROADMAP.md) Phase 3) |
| R4 | Unused `apiKey` constant in `gemini_config.dart`, in git since `6550f25` and pushed | Treated as potentially exposed until the owner verifies it (format alone proves nothing). Plan decided: verify → revoke/rotate if real → remove file; no automatic history rewrite ([ADR 0018](decisions/0018-gemini-credential-remediation.md)). **2026-11-27:** value is not Google API-key format (not a confirmed exposure; owner still verifies); file **removed from working tree** (uncommitted, still in history); guard test added |
| R5 | Dead repair path in `training_plan_screen.dart` (working tree) | `rejectedExerciseCount`/`anatomyRepairTargets` never set → banner and `_repairTrainingPlanCatalog` unreachable; `TrainingAnatomyRepairService` still covered by 2 tests. **Decided (future work):** remove the dead UI/state and refactor the scoring into `ExerciseAlternativeService` ([ADR 0016](decisions/0016-exercise-alternative-service.md)) |
| R6 | Server allowlist "do not hand-edit" but no generator found | Sync test catches drift |
| R7 | Anatomy state files stale | `anatomy_generation_manifest.json` (2026-09-15), `male_anatomy_checkpoint.json` (2026-09-17) |
| R8 | Status-check mismatch | `resolveTrainingArtwork` needs `== 'approved'`; `resolveApproved` accepts `startsWith('approved')` |
| R9 | Orphan screens | `JourneyScreen` and `WearableDebugScreen` dashboard entries were removed in `3e9ac4c`. Decided: Journey out of v1 (ADR 0012); debug screen kept, unreachable, debug-only if re-exposed (ADR 0023) |
| R22 | Health/Bluetooth permissions declared although wearables are out of v1 | HealthKit in iOS Release entitlements, Health + Bluetooth usage keys, Android Bluetooth permissions (ADR 0023, L16) |
| R10 | Temporary debug code | `lib/debug/*` "TEMP DEBUG CURATOR - REMOVE AFTER IMAGE LIBRARY IS APPROVED"; `test-spoonacular-food-images` function |
| R11 | Placeholders | `exercise-video` awaits MoveKit API; all catalog videos `pending_license`; `assets/nutrition/*` only `.gitkeep` |
| R12 | Outdated READMEs | `README.md` is the Flutter template; `README.txt` describes an old manual anatomy integration |
| R13 | Very large screens | `my_foundation_screen.dart` 3840, `nutrition_home_screen.dart` 2949, `training_plan_screen.dart` 2933 lines with UI, I/O and logic mixed |
| R14 | Repo weight | `anatomy_batches/` ~258 MB of PNGs tracked in git |
| R15 | Legacy anatomy assets | `assets/anatomy/` (25, used by `smart_body_map.dart`) and 51 PNGs in `assets/exercises/anatomy/` root (not used by training resolver) |
| R16 | No account deletion / privacy policy flow found | grep of `lib/` |
| R17 | Tests not run during doc work | See [TESTING.md](TESTING.md) |
| R18 | **HEAD's `generate-training-strategy/index.ts` contains Dart code** (a copy of a Flutter screen), not TypeScript | **Verified 2026-11-26: production runs exactly the uncommitted 117-line TS version** — git cannot restore the deployed function until it is committed (audit §6g) |
| R30 | Four deployed Gemini connectivity tests — `test`, `test2`, `test-gemini`, `rapid-worker` — call Gemini through the shared `GEMINI_API_KEY` secret with no in-function auth, rate limit, spending cap or timeout, are callable with only the public anon key, and expose provider/configuration errors. No app/repo caller; none needed for Canada v1 (OpenAI-only, ADR 0021). Credential activity, billing and invocation counts unverified | Four-function decommission + key-revocation plan written, not executed (audit §6h–§6l). **2026-11-27:** all 17 deployed functions checked — no other reads `GEMINI_API_KEY` (§6o), so removal breaks no feature. **Owner confirmed** the secret is absent from Supabase and no Gemini key was ever obtained → the four functions cannot call Gemini; revocation and secret removal **not applicable**. Remaining: delete the four functions **after database-side callers are verified**, and commit the approved local cleanup. Gemini is prohibited in v1 ([ADR 0028](decisions/0028-no-gemini-in-v1.md)); owner-approval checklist: [GEMINI_REMOVAL_CHECKLIST_2026-11-27.md](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md) |
| R31 | Deployed duplicates `dynamic-processor` (old plan generator, **no exercise catalog**) and `super-worker` (old AI strategy engine) are callable by **any signed-in user**: off-catalog plans can be written to the user’s own `training_*` rows, unlimited OpenAI spend, full Foundation (incl. measurements) sent to OpenAI, full payloads logged, raw errors returned. Not used by the app | Classified duplicate + candidate for decommissioning (audit §6l); database schedules/triggers that might call them unverified Kept as decommissioning candidates until the database-side check (audit §7a; ADR 0030 §9) |
| R29 | Training plan pipeline ignores level, age, recovery and injuries in deterministic code; injuries and equipment are enforced only by the AI prompt; day-count clamp mismatch (0 → 2 vs 1); `adjust` has no rate limit; no `store: false` | Fixes proposed, not implemented (audit §6g); deployed `generate-training-plan` (2026-11-15) **behaves like HEAD**: identical 412-ID allowlist, cosmetic diff only (audit §6p). Extra production findings: unbounded adjust input, no rate limit, possible duplicate active plans (race), raw errors and model output in logs/responses (§6p T2–T9) **2026-11-27:** cost-control architecture approved (ADR 0030 §1–6: rules-first adjustments, idempotency, rate limits, leaner prompts); central AI budget system and tier differences approved (§7–8); exact budgets and quotas open; plan: [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md); not implemented |
| R19 | `ai_service.dart` (HEAD **and** working tree) sends the anon key as Bearer to `analyze-meal` | The deployed function has **no user auth at all** (audit §6e). **FIXED LOCALLY 2026-11-26** (user token); production unchanged |
| R28 | Deployed `analyze-meal`: no in-function auth (anon key enough), no rate limits, up to **9 paid vision calls per scan** (3 app × 3 function retries), no image size/type/base64 validation, no `store: false`, no image moderation, no teen/age enforcement, raw provider errors returned | Source recovered and **FIXED LOCALLY 2026-11-26**; age is self-reported, consent/entitlements BLOCKED; photo storage kept OFF; not deployed |
| R20 | `meal-images` assumed public (`getPublicUrl`) | Meal photos (incl. teens') readable by URL if public; bucket state unknown. **Decided target:** private + signed URLs ([ADR 0017](decisions/0017-private-meal-photo-storage.md)); photo logging disabled until verified |
| R21 | No Supabase access in this environment | CLI, access token, DB password all missing; audit §0 lists what is needed |
| V1–V9 | Local fixes accepted **provisionally**; nine verification requirements stay open (Deno runtime, SQL execution, production schema/RLS, global AI spend, real recent-auth, old app versions, age/consent/entitlements, private photo storage, AI safety/privacy) | [IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md) §0 |
| R23 | 17 Edge Functions deployed, only 9 in the repo | 8 deployed-only functions with no source in git (incl. `test`, `test2`, `test-gemini`, `dynamic-processor`, `rapid-worker`, `super-worker`); none are called by the app ([BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §6a) |
| R24 | `generate-future-self` and `grocery-search` (repo **and deployed** versions, §6q) have no age, consent or feature-flag checks | Direct calls could bypass v1 restrictions; deployed versions unverified |
| R25 | Legacy "Verify JWT" is ON for **all 17** deployed functions (10 checked in the dashboard, all 17 confirmed via read-only MCP metadata 2026-11-27, audit §6j), but the **public anon key satisfies it** | Gateway setting gives no user-level protection; each function's own auth code decides; 8 have no reviewed source (audit §6b) |
| R32 | Deployed `generate-future-self` has **no rate limit or quota**: each call runs moderation + `gpt-5-mini` vision + a `gpt-image-2` edit (most expensive path); also no age/consent gate for face/body photos | Verified via MCP (audit §6q F1–F2); fix proposed, not implemented |
| R33 | Deployed `resolve-food-image`: any signed-in user can **set the shared image** for an uncached ingredient key by pairing it with an unrelated `food_name`, and can call `candidates` (Pexels/Pixabay) without limit | Verified (audit §6q R1–R2); byte-identical to repo; fix proposed |
| R34 | Deployed `nutrition-engine` treats 13–17-year-olds like adults (adult BMR, fat-loss deficits, numeric calorie budgets); Smart Supplements show creatine as "Recommended" and caffeine doses to all users; production `analyze-meal` has no age check; allergy handling ignores "Other" and misses soy, sesame, mustard, sulphites; teens can still read cached adult targets via the REST API (RLS has no age condition) | **Decided 2026-11-27** ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md): two experiences, adult-only Smart Supplements after review, allergy safety launch blocker, date of birth, server-side enforcement). Implementation planned, not started ([NUTRITION_ENGINE_PLAN_2026-11-27.md](NUTRITION_ENGINE_PLAN_2026-11-27.md)); age-18 transition open U11 (2026-11-27): Calorie Magnifier and logging kept for teens as educational tools; teen calorie numbers off until review. Open: U1–U10 |
| R35 | `test-spoonacular-food-images` is an unused test function any signed-in user can call (Spoonacular quota) | Decommission candidate (audit §6q), not executed |
| R36 | Database-side callers (pg_cron, pg_net, webhooks, triggers) of deployed functions are unverified — **gate for deleting the four Gemini tests** | Read-only SQL ready (audit §7a); needs owner run or `database` MCP group approval |
| R37 | Duplicate active training plans possible: deployed `generate-training-plan` checks then inserts after a 30–65 s AI call; `adjust` swaps in three non-transactional steps; `dynamic-processor` repeats the pattern; app retries after a 75 s timeout create new requests. Readers hide duplicates (newest wins). Existence in production and any DB uniqueness rule [Prod?] | **Decided 2026-11-27** ([ADR 0031](decisions/0031-single-active-training-plan.md): DB-enforced single active plan, transactional replacement, stale-request check, ADR 0030 locks). Plan: [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md). Not implemented; production verification pending |
| R26 | `my-why-recovery-key` (deployed = repo) returns the raw My Why key to any valid session **before checking the operation**; no re-auth, no rate limit, no KEK rotation | User auth and scoping are correct. **FIXED LOCALLY 2026-11-26** (operation first, step-up, delete guard, rate limit, versioned KEKs); not deployed ([IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md)) |
| R27 | Deployed `todays-coach`: correct user auth and scoping, but **no rate limits**, cache bypass via client `localDate`, unbounded `dailyContext`, **no teen-safety rules** (guard allows calorie guidance), full Foundation sent to OpenAI, full model payloads logged | Source recovered into the repo and **FIXED LOCALLY 2026-11-26** (limits, trusted dates, bounded context, teen rules, minimization, safe logs); `daily_coach_priorities` migration BLOCKED; not deployed |

## 5. Plan and open questions

- All decisions at a glance: [DECISION_LOG.md](DECISION_LOG.md).
- How to unblock the backend audit: [SUPABASE_READONLY_AUDIT_GUIDE.md](SUPABASE_READONLY_AUDIT_GUIDE.md).

- Product direction (owner input 2026-11-26): [PRODUCT_VISION.md](PRODUCT_VISION.md).
- V1 scope and launch blockers: [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) (product decisions Q1–Q13).
- Ordered work: [ROADMAP.md](ROADMAP.md) — security → backend reproducible → workout logging →
  teen safety/store → stabilize → platforms → monetization → v2.
- Technical owner questions: [AI_COACH.md](AI_COACH.md), [SECURITY_PRIVACY.md](SECURITY_PRIVACY.md),
  [FEATURE_RATIONALE.md](FEATURE_RATIONALE.md).
