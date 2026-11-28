# Production deployment and rollback plan (NOT EXECUTED)

For the local fixes in [IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md).
**Every step needs explicit owner approval at the time.** Nothing here has been run.

Open verification requirements V1–V9
([IMPLEMENTATION_REPORT §0](IMPLEMENTATION_REPORT_2026-11-26.md)) must be resolved or
explicitly accepted before the matching step. Meal-photo storage stays disabled; production AI
models stay unchanged during the initial rollout.

## 0. Preconditions

1. Owner reviews and commits the changes (owner decides how to group commits with the 89
   pre-existing changes). No agent commits or pushes without approval.
2. Finish the read-only audit items that affect these steps
   ([SUPABASE_READONLY_AUDIT_GUIDE.md](SUPABASE_READONLY_AUDIT_GUIDE.md)):
   - real `meal-images` bucket settings and storage policies;
   - `my_why_key_envelopes` constraint name, current `wrapping_version` values;
   - confirm that no other table/function named `edge_function_rate_limits` /
     `consume_edge_rate_limit` exists;
   - applied migrations list (`supabase_migrations.schema_migrations`).
3. Run the checks again on the final commit: Node tests (51), `flutter analyze`, `flutter test`.
4. Install Deno (or use CI) and run `deno check` on the three `index.ts` files — not possible
   locally today.
5. Back up: database snapshot; keep the audit copies of the currently deployed functions
   (`audit/deployed_functions/2026-11-26/`) as the rollback source.

## 1. Order and compatibility

| Step | Action | Why this order | Compatibility |
| --- | --- | --- | --- |
| 1 | Apply `202611260001_create_edge_function_rate_limits.sql` | New functions fail closed (503) without the limiter | Additive; no effect on current functions |
| 2 | Release the app update (new `ai_service.dart`, scanner, meal and My Why services) | Old `analyze-meal` ignores auth, so the new app works with it; the new function would reject old apps (anon Bearer → 401) | New app + old functions: works. Old app + new `analyze-meal`: scans fail (401) — deploy step 4 only after most users update, or accept that old builds lose the scanner |
| 3 | Deploy `todays-coach` (new) | Same request format as today | Old and new apps both work; `timeZone` is optional |
| 4 | Deploy `analyze-meal` (new) | After the app release | Default model is already the deployed `gpt-4o-mini`; do **not** set `OPENAI_MEAL_ANALYSIS_MODEL` or `OPENAI_DEFAULT_MODEL` during the initial rollout (owner decision) |
| 5 | Deploy `my-why-recovery-key` (new) | Existing envelopes stay readable (v1 unchanged, tested) | Old app: deletion without `confirm` now returns 400 (envelope stays; harmless orphan). Users whose last sign-in is older than 30 min must sign in again to recover a key on a new device |
| 6 | (Later, after review) `202611260003_my_why_wrapping_versions.sql` | Only needed before activating KEK v2 | Additive constraint relaxation |
| 7 | (Later, after bucket verification and legal/privacy sign-off) `202611260002_private_meal_images_bucket.sql` | Breaks legacy public URLs | Migrate or accept loss of legacy thumbnails first; then set `MealPhotoConfig.storeMealPhotos = true` in a new app release |

Secrets/env: no new secret is required. Optional: `OPENAI_DEFAULT_MODEL`,
`OPENAI_MEAL_ANALYSIS_MODEL`, `OPENAI_COACH_MODEL`, the `*_LIMIT` variables,
`MY_WHY_RECOVERY_REAUTH_SECONDS`, `ANALYZE_MEAL_ENABLED`. Existing
`MY_WHY_RECOVERY_KEK_BASE64` keeps working as KEK v1.

Gemini cleanup is a separate, not-executed security change and is not part of the rollout table
above. The read-only audit found that **both** deployed `test` and `test-gemini` call
`gemini-2.5-flash` using the same named `GEMINI_API_KEY` secret. Neither is required for Canada v1,
but the credential must not be revoked or removed until `test2` and the remaining deployed-only
workers have been reviewed and read-only usage/billing evidence has been collected. Any approved
cleanup must disable both connectivity-test functions, then revoke/restrict the provider key, then
remove the Supabase secret; see BACKEND_AUDIT §6i and ADR 0018. No part of that sequence has run.

Do **not** change the legacy "Verify JWT" settings during this rollout; the functions now
verify sessions themselves, so the setting can be reviewed later separately.

## 2. Verification after each step (no paid load tests)

- Function without Authorization header → 401 at gateway (unchanged).
- Function with the **anon key** as Bearer → 401 from the function (new).
- Signed-in adult: one scan works; response has `is_estimate: true`.
- Signed-in minor profile (test account): scan → 403 `adult_only_feature`; Today's Coach answer
  has no calorie/weight-loss/supplement advice.
- Rate limits: a test account exceeds the burst limit → 429 with `Retry-After`; check rows in
  `edge_function_rate_limits`.
- My Why: existing test account recovers its key after a fresh sign-in; with an old session →
  `reauthentication_required`; unknown operation → 400; no key in logs.
- Today's Coach: brief cached once per day; changing `localDate` far ahead does not create new
  rows in `daily_coach_priorities`.
- Logs: no user ids, prompts, model payloads or keys.
- Bucket (step 7 only): anonymous GET of an object → denied; other user → denied; owner signed
  URL works and stops working after 5 minutes; old public URLs return an error.

## 3. Rollback

| Component | Rollback |
| --- | --- |
| `analyze-meal`, `todays-coach`, `my-why-recovery-key` | Redeploy the exact previous source from `audit/deployed_functions/2026-11-26/<name>/index.ts` (the `my-why-recovery-key` copy equals git HEAD) |
| App release | Previous build; the new app also works with the old functions |
| Rate-limit migration | Leave in place (harmless), or `drop function public.consume_edge_rate_limit(uuid, text, integer, integer); drop table public.edge_function_rate_limits;` after rolling back the functions |
| Wrapping-version migration | Re-add `check (wrapping_version = 1)` only if no row has a higher version |
| Private bucket | Re-opening the bucket re-exposes photos; prefer fixing forward. Policies can be dropped by name |

## 4. KEK rotation runbook (future, separate approval)

1. Generate a new 32-byte key; store it as version 2 in `MY_WHY_RECOVERY_KEKS_JSON` together with
   version 1 (`{"1": "<v1>", "2": "<v2>"}`); keep `MY_WHY_RECOVERY_KEK_BASE64` until verified.
2. Apply `202611260003` first.
3. Set `MY_WHY_RECOVERY_KEK_ACTIVE_VERSION=2`: new envelopes use v2; v1 envelopes keep working.
4. Re-wrapping existing envelopes is a separate, reviewed batch job (not implemented), and v1 must
   stay available until no row uses it.
5. Never delete an old KEK while any envelope references its version.
