# Backend and repository audit — 2026-11-26

Read-only. No code, migrations, data, functions, secrets, git history or uncommitted work
were changed. Statuses: **Verified** · **Missing** · **Unknown** · **Requires owner decision**.

## 0. Access available for this audit

| Access | Status | Evidence |
| --- | --- | --- |
| Supabase CLI | **Missing** | not on PATH; `supabase/.temp/` shows a past link (CLI v3.1.0 cache, Postgres 17.6) |
| Supabase personal access token | **Missing** | no `~/.supabase/access-token`, no env var |
| Database password / connection string | **Missing** | `supabase/.temp/pooler-url` has no password; no `PG*`/`DATABASE_URL` env |
| Service-role key | **Missing** (correctly) | not in the app or env |
| App's public (anon) key | Available | used only for unauthenticated, non-executing probes below |
| Linked project | **Verified** | `supabase/.temp/project-ref` equals the project in `lib/config/supabase_config.dart` |

Probes made (read-only, no function executed):
- `POST /functions/v1/<name>` **without** an Authorization header → the gateway rejects it
  before the function runs.
- `GET /rest/v1/` (OpenAPI schema) with the anon key → **401** (schema not exposed).
- `GET /storage/v1/bucket/meal-images` with the anon key → "Bucket not found".

### Access needed to finish the audit (pick one per item)

| Goal | What is needed |
| --- | --- |
| Download `todays-coach` / `analyze-meal` source | Supabase CLI + `supabase login` (personal access token), then `supabase functions download <name>`; **or** copy the code from Dashboard → Edge Functions |
| Schema, RLS, triggers, functions, FKs, indexes | DB password for `supabase db dump --schema-only`; **or** owner runs the read-only SQL in §7 in the SQL editor and shares the output |
| Storage bucket + policies | Same SQL (§7) or Dashboard → Storage → Policies |

## 1. Edge functions `todays-coach` and `analyze-meal`

| Finding | Status | Evidence |
| --- | --- | --- |
| Both are **deployed** | **Verified** | HTTP 401 `UNAUTHORIZED_NO_AUTH_HEADER` for both; control name returns 404 `NOT_FOUND` |
| Both require a JWT at the gateway (verify_jwt on) | **Verified** | same 401 response |
| Source in this repo, now or in any commit | **Missing** | `git log --all` path search: none; the only commits mentioning `todays-coach` (`4cb922e`, `c661d20`) change Dart only |
| Source elsewhere on this machine | **Missing** | directory search under the user profile (depth 7, AppData/build/node_modules excluded): none |
| Models, prompts, safety rules, tables written | **Unknown** | needs source |
| `analyze-meal` caller identity | **Verified risk** | `ai_service.dart` (both **HEAD and working tree** — corrected in §6e) sends `Authorization: Bearer <anon key>` instead of the user's session, so the function cannot know which user is calling (unless it reads something else) |
| Restore source into repo | **Requires owner decision** | — |

## 2. Tables and bucket without repo migrations

No migration in the repo creates these. Shapes below come **only from app/function code**
(columns that code reads or writes); real types, defaults, constraints, RLS, triggers and
indexes are **Unknown** without database access.

| Object | Status | Evidence from code / migrations |
| --- | --- | --- |
| `user_foundations` | Existence and schema **Unknown** (the app and 4 repo functions depend on it) | one row per `user_id` (`upsert … onConflict: 'user_id'`); columns used include `age, sex, height_cm, weight_kg, target_weight_kg, waist_cm, chest_cm, hips_cm, arm_cm, thigh_cm, neck_cm, training_level, primary_goal, body_type, completion_percent, is_completed, pain_notes` + jsonb-style sections; untracked migration `202611130001` **alters** it (measurement columns) |
| `meal_scans` | schema **Unknown** | app inserts, selects by `user_id`, orders by `created_at`, deletes by `id` |
| `training_plans` | schema **Unknown** | `id, user_id, goal, experience_level, cycle_start, cycle_end, cycle_weeks, status (active/archived), cycle_summary, strategy_summary, muscle_priorities, created_at`; FK target of `workout_sessions.plan_id` (`202608240001`) |
| `training_days` | schema **Unknown** | `id, plan_id, day_number, title, focus, session_strategy, strategy_reason`; FK target of `workout_sessions.training_day_id` |
| `training_exercises` | schema **Unknown** | `id, exercise_id, exercise_name, sets, reps, suggested_weight, weight_unit, rest_seconds, exercise_order, video_url, primary_muscles, secondary_muscles, selection_reason, order_reason, intended_adaptation, exercise_effect`; FK to legacy `exercises` dropped by untracked `202611150001`; FK target of `workout_exercise_performances` |
| `coach_daily_history` | schema **Unknown** | upsert on `(user_id, day)`; `wrap_up_status, wrap_up_note, updated_at` |
| `daily_coach_priorities` | schema **Unknown**; found in deployed `todays-coach` (§6d) | upsert on `(user_id, priority_date)`; `priority`, `morning_brief`; not used by the app |
| `workout_sessions` | schema **Verified (repo)** | created in `202608240001` with owner-only RLS policy and index `(user_id, scheduled_at desc)`; whether that migration was applied: **Unknown** |
| `meal-images` bucket | **Unknown** (exists? public?) | anon check says "Bucket not found" (true for missing **or** private buckets); app uses `getPublicUrl`, i.e. **assumes a public bucket** |

**Verified consequence:** `202608240001` references `training_plans`, `training_days` and
`training_exercises`, which no repo migration creates — **a fresh database cannot be built
from the repo**.

