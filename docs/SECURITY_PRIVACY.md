# Security and privacy

Evidence-based assumptions. **Never print, copy, or commit secret values.**

## Secrets

| Location | Contents | Notes |
| --- | --- | --- |
| `lib/config/supabase_config.dart` | `url`, `anonKey` | Publishable by design; tracked in git; modified in working tree |
| ~~`lib/config/gemini_config.dart`~~ | `apiKey` | **Deleted from the working tree 2026-11-27** (uncommitted); still in git history since `6550f25` (pushed). Value is not Google API-key format → not a confirmed exposure, but the owner still verifies. Gemini is prohibited in v1 ([ADR 0028](decisions/0028-no-gemini-in-v1.md), [ADR 0018](decisions/0018-gemini-credential-remediation.md)) |
| Supabase secret `GEMINI_API_KEY` | — | **Absent** (owner confirmed 2026-11-27; no Gemini key ever obtained). The four test functions that read it cannot reach Gemini; deletion pending database-side check ([checklist](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md)) |
| Supabase function env | `OPENAI_API_KEY`, `SERPER_API_KEY`, `GOOGLE_MAPS_API_KEY`, `PEXELS_API_KEY`, `PIXABAY_API_KEY`, `SPOONACULAR_API_KEY`, `MOVEKIT_API_KEY`, `INGREDIENT_IMAGE_REFRESH_KEY`, `SUPABASE_SERVICE_ROLE_KEY` | Server-side only. `serper_grocery_search_provider.dart`: "Keeps Serper credentials … behind the Edge Function" |
| Windows env `INGREDIENT_IMAGE_REFRESH_KEY` | read by `lib/debug/ingredient_image_refresh_key_windows.dart` | Comment: "TEMP DEBUG CURATOR - REMOVE AFTER IMAGE LIBRARY IS APPROVED" |

Spoonacular test function comment: "Never log `url`, because it contains the server-side secret."

## Access control

- All 27 repo-created tables enable RLS; policies use `auth.uid()` ownership. `food_visuals`
  has RLS with no policies (service role only). `internal_feature_access`: users read only
  their own row; grants are made via SQL/service role
  ([journey_v2_internal_access.md](journey_v2_internal_access.md)).
- Security-definer functions: `archive_legacy_my_why_and_start_v2` and
  `claim_grocery_search_request` (rate limiting).
- Edge functions authenticate the caller with `auth.getUser` (all except the placeholder
  `exercise-video`) and use a service-role client for writes. CORS is `*` in each function.
- `grocery-search` has security tests (`logic_test.ts`, `test/grocery_search_edge_security_test.dart`),
  including redirect allow-listing, plus DB rate limiting.
