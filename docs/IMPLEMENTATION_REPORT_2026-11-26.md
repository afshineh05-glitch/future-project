# Implementation report — audit fixes for analyze-meal, my-why-recovery-key, todays-coach

Date: 2026-11-26. **Local implementation only.** Nothing was deployed, no migration was
applied, no production setting, secret, JWT option or data was changed, and nothing was
committed. Production steps: [DEPLOYMENT_PLAN_2026-11-26.md](DEPLOYMENT_PLAN_2026-11-26.md).

Status labels: **FIXED LOCALLY** (code + tests here, not in production) · **PARTIALLY FIXED** ·
**BLOCKED** (needs data, a decision or production access) · **NOT YET REVIEWED**.

**Owner status (2026-11-26): accepted provisionally.** Passing local tests do **not** close
the requirements in §0.

## 0. Open verification requirements (owner, 2026-11-26)

These stay **OPEN** until independently verified, whatever the local test results:

| # | Requirement | Why local tests are not enough |
| --- | --- | --- |
| V1 | Actual Deno runtime compatibility | Handlers were tested under Node; `index.ts` files and `npm:` imports never ran in Deno |
| V2 | SQL migration execution in an isolated environment | No Postgres was available; the three migrations are unexecuted |
| V3 | Production database schema and RLS policies | Unknown until the read-only SQL audit (§9 of the audit order) |
| V4 | Global AI spending controls | Only per-user limits exist; no project-wide budget or OpenAI usage cap is verified |
| V5 | Genuine recent authentication for My Why recovery | Relies on the `amr` claim / `last_sign_in_at`; real Supabase token contents are unverified |
| V6 | Backward compatibility with older app versions | Old builds send the anon key to `analyze-meal` and no delete confirmation; not tested against real builds |
| V7 | Age verification, parental consent, Premium entitlements | Age is self-reported; consent and entitlement systems do not exist |
| V8 | Private meal-photo storage | Bucket state unknown; storage stays **disabled** (`MealPhotoConfig.storeMealPhotos = false`) |
| V9 | AI safety and privacy verification | Prompts, guards and provider retention need professional and real-model evaluation |

Operating rules: keep meal-photo storage disabled until V8 is verified; keep the deployed AI
models (`gpt-4o-mini` for meal analysis, `gpt-5-mini` and `omni-moderation-latest` for Today's
Coach) unchanged during the initial security rollout.

## 1. Verification summary (all actually executed)

| Check | Command | Result |
| --- | --- | --- |
| Edge Function unit tests | `node --test supabase/functions/_tests/shared.test.ts supabase/functions/_tests/analyze_meal.test.ts supabase/functions/_tests/my_why_recovery.test.ts supabase/functions/_tests/todays_coach.test.ts` | **51 / 51 passed** (analyze-meal file re-run after the default-model change: 12 / 12) |
| TypeScript syntax (type-stripping parse of every handler and shared module) | `node --check` on `.mts` copies | all parsed |
| Module resolution | dynamic import of `todays-coach/handler.ts` under Node | imports resolve |
| Flutter analyzer (changed Dart files) | `flutter analyze --no-pub <9 files>` | **No issues found** |
| Full Flutter suite (regression) | `flutter test --no-pub` | **501 passed, 0 failed** |
| Whitespace | `git diff --check`, `git diff --cached --check` | clean |
| Pre-existing work preserved | SHA-256 of 168 pre-existing changed/untracked files, staged patch, audit copies | see §5 |

**Not run (tool unavailable or forbidden):** `deno check` / `deno test` (Deno not installed);
`tsc` (not installed; installing it is a download); SQL migrations (no local Postgres, and never
against production); end-to-end calls to OpenAI or Supabase (forbidden: paid / production). The
`index.ts` entry files use `npm:` imports and `Deno.serve`, so they are covered only by the parse
check and by reviewing the thin wiring, not by tests.

## 2. Findings and outcomes

### analyze-meal (audit §6e, risks R19, R28)