**Risk (Requires owner decision):** if `meal-images` is public, meal photos (including teens')
are readable by anyone with the URL.

## 3. Writers of `workout_sessions`

| Finding | Status | Evidence |
| --- | --- | --- |
| App code writes it (now) | **Missing** | 11 Dart files read it; none insert/upsert/update |
| App or function code ever wrote it (any commit) | **Missing** | every revision on all refs checked for `from('workout_sessions' / 'workout_exercise_performances')` followed by insert/upsert/update/delete: 0 |
| Repo edge functions write it | **Missing** | no mention in `supabase/functions/` |
| Repo migrations insert via trigger/function | **Missing** | only the table, policy, index; `202609150002` lists it as a source name |
| Deployed DB triggers, deployed `todays-coach`, dashboard edits, external integrations | **Unknown** | needs DB access (§7) and function source |
| Owner-only RLS allows the app to write it once built | **Verified (repo)** | policy `for all using (auth.uid() = user_id) with check (…)` |

## 4. Gemini key

| Finding | Status | Evidence (value never displayed) |
| --- | --- | --- |
| Value is a Google API key | **Not verified — likely not** | 27 chars, only `A–Z 0–9 _`; real Google API keys are 39 chars starting with `AIza`. It may be a placeholder or a non-Google token |
| Used anywhere | **Missing** | only `lib/config/gemini_config.dart` defines it; nothing imports it |
| In git history | **Verified** | added in `6550f25`; unchanged since; working tree value identical (the uncommitted diff is only the final newline) |
| Pushed | **Verified** | `6550f25` is on `origin/main` (GitHub) |
| Repo visibility (public/private) | **Unknown** | not queried, to avoid sending repo details to an outside service; owner can check on GitHub |
| Rotate / remove | **Decided** after this audit: treat as potentially exposed until verified ([ADR 0018](decisions/0018-gemini-credential-remediation.md)); verification still open | plan below |

### Remediation plan (not executed)

1. Owner checks the value in Google AI Studio / Cloud Console: is it a real, active key?
2. If real: **revoke/rotate first** at the provider (history can't be trusted once pushed),
   then review usage logs for unexpected calls.
3. Remove `gemini_config.dart` (unused) in a normal commit; if Gemini is needed later, call it
   only from an edge function with the key in Supabase secrets
   ([ADR 0007](decisions/0007-provider-secrets-server-side.md)).
4. History rewrite (e.g. `git filter-repo`) only if the repo is public or shared and the owner
   wants it; it requires a force-push and coordination. Not needed after a revocation.
5. If not a real key: remove the unused file and close the item.

## 5. The 89 uncommitted changes (not modified)

Breakdown: 51 unstaged-modified, 5 staged+unstaged (`MM`), 3 staged-modified, 1 staged-added,
1 staged-added+modified, 1 staged-deleted, 1 unstaged-deleted, 26 untracked.

| Group | Status | Notes / risk |
| --- | --- | --- |
| Visual identity (staged): `muscle_up_ui.dart`, `app_theme.dart`, screens, `muscle_up_visual_system_test.dart` | **Verified** coherent | `desktop_readable.dart` staged-deleted but re-created untracked → **owner decision** which state is intended |
| Release identity: Android/iOS `io.muscleup.app`, `MainActivity` moved, Windows `MuscleUp`, web manifest, MSIX config, `four_platform_release_contract_test.dart` † | **Verified** | Windows still in contract test although v1 is iOS/Android/Web |
| `generate-training-strategy/index.ts`: −2849/+112 | **Verified, important** | **HEAD contains Dart code** (a copy of a Flutter screen) in this TypeScript file; the working tree is the first valid TS version. Deployed version: **Unknown** |
| `my_foundation_screen.dart` (−873/+594), `intelligent_coach_screen.dart`, `dashboard_screen.dart`, `measurement_completion_service.dart` †, migration `202611130001` † | **Verified** | implements skippable measurements (7 days) |
| `my_why_section.dart` (+412), `my_why_service.dart`, voice tests | **Verified** | My Why voice work |
| `todays_coach_screen.dart` (+208), `proactive_coach_*` †, migration `202609230001` † | **Verified** | proactive coach |
| `training_plan_screen.dart`, two tests, migrations `202611130002` †, `202611150001` † | **Verified** | keeps unmatched plan rows |
| `ai_service.dart` | **Verified risk** | sends the anon key as Bearer to `analyze-meal`; HEAD does the same, so this is **not** introduced by the uncommitted change (corrected in §6e) |
| `pubspec.yaml` / `.lock` | **Verified** | adds `camera`, `camera_windows`, `file_selector`, `media_kit_video`, `media_kit_libs_windows_video`, `msix`; removes `media_kit_libs_windows_audio` |
| Newline-only changes | **Verified** | `gemini_config.dart`, `supabase_config.dart`, `exercise_library_item.dart`, `meal_analysis_result.dart`, `user_profile.dart`, `exercise_video_service.dart`, three `widgets/coach/*` files |
| Untracked secret scan (Google key, `sk-…`, `service_role`, JWT, private-key headers) | **Verified clean** | 0 matches (counts only) |
| `.nuget/` (packages, cache), `devtools_options.yaml` | **Verified** | tooling output; `.nuget/` probably belongs in `.gitignore` → owner decision |
| LF→CRLF warnings on many files | **Verified** | line-ending normalization noise; consider `.gitattributes` → owner decision |
| Commit plan for these changes | **Requires owner decision** | not started |

## 6. Orphan screens and dead repair code

| Item | Status | Evidence |
| --- | --- | --- |
| `JourneyScreen` unreachable from UI | **Verified** | was opened from the dashboard in `9c4d2c4` and `aefaa58`; entry removed in `3e9ac4c` (gold redesign). Still reachable in debug with `--dart-define=ENABLE_JOURNEY_V2=true` + server grant (`journey_access_service.dart`). Covered by `journey_screen_test.dart` |
| Journey removal intentional? | **Unknown** → **Requires owner decision** | no comment or test explains it |
| `WearableDebugScreen` ("Apple Health Test") unreachable | **Verified, intentional** | entry removed in `3e9ac4c`; `wearables_hub_ui_test.dart` asserts dashboard does **not** contain it |
| Keep or delete `WearableDebugScreen` | **Requires owner decision** | debug tool for v2 wearables |
| Repair path in `training_plan_screen.dart` dead (working tree) | **Verified** | `rejectedExerciseCount` never incremented, `anatomyRepairTargets` never filled → `_catalogRepairRequired` always false → banner, `_repairTrainingPlanCatalog`, `_replaceUnavailableAnatomyExercises` unreachable |
| `TrainingAnatomyRepairService` | **Verified** in use by 2 tests | scoring is a candidate for workout-logging safe alternatives (without anatomy filter) |
| Remove vs repurpose | **Requires owner decision** | — |

## 6a. Owner-performed Step 1: deployed Edge Functions (dashboard, read-only)

Owner listed the Edge Functions in the dashboard (no function invoked, changed, deployed or
deleted; no credentials shared). Deployment dates, versions and JWT settings were **not visible**
in the captured view → **Unknown** until Step 2.

| Function | Deployed | In repo | Source in git history | App callers (current tree) | Status |
| --- | --- | --- | --- | --- | --- |
| analyze-meal | yes | **no** | no | `ai_service.dart` (sends anon key as Bearer) | **Missing source**; auth risk |
| dynamic-processor | yes | **no** | no | none | **Unknown** purpose |
| exercise-video | yes | yes | yes | `exercise_video_service.dart` | deployed vs repo: **Unknown** |
| generate-future-self | yes | yes | yes | `future_self_image_service.dart` | deployed vs repo: **Unknown**; feature is outside v1 |
| generate-training-plan | yes | yes | yes | `training_plan_screen.dart` | deployed vs repo: **Unknown** |
| generate-training-strategy | yes | yes (HEAD = Dart code; working tree = TS) | yes | `training_plan_screen.dart` | deployed version **Unknown** |
| grocery-search | yes | yes | yes | `serper_grocery_search_provider.dart` | deployed vs repo: **Unknown**; feature is outside v1 |
| my-why-recovery-key | yes | yes | yes | `my_why_recovery_key_service.dart` | **priority review** |
| nutrition-engine | yes | yes | yes | `nutrition_engine_service.dart` | deployed vs repo: **Unknown** |
| rapid-worker | yes | **no** | no | none | **Unknown** purpose |
| resolve-food-image | yes | yes | yes | food/ingredient image services | deployed vs repo: **Unknown** |
| super-worker | yes | **no** | no | none | **Unknown** purpose |
| test | yes | **no** | no | none | **Unknown**; possible production exposure |
| test-gemini | yes | **no** | no | none | **Unknown**; Gemini is not used by the app — implementation, credential use and auth unverified |
| test-spoonacular-food-images | yes | yes | yes | `SpoonacularFoodImageTestService` exists but **nothing calls it** | external API cost/exposure risk |
| test2 | yes | **no** | no | none | **Unknown**; possible production exposure |
| todays-coach | yes | **no** | no | `todays_coach_screen.dart` | **Missing source** |

Summary: **17 deployed, 9 in the repo; 8 deployed-only, with no source in any commit**
(`analyze-meal`, `dynamic-processor`, `rapid-worker`, `super-worker`, `test`, `test-gemini`,
`test2`, `todays-coach`). **No repo function is missing from production.**

Repo-version observations (deployed code not yet compared):
- `generate-future-self` and `grocery-search` check the caller with `auth.getUser` but contain
  **no age, consent, feature-flag or `internal_feature_access` checks**. Any signed-in user
  could call them directly, bypassing the v1 restrictions (ADR 0012, ADR 0009). In
  `generate-future-self`, `age` is only prompt context. **Verified (repo); deployed: Unknown.**
- `my-why-recovery-key` authenticates the user, scopes all reads and writes to that user's
  `user_id`, and wraps the user's My Why key with a server secret (`MY_WHY_RECOVERY_KEK_BASE64`)
  using AES-GCM with the user ID as associated data. Consequence: whoever holds that server
  secret plus database access can recover users' My Why keys. That fits the limits already
  stated in `my_why_v1_privacy.md`, but it is a high-value secret. **Verified (repo); deployed: Unknown.**
- The `test*`, `dynamic-processor`, `rapid-worker` and `super-worker` functions are not
  referenced anywhere in the app, tests, tools or git history.

Requirements recorded (owner):
- Never assume a deployed function is secure, functional, used or correctly authenticated just
  because it is listed.
- Compare all 17 deployed sources against the repo and history; record deployment metadata and
  JWT settings when available.
- Review `test`, `test2`, `test-gemini` and `test-spoonacular-food-images` for production
  exposure, unnecessary permissions and external API cost.
- Confirm `generate-future-self` and `grocery-search` cannot bypass Canada v1 restrictions.
- Treat `my-why-recovery-key` as the priority security review.
- Any removal, disabling or JWT change requires separate explicit owner approval.

## 6b. Owner-performed Step 2: JWT settings (dashboard Settings pages, read-only)

| Function | "Verify JWT with legacy secret" | Other evidence |
| --- | --- | --- |
| my-why-recovery-key | ON | 0 invocations and 0 errors since last deployment |
| todays-coach | ON | — |
| analyze-meal | ON | — |
| generate-training-strategy | ON | — |
| test-gemini | ON | — |
| test | ON | — |
| test2 | ON | — |
| dynamic-processor | ON | — |
| rapid-worker | ON | — |
| super-worker | ON | — |

Not yet checked: exercise-video, generate-future-self, generate-training-plan, grocery-search,
nutrition-engine, resolve-food-image, test-spoonacular-food-images. Created/last-deployed dates,
versions and deployment counts were not visible → **Unknown**.

**Key finding (Verified, from dashboard text):** the dashboard states the **anon key satisfies
legacy JWT verification**. The anon key is public by design: it ships inside the app
(`lib/config/supabase_config.dart`). So "Verify JWT ON" only stops requests with **no** key
(which matches our earlier 401 probe). It does **not** prove user identity or authorization.
Anyone who extracts the anon key from the app could reach these functions' code.

Consequences:
- **No function is classified as secure** on the strength of this setting.
- Security depends on each function's own code: whether it calls `auth.getUser` on the caller's
  token, rejects anon-only callers, checks ownership, consent, age and feature flags, and limits
  paid external calls.
- Highest risk until the code is reviewed: functions with **no repo source** that may call paid
  APIs or touch user data (`test-gemini`, `test`, `test2`, `dynamic-processor`, `rapid-worker`,
  `super-worker`, `todays-coach`, `analyze-meal`).
- `analyze-meal` is called by the client (HEAD and working tree) with the anon key as Bearer, so it either
  doesn't identify the user or its user lookup fails — to verify in its source.
- The dashboard recommends turning legacy JWT verification off only once proper JWT validation
  exists inside the function code. **No setting was changed** (owner instruction); any change
  needs separate approval.

## 6c. Step 3: deployed `my-why-recovery-key` review

Audit copy (owner-made from the dashboard, kept **separate** from production source):
`audit/deployed_functions/2026-11-26/my-why-recovery-key/index.ts` (5,436 bytes, CRLF line
endings, untracked). Secret-pattern scan of the copy: 0 hits.

**Comparison: Verified identical.** With Windows line endings removed, the deployed file and
`supabase/functions/my-why-recovery-key/index.ts` are byte-for-byte the same (119 lines each).
The repo file has no uncommitted changes, so the deployed function equals what is committed.

### Security review (deployed = repo code)

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | `auth.getUser()` with the caller's `Authorization` header; no user → 401. An **anon-key-only** caller has no user, so it is rejected — the legacy-JWT gap (§6b) does **not** open this function | **Verified** |
| Authorization | Every read, insert and delete uses the `user_id` from the verified token, never from the request body; table `my_why_key_envelopes` has `user_id` as primary key, owner-only read policy, RLS on | **Verified** |
| **Key returned before the operation is checked** | Line order: read envelope → handle `delete_envelope` → **`if (existing) return key`** → only then validate `operation`. So once an envelope exists, **any** POST with a valid session returns the raw My Why key, even with a missing or unsupported `operation` (and `register_legacy_key` silently returns the existing key instead of the supplied one) | **Verified** (owner's question: yes) |
| Session = key | No re-authentication or step-up: anyone holding a valid session token (stolen token, XSS on web, unlocked device) can fetch the decryption key and decrypt My Why data. Encryption strength therefore reduces to session security | **Verified risk** |
| Destructive operation | `delete_envelope` deletes the recovery envelope with only a valid session; if the device key is also lost, the journal becomes unrecoverable. Client calls it only from `MyWhyRecoveryKeyService.delete` | **Verified risk** |
| Silent new key | `recover_or_create` with no envelope creates a **new random key**; data encrypted with an older, lost key stays unreadable. Client must handle this explicitly | **Verified** (behavior); client handling **Unknown** |
| Encryption | AES-GCM, 256-bit KEK from `MY_WHY_RECOVERY_KEK_BASE64` (must decode to 32 bytes), random 12-byte nonce, 128-bit tag, user ID as associated data (stops envelope swapping between users) | **Verified** |
| Key management | One server KEK for all users; `wrapping_version` stored but only v1 handled; **no rotation path**; KEK + database access recovers every user's key (consistent with `my_why_v1_privacy.md` limits) | **Verified risk** |
| Input validation | `legacy_key_base64` length checked (32 bytes); invalid base64 makes `atob` throw → generic **500** instead of 400; no body-size limit; `operation` not type-checked | **Verified** (minor) |
| Rate limiting | None in the function; no per-user or per-IP limit on key retrieval | **Verified missing** |
| Race handling | Duplicate insert (`23505`) re-reads the winner's envelope | **Verified** |
| Logging | Logs only the error message, never the key | **Verified** |
| CORS | `*` | **Verified** (acceptable with bearer auth; review for web) |
| Usage | Owner saw 0 invocations and 0 errors since last deployment | **Verified** (dashboard); reason **Unknown** |

### Recommendations (not applied; need owner approval)

1. Validate `operation` **first**; return the key only for `recover_or_create`; reject unknown
   operations with 400; for `register_legacy_key` with an existing envelope, report a conflict
   rather than returning a different key.
2. Require a recent sign-in (re-authentication) for key retrieval and for `delete_envelope`;
   consider a confirmation step for deletion.
3. Add per-user rate limiting and audit logging of key retrievals (without key material).
4. Plan KEK rotation using `wrapping_version`; keep the KEK only in Supabase Secrets.
5. Return 400 for malformed base64; cap the request body size.
6. Include this function in the professional security and privacy review before launch.

## 6d. Step 4: deployed `todays-coach` review

Audit copy (owner-made from the dashboard, kept separate):
`audit/deployed_functions/2026-11-26/todays-coach/index.ts`: 73,872 bytes, 2,786 lines, CRLF.

- **Completeness: Verified.** The file parses as valid TypeScript (Node type-stripping parse
  check, no execution) and ends with the complete `Deno.serve` handler; all helper functions it
  calls are defined in the file. It is a single file.
- **Hardcoded secrets: none found.** 0 matches for key/token patterns and no long random strings.
  Secrets are read from `Deno.env` only: `OPENAI_API_KEY`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`,
  `SUPABASE_SERVICE_ROLE_KEY`.
- **No repo version exists** to compare with (never committed).

### Structure

Actions: `generate_morning_brief`, `generate_priority` and (default) Q&A `answer_question`.
Q&A pipeline: regex prompt-injection gate → regex hard-block list → OpenAI moderation
(`omni-moderation-latest`) → deterministic fitness-intent allow **or** an LLM domain classifier
(deny by default) → answer (`gpt-5-mini`, `store: false`, max 500 tokens) → LLM output guard →
fixed fallback text on violation.

### Findings

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | Requires `Authorization: Bearer <token>`; validates it with `auth.getUser(token)`; no user → 401. **An anon-key-only caller is rejected**, so the legacy-JWT gap (§6b) is closed here | **Verified** |
| Data ownership | `user_id` comes only from the verified token ("Never trust user_id from the request body"); a client-sent `foundation` is ignored; all reads and writes are filtered by that `user_id` | **Verified** |
| Foundation gate | Missing or incomplete Foundation → 409 | **Verified** |
| Database operations | Service-role reads `user_foundations` (allow-listed columns) and `coach_daily_history` (`day, wrap_up_status, wrap_up_note`, last 3 days); reads and **upserts `daily_coach_priorities`** on `(user_id, priority_date)` | **Verified**. `daily_coach_priorities` is created by **no repo migration** and not used by the app → add to the schema inventory (§2) |
| **Cache bypass → cost abuse** | The cache key uses the **client-supplied** `dailyContext.localDate` (any `YYYY-MM-DD` is accepted). Changing the date gives a cache miss → a new OpenAI call **and** a new stored row each time | **Verified risk** |
| **No rate limiting** | No per-user, per-IP or daily limit on any action. Each Q&A costs up to **4 OpenAI calls** (moderation, classifier if not deterministic, answer, output guard). No spending cap in code | **Verified risk** |
| **Unbounded client context** | `question` is capped at 1,500 characters, but `dailyContext` values (`trainingPlan`, `nutritionPlan`, `progress`, `priority`, …) are passed through **without size or type limits** into every prompt → token-cost amplification and prompt-injection surface | **Verified risk** |
| **Prompt injection (brief/priority)** | Morning brief and priority prompts call client-supplied `dailyContext` "trusted" and run **without** the injection regex, moderation or output guard. Impact is limited to the caller's own account, but injected text is **cached in the database** and shown back | **Verified risk** |
| Prompt injection (Q&A) | Several layers: English and Persian regex patterns, an explicit rule that user, Foundation and context data are untrusted, classifier deny-by-default, output guard. The regex lists are bypassable by paraphrase; the LLM layers carry the real weight | **Verified** (defense in depth; not proof) |
| Fail-closed behavior | Moderation API failure → treated as flagged (blocked); classifier failure → deny; output-guard failure → fallback text | **Verified** |
| **Teen safety** | `age` is sent to the model, but **no instruction adapts to minors**. The output guard explicitly **allows "calorie" guidance**. Nothing blocks calorie deficits, weight-loss or supplement advice for under-18 users, contrary to ADR 0013 and ADR 0009 | **Verified gap** |
| Body-image and eating disorders | Moderation catches self-harm categories (returns a referral message); there is no specific handling for disordered-eating or body-image signals | **Verified gap** |
| Pain management | Urgent-symptom rule (chest pain, breathing trouble, fainting, severe pain → stop and seek medical help); no diagnosis or medication. Not linked to the decided pain model (10 regions, Mild/Moderate/Severe, exclusions) because workout logging does not exist yet | **Verified** (partial) |
| Medical boundary | No diagnosis, medication or treatment plans; checked again by the output guard (`medical_overreach`) | **Verified** |
| Privacy (to the AI provider) | Sends age, sex, height, weight, target weight, injuries, pain notes, measurements, allergies and lifestyle answers to OpenAI for every brief, priority and answer; `store: false` is set. Not minimized per request type (ADR 0021 requires minimization) | **Verified risk** |
| Privacy (logs) | On failures it logs **full OpenAI response payloads** and raw model text (can include personal coaching content); cache hit/miss logs include `userId` | **Verified risk** |
| Input validation | JSON body required; `action` and `question` type-checked; unknown `action` falls through to Q&A (needs a question). No body-size limit | **Verified** (partial) |
| Output parsing | Brief/priority use JSON schemas with length caps (420/280) plus "tolerant" fallbacks that accept plain text 15–420 / 8–280 characters; Q&A answers have no length cap beyond 500 tokens | **Verified** |
| Errors to client | Generic messages; internal errors are not leaked | **Verified** |
| CORS | `*` | **Verified** (acceptable with bearer auth) |
| AI provider | OpenAI only (`omni-moderation-latest`, `gpt-5-mini`) — consistent with ADR 0021 for this function | **Verified** |
| Client fallback | App keeps its local rule-based priority and brief when the call fails (`todays_coach_screen.dart`) | **Verified** (from §AI_COACH) |

### Proposed fixes (not applied; need owner approval)

1. **Cost controls:** per-user daily quotas per action; reject or clamp `localDate` to the
   server date ±1 day for the user's time zone; Premium/free entitlement checks (ADR 0010, 0021).
2. **Bound inputs:** schema-validate `dailyContext` (types, max lengths, max total size);
   cap the request body.
3. **Teen safety:** load age and consent server-side; add minor-specific instructions (no
   deficits, calorie budgets, weight-loss or supplement advice; growth- and recovery-focused
   wording) and enforce them in the output guard; add disordered-eating and body-image handling.
4. **Same gates everywhere:** run moderation and output validation on brief and priority too;
   treat `dailyContext` and `wrap_up_note` as untrusted in those prompts.
5. **Data minimization:** send only the fields each action needs; drop measurements and body
   data unless required.
6. **Logging:** never log full model payloads or raw outputs; log request IDs, status codes and
   token usage only.
7. **Schema:** add `daily_coach_priorities` (with RLS and a retention rule) to a baseline migration.
8. **Pain model:** once workout logging exists, feed decided pain state (regions, severity,
   exclusions) from the server instead of free-text context.
9. **Repository:** commit this function's reviewed source (after fixes) so it can be tested and
   redeployed from the repo.

## 6e. Step 5: deployed `analyze-meal` review

Audit copy: `audit/deployed_functions/2026-11-26/analyze-meal/index.ts` (14,064 bytes, 645
lines, CRLF).

- **Completeness: Verified.** Parses as valid TypeScript (type-stripping parse check, no
  execution); a single file whose `Deno.serve` handler and all helpers are defined.
- **Hardcoded secrets: none found** (independent scan: 0 key/token matches, no long random
  strings). Only `OPENAI_API_KEY` is read, from `Deno.env`.
- **No repo version** exists to compare with.

Labels below: **Confirmed** = read directly in the deployed code or app code. **Unverified** =
plausible from the code but not tested (per the no-invocation rule) or depends on outside behavior.

| Topic | Finding | Label |
| --- | --- | --- |
| **No authentication in code** | The function never reads the caller's token, never calls `auth.getUser`, has no user ID, and touches no database or storage. The only protection is the gateway's legacy JWT check | **Confirmed** |
| **Anon key is enough** | The dashboard says the public anon key satisfies legacy JWT (§6b), and the anon key ships in the app. Anyone who extracts it could call this function and spend OpenAI credit | **Confirmed** by code + dashboard text; not exercised (no production calls) |
| **App also sends the anon key** | Both **HEAD and the working tree** of `lib/services/ai_service.dart` send `Authorization: Bearer <anon key>` (not the user's session). Correction: earlier notes said this was new in the working tree — it is not | **Confirmed** |
| **No rate limits, quotas or spending controls** | None in code; no entitlement or age check | **Confirmed** |
| **Retry amplification** | Up to 3 attempts in the function (2 s and 4 s back-off), retrying on 408/409/429/5xx **and on any exception**, including a model refusal or a JSON-parse/validation failure. The app also retries up to 3 times (60 s timeout each) → **up to 9 paid vision calls per scan** | **Confirmed** (code); real cost **Unverified** |
| No upstream timeout | `fetch` to OpenAI has no `AbortController` timeout; a hanging call waits for the platform limit while the app's 60 s timeout may trigger another app-side retry | **Confirmed** (code) |
| **Image validation** | Only checks `image_base64` is a non-empty string and `mime_type` starts with `image/` (so `image/svg+xml` or any `image/*` passes). **No base64 validation, no size limit, no dimension limit, no magic-byte check** | **Confirmed** |
| Image metadata | The function forwards the image unchanged; **no EXIF/GPS stripping**. The app re-encodes with `imageQuality: 85` (`calorie_scanner_screen.dart`); whether that removes metadata is platform-dependent | **Confirmed** (no stripping in function); app-side metadata removal **Unverified** |
| Model | `gpt-4o-mini` hard-coded (not backend-configurable; ADR 0021 sets `gpt-5-mini` as the default and requires configurability) | **Confirmed** |
| **No `store: false`** | The Responses API request omits `store: false` (unlike `todays-coach`). OpenAI's documentation states Responses API outputs are stored by default unless `store: false` is set — check current OpenAI retention terms | Omission **Confirmed**; provider-side storage **Unverified** |
| Image moderation | No moderation step; any image (including inappropriate or non-food images, or images of people) is sent to OpenAI. "Not a meal" handling relies on the prompt only | **Confirmed** |
| Image-based prompt injection | Text inside an image could steer the model. The strict JSON schema limits impact, but `meal_name` and `detected_foods` are **unbounded free text** shown in the app | **Confirmed** (no length caps); exploitability **Unverified** |
| Output validation | Schema-enforced types; non-negative numbers; confidence clamped 0–1. **No plausibility caps** (e.g. 100,000 calories accepted), no max string length, no array-length cap | **Confirmed** |
| Estimation accuracy | Prompt asks for conservative estimates of visible food; the app displays model numbers; accuracy is not measured anywhere | **Confirmed** (no evaluation); real accuracy **Unverified** |
| **Teen safety** | The function cannot know the user's age (no auth), so it returns calorie numbers to anyone. ADR 0013 makes Calorie Magnifier adults-only; there is no server-side enforcement | **Confirmed** |
| Errors to client | Returns raw OpenAI error messages for non-mapped errors, the raw exception message on unhandled errors, and configuration details ("OPENAI_API_KEY not found", "The OpenAI API key is invalid", "check API billing") | **Confirmed** |
| Logs | Logs attempt numbers, OpenAI error messages and refusal text; does **not** log the image | **Confirmed** |
| CORS | `*` | **Confirmed** |
| Storage | The function stores nothing. Photo storage happens in the app: `meal_service.dart` uploads to `meal-images` at `uploads/<user id>/<file>` (per-user path, `upsert: false`) and then uses **`getPublicUrl`**, which conflicts with ADR 0017 (private bucket, 5-minute signed URLs, paths only in the DB) | **Confirmed** (code); bucket's real visibility still **Unverified** (§2) |

### Proposed fixes (not applied; need owner approval)

1. **Authenticate inside the function:** require a user session token, call `auth.getUser`,
   reject anon-only callers; the app must send the user's session (fix both HEAD and working
   tree of `ai_service.dart`, e.g. via `functions.invoke`).
2. **Enforce age and entitlement server-side:** adults only (ADR 0013), consent state
   (ADR 0009), Premium/free limits (ADR 0010).
3. **Cost controls:** per-user daily quota, a request-size cap, and an upstream timeout. Retry only
   transient network/5xx/429 errors, at most once, never on refusals or validation errors; remove the
   app-side retry or make the two coordinated.
4. **Validate images:** allow-list `image/jpeg`, `image/png`, `image/webp`; verify base64 and magic
   bytes; cap bytes and dimensions; strip metadata before upload/analysis (ADR 0017).
5. **Privacy:** set `store: false`; minimize what is sent; review OpenAI retention (ADR 0021).
6. **Moderate images** before analysis; reject non-food or people images with a neutral message.
7. **Output limits:** cap `meal_name` and food-name lengths, array size and plausible macro ranges;
   label results as estimates, not measurements (ADR 0013).
8. **Error hygiene:** return generic messages to clients; keep provider details in logs only.
9. **Model:** make the model configurable on the backend (ADR 0021).
10. **Storage:** move to the ADR 0017 design (private bucket, signed URLs, DB stores paths only);
    keep photo logging disabled until verified.
11. **Repository:** commit the reviewed, fixed source so it can be tested and redeployed from git.

## 6g. Step 6: deployed `generate-training-strategy` review

Audit copy: `audit/deployed_functions/2026-11-26/generate-training-strategy/index.ts`
(5,712 bytes, 117 lines, CRLF). Parses as valid TypeScript; secret scan 0 hits; reads only
`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` from `Deno.env`.

### Comparison

| Version | Result | Status |
| --- | --- | --- |
| Deployed vs **working tree** (`supabase/functions/generate-training-strategy/index.ts`, uncommitted) | **Identical** apart from line endings (117 lines each) | **Verified** |
| Deployed vs **HEAD** | Completely different: HEAD holds 2,853 lines of **Dart/Flutter code** (`import 'package:flutter/material.dart'`) | **Verified** |

Consequence: production runs code that exists **only in your uncommitted working tree**. If the
working tree were lost or reset, git could not restore the deployed function (R18). Committing
it is the single most important repository action for this function (owner decision; not done).

### Purpose and dependencies

Deterministic "Stage 1" of plan generation (no AI): reads the user's `user_foundations` row,
picks 2–6 day templates (≤ 3 days: Full Body A/B/C; 4–6: Upper A, Lower A, Upper B, Lower B,
Full Body, Conditioning), and upserts `training_strategy_drafts` (`status: ready`, 4-week cycle).
`generate-training-plan` (Stage 2, OpenAI) then consumes the draft when called with
`use_saved_strategy: true`. Called by `training_plan_screen.dart` before plan generation.

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | `auth.getUser()` with the caller's `Authorization` header; no valid user → 401. An anon-key-only Bearer has no user → rejected | **Verified** (code) |
| Authorization / ownership | `user_id` comes from the verified token; reads and writes are filtered/keyed by it; service-role client only after auth | **Verified** (code) |
| Database | Reads `user_foundations` with `select("*")` (more data than needed); upserts `training_strategy_drafts` on `user_id`. The drafts migration (`202611130002`, untracked) has owner-read RLS and no client write policy. Whether it is applied in production: **Unknown** | **Verified** (repo) / **Unknown** (prod) |
| AI cost | None — no external API calls | **Verified** |
| Rate limiting | None. Each call is one read + one upsert (cheap), but unlimited | **Verified** (low risk) |
| **Personalization** | Uses only `training_days_per_week` and `primary_goal` text. **Ignores** training level, age, equipment, location, session duration, injuries, pain notes, restrictions and exercises to avoid. Muscle priorities are hard-coded for everyone | **Verified gap** |
| **Training-day mismatch** | Foundation saves `Never` → 0, `1–2` → 2, `3–4` → 4, `5–6` → 6, `Every Day` → 7 (`my_foundation_screen.dart`). Strategy clamps to **2–6**; `generate-training-plan` clamps to **1–6**. For `0`, the strategy writes **2** day templates while the plan prompt demands **exactly 1** day *and* "use exactly the supplied day strategies" | **Verified bug** |
| **Recovery rules** | `Every Day` (7) becomes **6 training days** with no rest-day or recovery check; beginners and teens can receive a 6-day Upper/Lower split plus Conditioning | **Verified gap** |
| **Teen safety** | No age awareness at all (same templates and volume for a 13-year-old and an adult) | **Verified gap** |
| Injury restrictions | Not considered at Stage 1; left entirely to the Stage 2 AI prompt | **Verified gap** |
| Measurements | "Circumference measurements are optional progress metadata, never a gate" — consistent with the approved 7-day measurement rule | **Verified** |
| Input validation | No request body is read | **Verified** |
| Errors and logs | Generic client messages; logs database error messages and the raw caught error object (low risk; no user content expected) | **Verified** (minor) |
| CORS / cache headers | `*`; no `no-store` | **Verified** (minor) |
| Free / Premium | Not enforced; the base personalized plan is free (ADR 0010). Correct as is | **Verified** |
| JWT gateway setting | ON ("legacy secret", §6b) — not sufficient alone, but the function does its own auth | **Verified** |
| Required for Canada v1 | **Yes** — the personal training plan is in the MVP (ADR 0012) | — |

### Does `generate-training-plan` enforce what Stage 1 misses?

Reviewed the **repo** version (`supabase/functions/generate-training-plan/index.ts`, no
uncommitted changes, last commit `dffe0c0`). The **deployed** version has **not** been compared
(**Unknown**) — needs its own copy later.

| Rule | In `generate-training-plan` (repo) | Status |
| --- | --- | --- |
| Authentication | `auth.getUser()` with caller header; anon-only rejected | **Verified** |
| Injuries, pain, restrictions, exercises to avoid | Sent to the model as `trusted_foundation`; **prompt only** ("Respect … injuries, restrictions, and exercises to avoid"; "If pain/restriction data exists, select conservatively"). **No server-side check** that returned exercises avoid `exercises_to_avoid` or painful movement patterns; the server validates only catalog IDs and muscle names | **Verified gap** (AI-enforced only) |
| Equipment / location / duration / level | Prompt only; not validated after generation | **Verified gap** |
| Age / teen rules | `age` is passed to the model; **no teen-specific instruction or validation**. `suggested_weight` schema allows up to **1500** | **Verified gap** |
| Recovery / rest days | No rule limiting days or volume by level, age or recovery; the day count is taken from the Foundation (max 6) | **Verified gap** |
| Day-count consistency | Clamp 1–6 vs Stage 1's 2–6 (see above) | **Verified bug** |
| Rate limiting / AI cost | `generate` returns the existing active plan instead of creating a new one (natural limit), but **`adjust` has no limit**: every call is a `gpt-5-mini` request with up to 5,200 output tokens | **Verified risk** |
| `store: false` | **Missing** in the Responses API request | **Verified** |
| Logging | Logs full OpenAI response bodies on failure (`JSON.stringify(data)`) | **Verified risk** |
| Data sent to AI | Full `trusted_foundation` (age, body data, injuries, pain notes, lifestyle) | **Verified** (minimization gap) |

### Proposed fixes (not implemented; need approval)

1. **Commit the deployed strategy source** so git matches production (owner action).
2. **One day-count rule** shared by both functions (e.g. 2–5 by default; map `Never` to 2, cap
   beginners and teens lower), and make Stage 2 take the day count from the saved strategy.
3. **Deterministic personalization in Stage 1:** training level (beginners: full-body, ≤ 3–4 days),
   age band (teen volume/day caps, no max-effort framing), session duration, equipment/location,
   and at least one rest day between hard sessions.
4. **Server-side post-validation in Stage 2:** reject or replace exercises in
   `exercises_to_avoid`, conflicting with pain regions (once the expert-reviewed avoid list
   exists, LAUNCH_SCOPE L10), or needing unavailable equipment — reusing the planned
   `ExerciseAlternativeService` (ADR 0016).
5. **Teen rules in the plan prompt and validation:** cap `suggested_weight` (or omit for minors),
   technique-first progression, no maximal efforts.
6. **Cost controls:** per-user limits on `adjust` (and on `generate` with `use_saved_strategy`),
   `store: false`, and no full payloads in logs — reuse the local `_shared` utilities.
7. **Minimize** what is sent to the model (no measurements or exact age; age band only).
8. Add `no-store` headers and select only needed Foundation columns in Stage 1.

### Unverified dependencies

- Deployed `generate-training-plan` source (not copied yet).
- Production existence, columns and RLS of `training_strategy_drafts`, `training_plans`,
  `training_days`, `training_exercises`, `user_foundations` (read-only SQL, §7).
- JWT settings of `generate-training-plan` (not yet checked).

## 6h. Step 7: deployed `test-gemini` review

Audit copy: `audit/deployed_functions/2026-11-26/test-gemini/index.ts` (1,936 bytes, 89 lines).
**Complete** (single file, parses, full `Deno.serve` handler). Secret scan: 0 hits; the key is
read from the server secret `GEMINI_API_KEY` (value never seen or printed). Not in the repo or
git history.

**Purpose:** a connectivity test. Any request makes one call to Google
`gemini-2.5-flash:generateContent` with the fixed prompt "Reply with exactly: Gemini is
working!" and returns the model's reply.

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | **None in code.** The handler ignores the request entirely (any method, any body). Only the gateway's legacy JWT check applies, and the public anon key satisfies it (§6b) | **Confirmed** |
| Authorization | None; no user or role concept | **Confirmed** |
| Rate limits / quotas | None | **Confirmed** |
| AI cost | One Gemini call per request; tiny prompt, so cheap per call, but **unbounded**: anyone holding the anon key (it ships in the app) can trigger unlimited calls on the Gemini key's quota or billing | **Confirmed** (code); billing exposure **Unverified** |
| Timeouts | No timeout on the Google call | **Confirmed** |
| Error exposure | Returns Google's raw error body (`error: data`), the raw exception text, and "GEMINI_API_KEY not found" — reveals configuration and provider details | **Confirmed** |
| CORS | No CORS headers (browsers can't read it cross-origin; servers and curl can) | **Confirmed** |
| Privacy | Processes no user data | **Confirmed** (low risk) |
| App callers | None in the current tree, any commit, or the other reviewed function copies | **Confirmed** |
| JWT gateway setting | ON (§6b) | **Confirmed** (owner) |
| Invocation statistics | Not collected | **Unknown** |
| Needed for Canada v1 | **No.** ADR 0021 makes OpenAI the only AI provider; nothing in the app uses Gemini | **Confirmed** |

### Gemini dependency inventory

| Item | Where | Status |
| --- | --- | --- |
| `test-gemini` Edge Function | Deployed only | Uses server secret `GEMINI_API_KEY` |
| `GEMINI_API_KEY` Supabase secret | Production secrets | Exists implicitly (the function reads it); value, scope and whether the key is active: **Unknown** |
| `lib/config/gemini_config.dart` `apiKey` constant | Repo (since `6550f25`, pushed) | Unused; not Google-key format; treated as exposed until verified (ADR 0018). Whether it equals `GEMINI_API_KEY`: **Unknown** |
| Gemini API calls in app code | Current tree and all git history | **None** (`generativelanguage` / `x-goog-api-key` never appear) |
| Other deployed functions | `test` is reviewed in Step 8; `test2`, `dynamic-processor`, `rapid-worker`, `super-worker` remain unreviewed | `test` also reads `GEMINI_API_KEY`; the others may do so |

### Decommissioning and credential-revocation plan (NOT executed; each step needs approval)

1. **Finish discovery first:** Step 8 confirms `test` also reads `GEMINI_API_KEY`; review the four
   remaining functions (Steps 9–12) before changing the credential.
2. **Check usage (read-only):** in the dashboard, note both `test` and `test-gemini` invocation
   counts and recent logs; in Google AI Studio / Cloud Console, review the key's usage and billing.
3. **Keep the evidence:** the audit copy already preserves the deployed source.
4. **Disable both `test` and `test-gemini`** (owner approval): delete them, or first replace them
   with reviewed stubs returning 410 Gone if a softer step is preferred.
5. **Revoke the Gemini key** in Google (owner action) once no remaining function needs it;
   confirm it no longer works. If `gemini_config.dart` holds the same or another real key,
   revoke that too (ADR 0018).
6. **Remove the `GEMINI_API_KEY` secret** from Supabase Secrets after revocation.
7. **Remove `lib/config/gemini_config.dart`** in a normal commit (ADR 0018); enable GitHub
   secret scanning and push protection.
8. **Verify:** the function URL returns 404; no Supabase secret named `GEMINI_API_KEY`
   remains; the Google key reports revoked; app tests pass.

Rollback: redeploy from the audit copy (only needed if an unknown caller appears; none found).

## 6i. Step 8: deployed `test` review

Audit copy: `audit/deployed_functions/2026-11-26/test/index.ts` (1,973 bytes, 90 lines;
SHA-256 recorded locally during review). **Complete enough for static review**: one full
`Deno.serve` handler, one provider call, balanced braces and a complete response/error path.
Deno is not installed, so it was not type-checked or executed. No literal credential was
observed; the function reads the server secret `GEMINI_API_KEY`. The value was never seen,
printed or tested. Verify JWT was ON when the owner previously inspected it; invocation statistics
were not collected.

`test` is a near-duplicate of `test-gemini`. Both call
`gemini-2.5-flash:generateContent` with the fixed prompt "Reply with exactly: Gemini is working!".
The only functional differences found are the fallback text (`"No response"` versus
`"No response returned"`) and equivalent exception stringification; `test` also omits an explicit
success status, so the platform default is 200. Comments differ. None changes the security,
privacy or cost assessment.

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | **None in code.** The handler ignores method, body and caller. Verify JWT ON does not establish user identity because the public anon key satisfies the legacy gateway check (§6b) | **Confirmed** (code + owner-reported setting) |
| Authorization | None; no user, role or purpose check | **Confirmed** |
| Rate limits / spending protection | None; every accepted request can make a paid/quota-consuming provider call | **Confirmed** |
| AI dependency | Same Supabase secret `GEMINI_API_KEY`, Google endpoint, model and prompt as `test-gemini` | **Confirmed**; credential activity **not tested** |
| Timeouts | No `AbortController`, deadline or provider timeout | **Confirmed** |
| Error exposure | Returns Google's parsed error payload, provider HTTP status, missing-secret detail and raw exception text | **Confirmed** |
| CORS | No CORS headers; browser JavaScript normally cannot read it cross-origin, but this is not authentication and does not stop server/curl/app requests | **Confirmed** |
| Privacy | Sends only a fixed prompt and no user data | **Confirmed** (low direct privacy risk); request metadata/log retention **Unknown** |
| App/repo callers | No product-code references to either function, the Gemini endpoint, model or secret name; `git log -S` also found no product-code history | **Confirmed for available repo/history** |
| AI cost | Tiny prompt but unbounded request count across **two** callable functions; pricing, quota, billing and historical usage are unknown | Code exposure **Confirmed**; financial impact **Unverified** |
| Needed for Canada v1 | **No.** It is a provider connectivity test, has no app caller, and Canada v1 is OpenAI-only (ADR 0021) | **Confirmed** |

### Corrected Gemini dependency inventory

| Item | Where | Status |
| --- | --- | --- |
| `test` Edge Function | Deployed; audit copy recovered | Reads `GEMINI_API_KEY`; near-duplicate of `test-gemini` |
| `test-gemini` Edge Function | Deployed; audit copy recovered | Reads `GEMINI_API_KEY` |
| `GEMINI_API_KEY` Supabase secret | Production secrets | Referenced by at least two deployed functions; value, scope, activity and billing remain **Unknown** |
| `lib/config/gemini_config.dart` `apiKey` constant | Repo (since `6550f25`, pushed) | Unused; not Google-key format; still treated as exposed until owner verification (ADR 0018) |
| Gemini API calls in app code | Current tree and available git history | None found |
| Other unreviewed deployed functions | `test2`, `dynamic-processor`, `rapid-worker`, `super-worker` | May also use Gemini; audit must finish before credential removal |

This corrects Step 7: `test-gemini` is **not** the sole confirmed deployed Gemini API caller.
At least `test` and `test-gemini` call Gemini and appear to share the same named Supabase secret.
Whether the credential currently works was deliberately not verified.

### Revised Gemini decommissioning and credential-revocation plan (NOT executed)

1. Finish discovery: review `test2`, `dynamic-processor`, `rapid-worker` and `super-worker` for
   `GEMINI_API_KEY`, Google AI endpoints and callers.
2. Collect read-only invocation/log metadata for both confirmed functions; separately review
   Google-side usage, restrictions, quota and billing without revealing the key.
3. Preserve both audit copies and record hashes; do not treat them as production source control.
4. With explicit owner approval, disable **both** `test` and `test-gemini` (delete, or first deploy
   reviewed 410 stubs if a reversible discovery window is required).
5. Only after every Gemini-dependent function is identified and disabled or migrated, revoke the
   Google credential and verify revocation through the provider console. Do not infer activity from
   source code or key format.
6. Remove the Supabase `GEMINI_API_KEY` secret after revocation and after confirming no retained
   function needs it.
7. Verify/remove the unrelated client constant per ADR 0018; enable GitHub secret scanning and
   push protection. Any history rewrite requires separate explicit approval.
8. Verify no function/caller remains, no unexpected invocation errors appear, app tests pass, and
   Canada v1 remains OpenAI-only.

Rollback, if an unknown dependency is discovered during a separately approved decommissioning:
redeploy the exact corresponding audit copy and restore a rotated/restricted server-side credential;
never restore a credential to client code.

## 6j. Supabase MCP access (2026-11-27)

From Step 9 on, deployed sources are read through the official Supabase MCP server
(`.mcp.json`, untracked): `project_ref` = this project only (verified equal to
`supabase/.temp/project-ref`), `read_only=true`, `features=functions`, no other parameters.
Tools exposed: **only** `list_edge_functions` and `get_edge_function` (both read-only). No
deploy, SQL, migration, branch, storage or account tool was offered; a local deny-list
(`.claude/settings.local.json`, 13 Supabase write/execute tools) is a second barrier. Nothing was
invoked, deployed or changed.

`list_edge_functions` (read-only metadata, 2026-11-27) resolves earlier unknowns:

| Function | Version | Created (UTC) | Last updated (UTC) | verify_jwt |
| --- | --- | --- | --- | --- |
| test-gemini | 31 | 2026-07-29 04:22 | 2026-07-29 04:40 | true |
| test | 23 | 2026-07-29 04:45 | same | true |
| test2 | 23 | 2026-07-29 04:48 | same | true |
| rapid-worker | 23 | 2026-07-29 04:52 | same | true |
| super-worker | 20 | 2026-08-17 05:01 | same | true |
| dynamic-processor | 20 | 2026-08-17 05:01 | same | true |

All **17** deployed functions report `verify_jwt: true` (the 7 not checked in §6b included).
As in §6b, the public anon key satisfies this legacy check, so it is not user authentication.
Full per-function versions and timestamps are available from the same read-only call.

## 6k. Step 9: deployed `test2` review (via MCP)

Audit copy: `audit/deployed_functions/2026-11-26/test2/index.ts` — **1,898 bytes, 91 lines**,
saved byte-exact from `get_edge_function` (single file `index.ts`; deployed version 23,
`ezbr_sha256` prefix `380c14c7`). **Complete**: full `Deno.serve` handler; parses (Node
type-stripping parse check; Deno not installed). Secrets redacted: **no** (none present).
Env vars: **`GEMINI_API_KEY` only**.

**What it does:** identical purpose to `test` and `test-gemini` — any request makes one Google
`gemini-2.5-flash:generateContent` call with a fixed prompt ("Reply ONLY with: Gemini is
working!") and returns the model's reply. Diff against `test`: only the prompt wording, variable
names (`data` → `json`), an explicit `status: 200` and `String(e)` vs `e.toString()`; no change to
security, cost or privacy.

| Topic | Finding | Status |
| --- | --- | --- |
| Authentication | **None in code**; the request is ignored | **Confirmed** |
| Callable with only the anon key | **Yes** — `verify_jwt: true` is satisfied by the public anon key (§6b, §6j); not tested (no invocation) | **Confirmed** by code + platform behaviour |
| Authorization / rate limit / spending cap / timeout | None | **Confirmed** |
| Error exposure | Returns Google's raw error payload and HTTP status, "GEMINI_API_KEY not found", and raw exception text | **Confirmed** |
| Privacy | No user data processed | **Confirmed** (low) |
| Cost / abuse | Unbounded Gemini calls on the shared `GEMINI_API_KEY` quota/billing by anyone holding the anon key; now **three** such endpoints | Code exposure **Confirmed**; billing/usage **Unverified** |
| App / repo callers | None (repo and git history; no other reviewed copy references it) | **Confirmed** |
| Needed for Canada v1 | **No** (OpenAI-only, ADR 0021; connectivity test only) | **Confirmed** |

**Gemini inventory update:** confirmed Gemini callers are now **`test`, `test2` and
`test-gemini`**, all sharing the server secret `GEMINI_API_KEY`. (Superseded by §6l: `rapid-worker` is a fourth Gemini caller; `dynamic-processor` and `super-worker` use OpenAI only.)

## 6l. Steps 10–12: deployed `dynamic-processor`, `rapid-worker`, `super-worker` (via MCP)

Retrieved read-only with `get_edge_function` (2026-11-27); each is a single `index.ts`, saved
byte-exact to new folders (no existing file overwritten). All parse (Node type-stripping parse
check; Deno not installed). Secret scan: 0 hits; **no redaction needed** (only `Deno.env.get`
names). No caller in the Flutter app, tests, tools, other functions or git history; no
`functions/v1` / `functions.invoke` call inside any of them; no cron, queue or trigger code in
the sources. Database-side schedules (`pg_cron`), triggers or webhooks that could call them are
**Unverified** (database tools not enabled).

Labels: **[D]** confirmed from deployed source · **[R]** confirmed from repository code ·
**[U]** unverified production dependency · **[P]** proposed fix · **[A]** production action
requiring approval.

| | `dynamic-processor` | `rapid-worker` | `super-worker` |
| --- | --- | --- | --- |
| Audit copy | `…/dynamic-processor/index.ts` — 37,457 bytes, 1,449 lines | `…/rapid-worker/index.ts` — 1,836 bytes, 88 lines | `…/super-worker/index.ts` — 10,225 bytes, 372 lines |
| Deployed version / created (UTC) | v20 / 2026-08-17 05:01 | v23 / 2026-07-29 04:52 | v20 / 2026-08-17 05:01 |
| Env vars [D] | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY` | `GEMINI_API_KEY` only | `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY`, `OPENAI_API_KEY` |
| What it is [D][R] | An **older copy of `generate-training-plan`** (generate/adjust plans with OpenAI `gpt-5-mini`). Older than every committed version: closest is `746a450` (57 differing lines); it lacks `exercise_effect` and has **no exercise catalog** (0 `exercise_id` references vs 22 in the repo version) | A **fourth Gemini connectivity test** (fixed prompt "Reply only with: Gemini is working!", model `gemini-3.5-flash`) — near-duplicate of `test`, `test2`, `test-gemini` | An **older AI-based Training Strategy engine** (OpenAI `gpt-5-mini`, 1,800 output tokens) that writes `training_strategy_drafts`; superseded by the deterministic `generate-training-strategy` (created 4 minutes later, 2026-08-17 05:05) |
| Authentication [D] | `auth.getUser()` on the caller's header → **anon-key-only callers are rejected**; any **signed-in user** can call it | **None in code**; callable with the public anon key | `auth.getUser()` → anon-key-only rejected; any signed-in user can call it |
| Service role / RLS bypass [D] | Service-role client after auth; reads `user_foundations`, `training_plans` tree, `training_strategy_drafts`; **inserts/updates/archives `training_plans`, inserts `training_days`/`training_exercises`, deletes drafts** — all filtered by the verified `user_id` | None | Service-role client after auth; reads `user_foundations`; **deletes then inserts** the user's `training_strategy_drafts` row |
| Cross-user access [D] | Not found (every query keyed to the verified user) | n/a | Not found |
| External APIs / AI cost [D] | OpenAI Responses (`gpt-5-mini`, up to 4,500 output tokens; no `store: false`). `generate` returns an existing active plan (natural limit) but **`adjust` is unlimited** | Google Gemini; unbounded anonymous calls on `GEMINI_API_KEY` quota/billing | OpenAI on **every call**, unlimited (no existing-draft short-circuit) |
| Rate limit / retry / timeout [D] | None / none / none | None / none / none | None / none / none |
| Loops / recursion / background work [D] | None (bounded loop over generated days; no self-invocation) | None | None |
| Races / duplicates [D] | Two concurrent `generate` calls can both pass the "no active plan" check and insert **two active plans**; adjust archives then activates without a transaction (partial rollback only) | n/a | `delete` then `insert` without a transaction; it also `select("id")` although the repo migration's drafts table has **no `id` column** (primary key `user_id`) → the insert likely fails **after** the old draft was deleted [D][R]; production table shape **[U]** |
| Product-rule impact [D] | Writes **free-text exercise names with no `exercise_id`** → bypasses the 412-exercise catalog contract (ADR 0001); such rows appear unmatched in My Training | n/a | AI strategy would replace the deterministic one consumed by `generate-training-plan` (`use_saved_strategy`) |
| Personal data [D] | Sends age, sex, height, weight, target weight, body type, measurements, injuries, pain notes, sleep, stress, allergies to OpenAI; **logs full OpenAI payloads and raw model output**; returns raw error messages (incl. DB errors) to the client | None; returns raw Google errors and "GEMINI_API_KEY not found" | Sends the same Foundation data incl. measurements to OpenAI; logs full OpenAI payloads; returns raw error messages |
| Hard-coded credentials [D] | None | None | None |
| Canada v1 relevance | Not used; the app calls `generate-training-plan` | Not used; OpenAI-only (ADR 0021) | Not used; the app calls `generate-training-strategy` |
| **Classification** | **DUPLICATE FUNCTION · UNSAFE AND REQUIRES FIXING (if kept) · CANDIDATE FOR DECOMMISSIONING** | **OBSOLETE OR UNUSED · DUPLICATE FUNCTION · CANDIDATE FOR DECOMMISSIONING** | **DUPLICATE FUNCTION · OBSOLETE OR UNUSED · CANDIDATE FOR DECOMMISSIONING** |

Name origin (plausible, **[U]**): `dynamic-processor`, `rapid-worker` and `super-worker` look like
the dashboard's default random names for functions created in the browser editor, which
matches their timestamps next to commits `7fb764d` / `746a450` (2026-08-17) and the Gemini tests
(2026-07-29).

**[P] Proposed fixes:** none are worth fixing — decommission all three (they duplicate supported
functions). Until then, the risks are any signed-in user generating off-catalog plans and
unlimited OpenAI spend via `dynamic-processor`/`super-worker`, and anonymous Gemini spend via
`rapid-worker`.

**[A] Production actions requiring approval:** (1) collect invocation counts/logs for the three;
(2) check database schedules/triggers/webhooks that reference them (database tools); (3) delete
or replace them with 410 stubs; (4) re-verify that the app still works (it does not call them).

### Gemini investigation (complete for the reviewed set)

Confirmed Gemini callers (all read `GEMINI_API_KEY`, no auth, anon-key callable): **`test`,
`test2`, `test-gemini`, `rapid-worker`**. `dynamic-processor` and `super-worker` use **OpenAI
only** — no direct or indirect Gemini use. Still to check before revocation: the deployed
sources of the seven repo-backed functions (`exercise-video`, `generate-future-self`,
`generate-training-plan`, `grocery-search`, `nutrition-engine`, `resolve-food-image`,
`test-spoonacular-food-images`) — their **repo** versions do not use Gemini [R], deployed
versions **[U]**.

## 6m. Consolidated status — ten priority Edge Functions (2026-11-27)

| Function | Purpose | Security risk | AI cost risk | Privacy risk | Canada v1 | Local source | Required fixes | Decommission? | Remaining dependencies | Status |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `my-why-recovery-key` | Escrow/recover My Why key | High (prod) | None | High (journal key) | Required | Repo = deployed (§6c) | Operation-first, step-up, delete guard, rate limit, versioned KEKs | No | Rate-limit migration; V5 real recent-auth | **Fixed locally, not deployed** |
| `todays-coach` | Daily brief, priority, Q&A | Medium (prod) | High (no limits) | High (full profile to AI) | Required | Recovered into repo (§6d) | Limits, trusted dates, bounded context, teen rules, minimization, safe logs | No | Rate-limit migration; `daily_coach_priorities` schema; V4, V9 | **Fixed locally, not deployed** |
| `analyze-meal` | Meal photo nutrition | **Critical (prod: no auth)** | High (9× retries) | High (photos) | Adult-only, photo storage off | Recovered into repo (§6e) | Auth, age gate, limits, image validation/stripping, moderation, `store:false` | No | App release before deploy; bucket (V8); V6 | **Fixed locally, not deployed** |
| `generate-training-strategy` | Deterministic plan strategy | Low | None | Low | Required | Deployed = **uncommitted** working tree (§6g) | Personalization, day-count fix, teen/recovery rules | No | Commit the source; R29 | Reviewed; fixes proposed |
| `test-gemini` | Gemini connectivity test | High (anon-callable) | Medium (unbounded) | Low | Not needed | Audit copy only | — | **Yes** | Gemini discovery | Reviewed; decommission plan |
| `test` | Gemini connectivity test | High | Medium | Low | Not needed | Audit copy only | — | **Yes** | Gemini discovery | Reviewed |
| `test2` | Gemini connectivity test | High | Medium | Low | Not needed | Audit copy only | — | **Yes** | Gemini discovery | Reviewed |
| `dynamic-processor` | Old plan generator (off-catalog) | High (signed-in users write off-catalog plans) | High (unlimited `adjust`) | High (full profile, payload logs) | Not needed (duplicate) | Audit copy only | — | **Yes** | DB schedules/triggers [U] | Reviewed |
| `rapid-worker` | Gemini connectivity test | High (anon-callable) | Medium | Low | Not needed | Audit copy only | — | **Yes** | Gemini discovery | Reviewed |
| `super-worker` | Old AI strategy engine | Medium (signed-in users) | Medium (unlimited) | High (profile to AI, payload logs) | Not needed (duplicate) | Audit copy only | — | **Yes** | DB schedules/triggers [U]; drafts table shape | Reviewed |

V1–V9 (IMPLEMENTATION_REPORT §0) remain **open**.

## 6n. Next read-only audit phase (plan; not started)

**A. Remaining Edge Functions — DONE 2026-11-27** (Gemini check §6o, `generate-training-plan` §6p, security review §6q). Original plan kept below for history.

**A. Remaining Edge Functions (no new permissions needed — `functions` group already enabled):**
retrieve deployed sources into new audit folders and compare with the repo:
`generate-training-plan` (**priority**: deployed 2026-11-15, but the repo's catalog change
`dffe0c0` is dated 2026-11-22 — production may not enforce the 412-ID allowlist), then
`generate-future-self`, `grocery-search` (R24 feature restrictions), `nutrition-engine`,
`resolve-food-image`, `exercise-video`, `test-spoonacular-food-images`. Also grep each for
`GEMINI_API_KEY` to close the Gemini dependency check.

**B. Database and storage — NOT STARTED; prepared as read-only SQL in §7a** (needs owner approval to add the `database` — and later `storage` —
feature group, still `read_only=true`):**
1. Schema: columns, constraints, indexes, foreign keys for the unmanaged tables (§2) plus
   `daily_coach_priorities`, `training_strategy_drafts` (does it have an `id` column?).
2. RLS: enabled flags and policies on every table (`pg_policies`), especially `user_foundations`,
   `meal_scans`, `training_*`, `coach_daily_history`, `daily_coach_priorities`.
3. Triggers and functions: `information_schema.triggers`, `pg_proc` definitions mentioning
   `workout_sessions` or calling Edge Functions (`net.http_post`), and **`cron.job`** schedules —
   to close "unverified background callers" for the three workers.
4. Storage: `storage.buckets` (is `meal-images` public?) and `storage.objects` policies.
5. Missing migrations: compare `supabase_migrations.schema_migrations` with `supabase/migrations/`.
6. User-data protection: only metadata and counts — **no row contents** (e.g. `count(*)`, never
   `select *` on user tables).
7. AI spending controls: confirm `edge_function_rate_limits` does not exist yet; check provider
   dashboards (OpenAI usage limits, Google quotas) as an owner action.

All queries read-only; results summarized without personal data.

## 6o. Remaining seven deployed functions — Gemini dependency check (via MCP, 2026-11-27)

Read-only `get_edge_function`; sources inspected, not copied into `audit/`. Searched for
`gemini`, `generativelanguage`, `x-goog-api-key`, `GoogleGenerativeAI`, `@google/genai`.

| Function | Version / updated | Secrets read (names only) | External hosts | Gemini |
| --- | --- | --- | --- | --- |
| `exercise-video` | — | `MOVEKIT_API_KEY` | MoveKit | None |
| `test-spoonacular-food-images` | — | `SPOONACULAR_API_KEY`, Supabase env | Spoonacular | None |
| `nutrition-engine` | — | Supabase env only | none (deterministic) | None |
| `generate-future-self` | v20 | Supabase env, `OPENAI_API_KEY` | api.openai.com (`omni-moderation-latest`, `gpt-5-mini`, `gpt-image-2`) | None |
| `generate-training-plan` | v43, 2026-11-15 | Supabase env, `OPENAI_API_KEY` | api.openai.com (`gpt-5-mini`) | None |
| `grocery-search` | v15 | Supabase env, `SERPER_API_KEY`, `GOOGLE_MAPS_API_KEY` | google.serper.dev, maps.googleapis.com (geocoding — **not** Gemini) | None |
| `resolve-food-image` | v33, 2026-09-09 | Supabase env, `PEXELS_API_KEY`, `PIXABAY_API_KEY`, `INGREDIENT_IMAGE_REFRESH_KEY` | Pexels, Pixabay | None |

**Result:** across all 17 deployed functions, `GEMINI_API_KEY` is read only by `test`, `test2`,
`test-gemini` and `rapid-worker`. Revoking the Gemini key and removing the secret breaks nothing
the app uses.

Side findings (not Gemini):
- Deployed `generate-training-plan` (2026-11-15) **differs from both HEAD and the working tree**
  (HEAD includes `dffe0c0`, 2026-11-22). Detailed diff still pending (§6n A).
- Deployed `resolve-food-image` (`index.ts`, `food-key.ts`) **matches HEAD and the working tree**.
- `generate-future-self`: authenticated via `getUser`; still no age, consent or feature checks (R24).

## 6p. Detailed `generate-training-plan` audit (deployed v43, 2026-11-27)

Audit copy (new folder, byte-exact via MCP): `audit/deployed_functions/2026-11-27/generate-training-plan/`
(`index.ts` 41,807 B, 1,513 lines; `canonical-exercise-catalog.ts` 30,147 B; `METADATA.md`).

### Deployed vs repo

| Comparison | Result | Status |
| --- | --- | --- |
| Working tree vs HEAD | Identical (no uncommitted changes) | **Verified** |
| Deployed `index.ts` vs HEAD (`dffe0c0`) | 10 changed lines: HEAD adds a comment and the alias `TRAINING_EXERCISES = CANONICAL_EXERCISES`; deployed uses `CANONICAL_EXERCISES` directly. **Same behavior** | **Verified** |
| Deployed catalog vs HEAD catalog | **Same 412 IDs and names, same order.** HEAD adds only `anatomyReady` (172 `true`), which `index.ts` does not use for eligibility | **Verified** |
| Earlier versions (`dffe0c0~1` and before) | 73–87 changed lines, no catalog file → production is **not** on an old pre-catalog version | **Verified** |

**Conclusion:** the "drift" is cosmetic. Production already enforces the 412-ID allowlist
(`Generated exercise is outside the canonical catalog` → whole plan rejected). The fear in §6n A
(production lacks the allowlist) is **disproven**. Redeploying HEAD would change nothing
functionally; it is optional, for traceability only. All §6g findings about the repo version
therefore **apply to production** too.

### Additional findings (beyond §6g)

| # | Topic | Finding | Severity | Status |
| --- | --- | --- | --- | --- |
| T1 | Authentication / ownership | `getUser()` with the caller header; every read and write is keyed by the token's `user_id`; the client cannot pass a plan ID, so it cannot target another user's plan | OK | **Verified** |
| T2 | **Adjust input validation** | `reason_code` accepts any non-empty string (not checked against the 6 app codes); `reason_label`, `exercise_name` and `user_note` have **no length limit**; `day_number` is unchecked; `new_session_minutes` is passed through `Number()` without range checks (NaN, negative or huge values reach the AI prompt). Request body size is unbounded | Medium (cost, quality) | **Verified gap** |
| T3 | Prompt injection | Free-text adjust fields go into the model input. Impact is limited to the caller's own plan, and the output is schema-checked with catalog-only IDs, but it can override coaching or safety wording in that user's plan | Low–Medium | **Verified** |
| T4 | **AI spend** | No rate limit. `adjust` = one `gpt-5-mini` call with up to 5,200 output tokens every time; concurrent `generate` calls with no active plan each call OpenAI | Medium–High | **Verified risk** (§6g) |
| T5 | **Race: duplicate active plans** | `generate` checks "is there an active plan?" and only then inserts, which is not atomic; two parallel calls can create **two active plans**. Concurrent `adjust` calls can also leave two active plans. Whether a unique partial index (`status = 'active'` per user) exists in production is **Unknown** | Medium | **Verified** (code) / **Unknown** (DB) |
| T6 | Write atomicity | Plan, days and exercises are separate inserts. On failure the plan row is deleted and **relies on `ON DELETE CASCADE`** for days and exercises. Those tables are not in any repo migration (R1), so cascade is **Unknown** | Medium | **Unknown** |
| T7 | Output bounds | The JSON schema bounds sets (1–8), rest (30–600 s), exercises per day (3–10) and text lengths; `suggested_weight` up to **1500**, with no age or level check | Low–Medium (teen safety) | **Verified** |
| T8 | **Errors returned to the client** | The catch-all returns `error.message`, which can include database error text (`Could not archive previous plan: <db message>`), out-of-catalog IDs and OpenAI `incomplete_details.reason` | Low–Medium | **Verified** |
| T9 | **Logs** | On failure it logs the full OpenAI response body; on a parse failure it logs the **raw model output** (the user's plan, possibly echoing adjust notes or injury context) | Medium (privacy) | **Verified** |
| T10 | Timeout / retries | `AbortSignal.timeout(65 s)`; no retries | OK | **Verified** |
| T11 | `store: false` | Missing | Low–Medium | **Verified** (§6g) |
| T12 | Data minimization | `user_foundations select("*")`; the full trusted Foundation (exact age, body data, injuries, pain notes) goes to OpenAI | Medium | **Verified** (§6g) |
| T13 | Product alignment | The server knows 6 adjust reasons; ADR 0027 defines 3 user-facing reasons (body area, dislike, focus). The app also sends the internal `catalog_migration` reason from the dead repair path (R5) | Info | **Verified** |
| T14 | Age / consent / entitlement | No checks (same as R24) | Medium | **Verified gap** |
| T15 | CORS / cache | `*`; no `no-store` | Low | **Verified** |

### Proposed fixes (not implemented; need approval)

Builds on §6g items 1–8, using the existing local `_shared` utilities:

1. Validate adjust input: `reason_code` from an allowlist (aligned with ADR 0027), length caps
   (label ≤ 80, exercise name ≤ 120, note ≤ 500), `day_number` within 1..days,
   `new_session_minutes` within 15..180; cap the body at 8 KB.
2. Per-user rate limit (`consume_edge_rate_limit`) for `generate` and `adjust`.
3. Single active plan: unique partial index `(user_id) where status = 'active'` (migration, after
   the DB check), or an RPC that swaps plans in one transaction. This also fixes T6.
4. Generic client errors with an error code; safe logs (status, request ID, lengths only) via
   `_shared/log.ts`.
5. `store: false`; select only the needed Foundation columns; send an age band instead of exact
   age.
6. Teen and beginner rules (§6g items 3 and 5) and server-side `exercises_to_avoid` validation.

## 6q. Security review — remaining deployed functions (2026-11-27)

| Function | App caller | Auth | Main findings | Deployed vs repo | Classification |
| --- | --- | --- | --- | --- | --- |
| `generate-future-self` (v20) | `future_self_image_service.dart` | `getUser`; reads through the user's own client (RLS); writes user-scoped paths `${user.id}/future/…` | **F1 — unlimited AI spend:** each call = moderation + `gpt-5-mini` vision + **`gpt-image-2` image edit**, with no rate limit or quota (the most expensive call in the backend). **F2:** no age, consent or entitlement check, yet it processes face and body photos (possibly of minors). F3: no `store: false`, no fetch timeouts. F4: sends the user UUID as OpenAI `user` (pseudonymous; acceptable). Errors are generic | Spot-checked (distinctive code present in the repo); **not byte-compared** | Required for v1 (Vision) — **needs rate limit + age/consent gate** |
| `grocery-search` (v15) | grocery services | `getUser` + saved shopping area must match + **DB rate limit** (`claim_grocery_search_request`) | Strong SSRF protections (retailer allowlist, DNS private-IP check, manual redirects, 1 MB / 4 s / 5-page caps). Minor: the 4 KB limit trusts the `content-length` header; returns provider diagnostics to the client; queries hard-code **Montreal** (product scope: Canada-wide?) | Spot-checked; not byte-compared | Required — OK; minor fixes |
| `resolve-food-image` (v33) | `food_visual_service.dart`, fridge, curator (debug) | `getUser`; `approve` / `manual-upload` / `force_refresh` need `x-image-refresh-key` | **R1 — shared cache poisoning:** any signed-in user can send `ingredient_key` X with an unrelated `food_name`; if X is not cached yet, the image found for that name is stored as the **global** image for X, which every user then sees (Pixabay uses `safesearch`, so the risk is mostly wrong images). **R2:** any signed-in user can call `candidates` (Pexels + Pixabay searches) with no rate limit → provider quota exhaustion. R3: the refresh key is compared with `!==` (not constant-time; low). Public bucket `ingredient-images` (non-personal; OK) | **Byte-identical** to HEAD and the working tree | Required — fix R1/R2 |
| `nutrition-engine` (v17) | `nutrition_engine_service.dart` | `getUser`; service-role reads keyed by user ID | Deterministic, no external calls. **N1 — teen nutrition:** adult Mifflin-St Jeor with a fat-loss deficit (up to −500 kcal, floor 1,200/1,500) is applied to **13–17-year-olds** too (L13 nutrition review). N2: returns raw `error.message` (DB text). N3: `meal_builder` brute-forces ~10⁵–10⁶ combinations per call with no rate limit (CPU) | **Differs from repo** (at least the unsupported-mode message; repo last changed `f0ad069`, 2026-08-23) — diff pending | Required — teen rule + generic errors |
| `exercise-video` (v20) | `exercise_video_service.dart` | **None** (anon key enough) | Placeholder: no external call, always returns `coming_soon`; echoes the input name back. Reveals whether `MOVEKIT_API_KEY` is configured | Matches repo intent (spot check) | Low risk; add auth before real MoveKit integration |
| `test-spoonacular-food-images` (v19) | Only the unused `spoonacular_food_image_test_service.dart` (no importers) | `getUser` | Test function: any signed-in user triggers 4 Spoonacular calls (quota); logs redacted provider bodies. Not needed for v1 | In repo | **Decommission candidate** (like the Gemini tests) |

## 6f. Local fixes (2026-11-26) — audit paused after Step 5

Findings in §6c–§6e were fixed **locally only** (not deployed); per-finding status in
[IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md), production order in
[DEPLOYMENT_PLAN_2026-11-26.md](DEPLOYMENT_PLAN_2026-11-26.md). The audit itself is **not
complete**: it resumes at Step 6 (`generate-training-strategy`), then the six `test*`/`*-worker`
functions, the remaining JWT settings and the read-only SQL in §7.

## 7. Read-only SQL the owner can run (SQL editor)

```sql
-- Columns
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('user_foundations','meal_scans','training_plans','training_days',
                     'training_exercises','coach_daily_history','workout_sessions')
order by table_name, ordinal_position;

-- RLS on/off
select relname, relrowsecurity, relforcerowsecurity
from pg_class where relnamespace = 'public'::regnamespace
  and relname in ('user_foundations','meal_scans','training_plans','training_days',
                  'training_exercises','coach_daily_history','workout_sessions');

-- Policies
select tablename, policyname, cmd, roles, qual, with_check
from pg_policies where schemaname = 'public'
  and tablename in ('user_foundations','meal_scans','training_plans','training_days',
                    'training_exercises','coach_daily_history','workout_sessions');

-- Triggers (who might write workout_sessions)
select event_object_table, trigger_name, action_timing, event_manipulation, action_statement
from information_schema.triggers where trigger_schema = 'public';

-- Functions that mention workout_sessions
select p.proname from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and pg_get_functiondef(p.oid) ilike '%workout_sessions%';

-- Foreign keys and indexes
select conrelid::regclass, conname, pg_get_constraintdef(oid)
from pg_constraint where contype = 'f' and connamespace = 'public'::regnamespace;
select tablename, indexname, indexdef from pg_indexes where schemaname = 'public'
  and tablename in ('user_foundations','meal_scans','training_plans','training_days',
                    'training_exercises','coach_daily_history','workout_sessions');

-- Data presence (counts only)
select (select count(*) from public.workout_sessions) as workout_sessions_rows;

-- Applied migrations
select version, name from supabase_migrations.schema_migrations order by version;

-- Storage bucket and policies
select id, public, file_size_limit, allowed_mime_types from storage.buckets;
select policyname, cmd, roles, qual, with_check from pg_policies
where schemaname = 'storage' and tablename = 'objects';
```

## 7a. Read-only SQL — database-side callers and training integrity (2026-11-27)

Purpose: gate the deletion of `test`, `test2`, `test-gemini` and `rapid-worker` (and inform
`dynamic-processor`, `super-worker`, `test-spoonacular-food-images`), and close T5/T6 (§6p).
Metadata only, no user rows. If a query fails with "schema … does not exist", that extension is
not installed, so it has no jobs; record that as the result.

```sql
-- 1. Scheduled jobs (pg_cron) and their commands
select jobid, jobname, schedule, active, left(command, 300) as command
from cron.job order by jobid;

-- 2. Any database function whose body mentions an Edge Function, net.http_* or a target name
select n.nspname, p.proname
from pg_proc p join pg_namespace n on n.oid = p.pronamespace
where n.nspname not in ('pg_catalog','information_schema')
  and pg_get_functiondef(p.oid) ~* '(functions/v1|net\.http_|test-gemini|rapid-worker|dynamic-processor|super-worker|test2|spoonacular)';

-- 3. Database webhooks (Supabase hooks) and all non-internal triggers
select id, hook_table_id::regclass as table_name, hook_name, created_at
from supabase_functions.hooks order by id;
select event_object_schema, event_object_table, trigger_name, action_statement
from information_schema.triggers
where trigger_schema not in ('pg_catalog','information_schema','storage','auth','realtime');

-- 4. Outbound HTTP from the database (pg_net). URLs exist only while queued; history keeps
--    status codes only, so this shows whether the database calls out at all.
select left(url, 200) as queued_url, method from net.http_request_queue;
select count(*) as responses_kept, min(created), max(created) from net._http_response;

-- 5. Training plan integrity (T5/T6): unique-active index and cascade rules
select indexname, indexdef from pg_indexes
where schemaname = 'public' and tablename in ('training_plans','training_days','training_exercises');
select conrelid::regclass as tbl, conname, pg_get_constraintdef(oid) as def
from pg_constraint
where contype = 'f' and conrelid::regclass::text in ('training_days','training_exercises','training_plans');
select count(*) as users_with_multiple_active
from (select user_id from public.training_plans where status = 'active'
      group by user_id having count(*) > 1) t;

-- 6. RLS for tables used by the reviewed functions
select relname, relrowsecurity from pg_class
where relnamespace = 'public'::regnamespace
  and relname in ('vision_profiles','nutrition_profiles','nutrition_strategies',
                  'nutrition_food_logs','food_visuals','user_shopping_areas',
                  'training_strategy_drafts');

-- 7. Buckets used by code: meal-images, future-self-images, my-why-private, ingredient-images
select id, public, file_size_limit, allowed_mime_types from storage.buckets order by id;
```

Expected for deletion approval: queries 1–4 show **no reference** to the four Gemini functions.
Query 5's last result must show **0** users with more than one active plan; otherwise T5 is
already happening in production.

How to run: (a) the owner runs the SQL in the Supabase SQL editor and shares only the results
(no row data is selected), or (b) the owner approves adding the `database` MCP feature group with
`read_only=true`, and Claude runs exactly these queries.

## 8. Recommended next steps (in order)

1. Owner: get access (CLI login or dashboard) and run §7; download the two functions into
   `supabase/functions/` in a reviewed commit.
2. Owner: check the Gemini value (§4) and decide rotation/removal.
3. Owner: decide `meal-images` visibility (private + signed URLs recommended for a teen audience).
4. Owner: commit plan for the 89 changes (the strategy-function fix is the most urgent: HEAD
   is invalid).
5. Then generate baseline migrations for the unmanaged tables from the real schema.
6. Then start workout logging ([WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md)).

## 8a. Updated next steps (2026-11-27)

1. **Database-side check (§7a)** — owner runs the SQL, or approves the read-only `database` MCP group. It gates deleting the four Gemini tests and answers T5/T6.
2. **Decommission (separate approval):** `test`, `test2`, `test-gemini`, `rapid-worker` after (1); then decide on `dynamic-processor`, `super-worker` and `test-spoonacular-food-images`.
3. **Cost and abuse controls (local implementation, needs approval):** rate limits for `generate-future-self` (R32), `generate-training-plan` (T4) and `resolve-food-image` `candidates` (R33); fix the cache-poisoning path.
4. **Validation and privacy hardening:** `generate-training-plan` T2/T8/T9/T11/T12; `nutrition-engine` N2.
5. **Teen safety:** age/consent gate for Future Self (R32/R24); teen rules for training (§6g) and nutrition (R34, with the L13 review).
6. Commit the uncommitted function sources (`generate-training-strategy` first, R18) and the approved local Gemini cleanup.

## 8b. R34 decision (2026-11-27)

Owner approved Option B with modifications ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md)). Additional verified bypass found while planning: `nutrition_strategies` and `nutrition_food_logs` RLS allow any signed-in owner to read their own rows with **no age condition**, so cached adult calorie targets remain readable by a minor through the REST API even if the UI hides them. The implementation plan ([NUTRITION_ENGINE_PLAN_2026-11-27.md](NUTRITION_ENGINE_PLAN_2026-11-27.md)) covers this; production schema confirmation still needs §7a and the nutrition SQL in the plan §4.3.

## 8c. Training AI spending decision (2026-11-27)

Owner approved sections 1–6 of the combined architecture ([ADR 0030](decisions/0030-training-ai-spending-controls.md)) addressing §6p T2/T4/T5. Estimated cost per call ≈ $0.008–0.012 (generate) and ≈ $0.012–0.015 (adjust) at `gpt-5-mini` list prices; estimates until `usage` is logged. Global spending limit and Free/Premium allowances pending.

## 8d. Training AI spending — sections 7–11 (2026-11-27)

Central AI budget system, Free/Premium differences (quotas open) and decommission status recorded in [ADR 0030](decisions/0030-training-ai-spending-controls.md). Implementation plan: [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md). Production evidence vs repository assumptions is separated in that plan (§2).

## 8e. Problem 3 — duplicate active plans (2026-11-27)

Owner approved E + C + D + B ([ADR 0031](decisions/0031-single-active-training-plan.md)). Confirmed in deployed code: check-then-insert across the AI call, three-step adjust swap, same pattern in `dynamic-processor`. Not yet verified in production: existing duplicates, uniqueness rule, RLS write access, cascade. Queries: Problem 3 consultation / plan §2. Plan: [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md).