- UNKNOWN: RLS/policies for tables created outside the repo (`user_foundations`,
  `meal_scans`, `training_*`, `coach_daily_history`) and for the `meal-images` bucket.
  Read-only SQL to answer this: [BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §7.
- `meal-images`: the app uses `getPublicUrl`, so it assumes a **public** bucket; meal photos
  would be readable by anyone with the URL. **Decided:** private bucket, owner-only policies,
  5-minute signed URLs, metadata stripping, user retention control; photo logging disabled
  until verified ([ADR 0017](decisions/0017-private-meal-photo-storage.md)).
- `ai_service.dart` (HEAD and working tree) calls `analyze-meal` with the **anon key** as
  Bearer instead of the user's session; the deployed function has no user authentication at all
  ([audit §6e](BACKEND_AUDIT_2026-11-26.md)).

## Sensitive personal data

- Profile (`user_foundations`): age, body data, injuries/pain notes, lifestyle, body photos step.
- Body progress, measurements, wearable health data, meal photos, Future Self photos.
- **My Why:** AES-256-GCM client-side encryption, key in `flutter_secure_storage`, private
  bucket, no signed/public URLs; recovery-key envelope via `my-why-recovery-key`. Limits
  documented in [my_why_v1_privacy.md](my_why_v1_privacy.md) (service role bypasses RLS;
  device-bound key unless recovery is set up).
- Future Self validation prompt: "Do not identify the person or infer health, ethnicity,
  attractiveness, or medical conditions." Moderation rejects sexual content.
- BLE devices stored in secure storage; only the standard Bluetooth Heart Rate Service is
  supported ("Proprietary device protocols belong in separate adapters").

## Local security fixes (2026-11-26, not deployed)

`analyze-meal`, `my-why-recovery-key` and `todays-coach` now verify user sessions in code, use
atomic per-user rate limits, bounded inputs, safe logs and no-store responses; meal photos are
metadata-stripped and kept off storage until the private bucket is verified. Details and limits:
[IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md).

## Unused deployed functions (audit 2026-11-27)

Six deployed functions are not used by the app: four Gemini connectivity tests callable with the
public anon key (`test`, `test2`, `test-gemini`, `rapid-worker`) and two old duplicates callable by
any signed-in user (`dynamic-processor`, `super-worker`; OpenAI spend, off-catalog plans, full
profile data sent to the AI and logged). All six are decommissioning candidates (audit §6l–§6m,
ADR 0018); nothing has been disabled yet. Since `GEMINI_API_KEY` is absent, the four Gemini tests cannot reach Gemini; their deletion waits for the database-side caller check (audit §7a). `test-spoonacular-food-images` is a further unused test function (audit §6q).

Audit 2026-11-27 (§6p–§6q): the main open backend risks are unlimited AI spend in `generate-future-self` and `generate-training-plan`, shared image-cache poisoning in `resolve-food-image`, adult nutrition formulas for teens in `nutrition-engine`, and raw errors or model output in logs and responses.

## Nutrition age and allergy safety (decided 2026-11-27, not built)

[ADR 0029](decisions/0029-nutrition-two-experience-architecture.md): age eligibility from a server-side date of birth (self-declared, not verified identity; unknown → teen-safe); age rules enforced in Edge Functions **and** database policies, including cached `nutrition_strategies` rows readable today through RLS without an age condition; Smart Supplements adult-only and disabled until reviewed; allergy protection free and a launch blocker; minimal storage of medical information. U11: teens keep Calorie Magnifier (meal photos of minors → photo storage stays off until verified, ADR 0017; age-13 parental consent per ADR 0009); calorie numbers for teens are removed **server-side** until review. Plan: [NUTRITION_ENGINE_PLAN_2026-11-27.md](NUTRITION_ENGINE_PLAN_2026-11-27.md).

## AI spending and abuse protection (decided 2026-11-27, not built)

[ADR 0030](decisions/0030-training-ai-spending-controls.md): every paid AI call goes through server-side rate limits, one in-flight request per user, idempotency keys and an atomic budget reservation in a central AI budget ledger (per user, per feature, per model price), reconciled with actual token usage; administrators set daily/monthly budgets and an emergency switch. Today none of this exists in production: `generate-training-plan`, `generate-future-self`, `dynamic-processor` and `super-worker` have no limits (audit §6l, §6p, §6q). Plan: [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md).

## Training plan integrity (decided 2026-11-27, not built)

[ADR 0031](decisions/0031-single-active-training-plan.md): plan writes only through a service-role transactional function (`replace_active_training_plan`) with a per-user lock and stale-request check; a unique partial index enforces one active plan; client write access to `training_*` is removed if production policies allow it (to be verified). Duplicate cleanup archives with a recorded reason and never deletes history. Plan: [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md).

## Offline workout queue (decided, not built)

Encrypted on device (secure storage on mobile; IndexedDB + WebCrypto on Web), isolated per user,
minimal data, never photos or journal content, 14-day retention with no silent deletion
([ADR 0022](decisions/0022-web-offline-queue.md)). Final expired-event deletion policy: open.

## Debug-only surfaces

- `IngredientImageCuratorScreen` is shown only under `kDebugMode` (Intelligent Fridge).
- `WearableDebugScreen` and `lib/debug/` exist; `WearableDebugScreen` is not routed.

## Owner questions

1. ~~Gemini plan~~ — decided ([ADR 0018](decisions/0018-gemini-credential-remediation.md)); owner verification pending.
2. Where are the RLS policies for `user_foundations`, `meal_scans`, `training_*`?
3. Is there a privacy policy, data-retention rule or account-deletion flow? A grep of `lib/`
   for account deletion / privacy policy / terms found none.
4. Should CORS be narrowed for production?