| # | Original problem | Severity | Outcome | Implemented solution |
| --- | --- | --- | --- | --- |
| A1 | No authentication in the function; public anon key was enough | Critical | **FIXED LOCALLY** | `requireUser` verifies the session with `auth.getUser`, rejects anon/service tokens, missing or mismatched tokens (`_shared/auth.ts`) |
| A2 | App sent anon key as Bearer (HEAD and working tree) | High | **FIXED LOCALLY** | `ai_service.dart` sends the user's access token; refuses to call when signed out |
| A3 | No rate limits / quotas / spending control | High | **FIXED LOCALLY** (needs migration) | Atomic `consume_edge_rate_limit` RPC; 5 per 10 min, 25 per day (env-configurable); fail closed |
| A4 | Up to 9 paid calls per scan (3 app × 3 function retries) | Medium | **FIXED LOCALLY** | App: 1 attempt. Function: max 2 attempts, only on network/timeout/429/5xx; never on refusal or invalid output |
| A5 | No upstream timeout | Medium | **FIXED LOCALLY** | 15 s moderation, 30 s analysis timeouts; app timeout 90 s |
| A6 | Weak image validation | Medium | **FIXED LOCALLY** | Strict base64, magic-byte format detection (JPEG/PNG/WebP only), MIME must match, ≤ 8 MB, 64–8192 px, ≤ 40 MP, body ≤ 11 MB |
| A7 | No EXIF/GPS removal | Medium | **FIXED LOCALLY** | Metadata stripped on device (`image_metadata_stripper.dart`) and again on the server (`_shared/image.ts`) before any AI call |
| A8 | No `store: false` | Medium | **FIXED LOCALLY** | `store: false` set. Provider-side retention still **unverified** (§4) |
| A9 | No image moderation | Medium | **FIXED LOCALLY** | `omni-moderation-latest` image check first; flagged → 422; moderation failure → 503 (fail closed) |
| A10 | No plausibility checks; unbounded text | Low–Medium | **FIXED LOCALLY** | Caps (≤ 4000 kcal, protein/fat ≤ 250 g, carbs ≤ 500 g), macro-energy consistency, name ≤ 80, ≤ 20 foods × 60 chars; results marked `is_estimate: true` |
| A11 | Teen access to calorie analysis | High | **PARTIALLY FIXED** | Server refuses unless profile age ≥ 18 (unknown age refused). Limitation: age is self-reported in `user_foundations`; no verified age or consent record exists (ADR 0009 not built) |
| A12 | Raw provider / config errors returned | Medium | **FIXED LOCALLY** | Generic messages with stable `code`s; provider text stays out of responses and logs |
| A13 | Hard-coded `gpt-4o-mini` | Low | **FIXED LOCALLY** | Configurable via `OPENAI_MEAL_ANALYSIS_MODEL` → `OPENAI_DEFAULT_MODEL`; the **default stays `gpt-4o-mini`** (the deployed model) per the owner's decision to keep production models unchanged during the initial security rollout. Moving to `gpt-5-mini` (ADR 0021) is a later, separate change |
| A14 | Public meal-photo URLs | High | **PARTIALLY FIXED** | Client stores object paths, uses 5-min signed URLs, never `getPublicUrl`; private-bucket migration prepared. **Photo storage is OFF** (`MealPhotoConfig.storeMealPhotos = false`) until the production bucket is verified. Legacy public URLs are still displayed until migrated (**BLOCKED** on production audit) |
| A15 | Photo deletion | Medium | **PARTIALLY FIXED** | `MealService.deleteMealPhoto` (keeps nutrition result); meal deletion also removes its photo. No UI button yet (UI unchanged by design) |
| A16 | Temporary files | Low | **FIXED LOCALLY** | Picker copy deleted after analysis on Android/iOS only, and only inside the app temp folder (never the user's original on desktop) |
| A17 | Membership/entitlement checks | — | **BLOCKED** | No billing or entitlement data exists yet (ADR 0010/0025); Calorie Magnifier is adult-only, not Premium |
| A18 | Consent checks (ADR 0009) | — | **BLOCKED** | No consent records exist; minors are excluded by age instead |

### my-why-recovery-key (audit §6c, risk R26)

| # | Original problem | Severity | Outcome | Implemented solution |
| --- | --- | --- | --- | --- |
| M1 | Key returned before the operation was validated | High | **FIXED LOCALLY** | Operation allow-list checked before any DB read; missing/unknown → 400, no key |
| M2 | Session alone could fetch the key | High | **FIXED LOCALLY** | Returning an **existing** key requires a sign-in within 30 min (`amr` time, fallback `last_sign_in_at`; env `MY_WHY_RECOVERY_REAUTH_SECONDS`); otherwise 401 `reauthentication_required` with a clear message in the app |
| M3 | Envelope deletion with only a session | High | **FIXED LOCALLY** (design note) | Requires explicit `confirm` token **and** no remaining My Why entries/voice rows, so deletion can never make data unreadable. Step-up is not required for this case on purpose: it cannot cause loss, and requiring it would break the existing full-deletion flow for long sessions |
| M4 | Silent new key when v2 content exists | High | **FIXED LOCALLY** | If no envelope but encrypted v2 text/voice/video exists → 409 `recovery_envelope_missing`, nothing created. Empty "start fresh" rows (`archive_legacy_my_why_and_start_v2`) still allow first key creation |
| M5 | `register_legacy_key` returned a different key silently | Medium | **FIXED LOCALLY** (explicit) | Still returns the existing envelope key — **required** by the v1→v2 migration in `my_why_service.dart`, which re-encrypts with it — but now only after step-up and with `envelope_status: "existing"`; race resolved with constant-time comparison |
| M6 | No rate limiting | Medium | **FIXED LOCALLY** (needs migration) | 10 per hour; deletes 5 per day; fail closed |
| M7 | Malformed base64 → 500 | Low | **FIXED LOCALLY** | Strict decoding → 400 `invalid_legacy_key` |
| M8 | Single KEK, no rotation | Medium | **PARTIALLY FIXED** | Versioned KEKs (`MY_WHY_RECOVERY_KEKS_JSON`, active version env; v1 unchanged and still read from `MY_WHY_RECOVERY_KEK_BASE64`); migration allows `wrapping_version` > 1. **No** automatic re-wrap; real secret untouched; rotation runbook in the deployment plan |
| M9 | Cacheable key responses | Medium | **FIXED LOCALLY** | `Cache-Control: no-store`, `Pragma: no-cache`, `nosniff` on all responses |
| M10 | Keys in logs/errors | — | **FIXED LOCALLY** (verified by test) | Logs carry event names and error kinds only; no key, KEK or user id |
| M11 | Existing envelopes must keep working | — | **Verified locally** | Test wraps with an exact copy of the old deployed code and unwraps with the new code |

Client: `my_why_recovery_key_service.dart` maps server codes to safe messages and sends the
deletion confirmation.

### todays-coach (audit §6d, risk R27)

| # | Original problem | Severity | Outcome | Implemented solution |
| --- | --- | --- | --- | --- |
| T1 | Source missing from repo | High | **FIXED LOCALLY** | Recovered from the deployed copy into `supabase/functions/todays-coach/` (Deno-only calls routed through an injected runtime; logic preserved) |
| T2 | No rate limits / AI cost control | High | **FIXED LOCALLY** (needs migration) | 120 per hour overall; questions 8 per 10 min and 30 per day; brief/priority AI generations 4 per day each (cache misses only); fail closed |
| T3 | Cache bypass via client `localDate` | Medium | **FIXED LOCALLY** | Server date in a validated IANA `timeZone`; otherwise the client date only within ±1 day of UTC |
| T4 | Unbounded `dailyContext` | Medium | **FIXED LOCALLY** | Allow-list + type/depth/length limits (600-char strings, 2.5k per structure, 8k total), oversized → 413; body ≤ 64 KB |
| T5 | Brief/priority skipped gates; context trusted | Medium | **FIXED LOCALLY** | Untrusted-data rule in prompts; injection-looking context fields and wrap-up notes dropped; outputs pass deterministic audience rules + moderation before caching |
| T6 | Prompt injection | Medium | **PARTIALLY FIXED** | Strengthened (context filtering, untrusted wrappers). Pattern lists can never be complete; LLM gates remain the main defense |
| T7 | No teen safety; guard allowed calorie advice | High | **FIXED LOCALLY** (age limitation) | Teen rules in all prompts and the output guard; deterministic filter replaces deficit/weight-loss/supplement/fasting/macro output; unknown age uses teen rules. Age is self-reported |
| T8 | No disordered-eating handling | High | **PARTIALLY FIXED** | Deterministic gate returns a supportive, non-instructional message with no AI call. Keyword coverage is limited; needs professional review (L13) |
| T9 | Full Foundation sent to OpenAI | Medium | **FIXED LOCALLY** | Minimized profile: no exact age, sex, measurements, target weight or body type; weight only for adults; teen weight-loss goals reframed |
| T10 | Full payloads and user ids in logs | Medium | **FIXED LOCALLY** (verified in test output) | Module-level safe logger: only fixed event labels |
| T11 | Hard-coded model | Low | **FIXED LOCALLY** | `OPENAI_COACH_MODEL` → `OPENAI_DEFAULT_MODEL` → `gpt-5-mini` (same as today) |
| T12 | Pain/urgent-symptom rules | — | **Preserved** | Prompt text unchanged |
| T13 | `daily_coach_priorities` not in migrations | Medium | **BLOCKED** | Columns known only from code; types, constraints and RLS need the read-only SQL audit. No migration invented |
| T14 | Free/Premium boundaries | — | **BLOCKED** | No entitlement data; behavior unchanged; safety guidance is never gated |

### Shared security utilities (new, `supabase/functions/_shared/`)

`auth.ts` (session verification, recent-auth), `policy.ts` (age bands, feature switches),
`rate_limit.ts` (atomic limiter client, fail closed), `http.ts` (bounded JSON body, no-store
responses, generic errors), `ai.ts` (model config, timeouts, controlled retry), `image.ts`
(validation, metadata stripping), `log.ts` (safe logging), `coach_policy.ts` (context validation,
trusted dates, teen rules, disordered-eating gate, data minimization). The legacy gateway JWT
check is never relied on.

## 3. Files

**New:**
- `supabase/functions/_shared/{ai,auth,coach_policy,http,image,log,policy,rate_limit}.ts`
- `supabase/functions/_tests/{helpers,shared.test,analyze_meal.test,my_why_recovery.test,todays_coach.test}.ts`
- `supabase/functions/analyze-meal/{handler,index}.ts`
- `supabase/functions/todays-coach/{handler,index}.ts`
- `supabase/functions/my-why-recovery-key/handler.ts`
- `supabase/migrations/202611260001_create_edge_function_rate_limits.sql`
- `supabase/migrations/202611260002_private_meal_images_bucket.sql`
- `supabase/migrations/202611260003_my_why_wrapping_versions.sql`
- `lib/config/meal_photo_config.dart`, `lib/services/image_metadata_stripper.dart`, `lib/services/temporary_image_cleanup.dart`
- `test/meal_photo_privacy_test.dart`, `test/my_why_recovery_errors_test.dart`
- docs: this report, `DEPLOYMENT_PLAN_2026-11-26.md`

**Modified:**
- `supabase/functions/my-why-recovery-key/index.ts` (was clean at HEAD; now thin wiring)
- `lib/services/my_why_recovery_key_service.dart` (was clean at HEAD)
- `lib/services/ai_service.dart`, `lib/services/meal_service.dart`, `lib/screens/calorie_scanner_screen.dart` (all three already had your uncommitted edits; changes made on top — see §5)
- docs: `BACKEND_AUDIT_2026-11-26.md`, `CURRENT_STATE.md`, `TESTING.md`, `README.md`, `SECURITY_PRIVACY.md`

**Untouched:** the audit copies in `audit/deployed_functions/2026-11-26/`, every other
pre-existing change, `pubspec.yaml`, `pubspec.lock`, and all unreviewed functions.

## 4. Remaining limitations and open items

- Age is self-reported; consent records, verified age and entitlements do not exist yet.
- Provider retention: `store: false` is set, which does not by itself guarantee zero retention;
  OpenAI's current data-retention terms must be checked (ADR 0021).
- Rate-limit SQL, bucket policies and the wrapping-version constraint are untested against Postgres.
- Signed-URL expiry is configured (300 s) but its enforcement is Supabase Storage behavior and can
  only be verified in a real project.
- Image moderation of photos of people and real-world accuracy of nutrition estimates need
  evaluation with sample images (no paid calls were made).
- Still **NOT YET REVIEWED**: deployed `generate-training-strategy` comparison; `test`, `test2`,
  `test-gemini`, `dynamic-processor`, `rapid-worker`, `super-worker`; JWT settings of the other
  7 functions; production schema, RLS, triggers and indexes; real `meal-images` configuration;
  Gemini credential verification (ADR 0018); feature restrictions in `generate-future-self` and
  `grocery-search` (R24); medical, legal, privacy and licensing blockers (LAUNCH_SCOPE §3).

## 5. Pre-existing work preserved

- Staged patch: byte-identical before and after.
- Audit copies: hashes unchanged.
- 165 of 168 pre-existing changed/untracked files: hashes unchanged (including `pubspec.yaml`
  and `pubspec.lock`).
- The 3 files changed on top of your edits keep all your other edits; only these of your lines
  were deliberately replaced:
  - `calorie_scanner_screen.dart`: `_imageExtension` / `_imageMimeType` (extension-based, sent
    HEIC as `image/heic`) → signature detection + metadata stripping; the upload call now uses
    the stripped bytes and runs only when photo storage is enabled.
  - `ai_service.dart`: `'Authorization': 'Bearer ${SupabaseConfig.anonKey}'` → user token;
    60 s timeout → 90 s.
  - `meal_service.dart`: `cacheControl: '3600'` → `private, max-age=0, no-store`.
