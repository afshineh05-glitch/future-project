# Launch scope (version 1)

Status: **DRAFT** (2026-11-26). Owner decisions are marked *Owner*. Everything marked
**DEFAULT** is a conservative placeholder chosen because the audience includes teenagers;
the owner must confirm or change it. Legal items need review by a qualified advisor —
these docs are not legal advice.

## 1. Fixed by the owner

- Platforms: **iOS, Android, Web**. Windows = development only.
- Market: **Canada only** for v1; English primary (Quebec French review pending).
- Primary audience: general, focused on **teens and beginners**.
- V1 goal: core exercise experience — training plan and coaching — on mobile and web.
- Wearables: **not in v1**; code and backend kept and completed for v2.
- Revenue: affiliate, membership, ads (timing per feature below).

## 2. Feature scope

Legend: **V1** = in launch · **V1-18+** = launch, adults only · **Hidden** = in code, off in
v1 · **V2** = after launch. *Proposed* = owner's suggested MVP, not yet final.

| Feature | Scope | Basis | Notes |
| --- | --- | --- | --- |
| Auth, sign-up, password recovery | V1 | required | Age gate, consent (ADR 0009), account deletion (§3) |
| My Foundation | V1 | *Owner* MVP (ADR 0012) | Measurements skippable for 7 days (built †) |
| Foundation step "Body Photos" | V1-18+ | **DEFAULT** | Body photos of minors are high risk; also needs separate consent (ADR 0009) |
| Dashboard | V1 | *Owner* MVP | Deferred features hidden by flags |
| Today's Coach | V1 | *Owner* MVP | Basics free; one action, no generic card repetition (P2) |
| Training plan + Exercise Library | V1 | *Owner* MVP | 412 catalog; anatomy "coming soon" where missing |
| **Workout logging and history** | **V1 (must build)** | *Owner* MVP | Core loop; not built; [WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md) |
| Flexible workout adaptation for discomfort (lighter / replace / skip / next / end) + minimal safety advice | V1, always free | *Owner* (ADR 0010, 0012, [ADR 0027](decisions/0027-simple-discomfort-adaptation.md)) | Simple adaptation input, not a medical feature; never paywalled |
| Effort rating (Easy / Moderate / Hard) | V1, free | *Owner* ([ADR 0019](decisions/0019-three-word-effort-rating.md)) | Optional |
| Focus-area plan adjustment | V1 Premium (if backend ready + reviewed) | *Owner* ([ADR 0020](decisions/0020-focus-area-adjustment.md)) | Safety-driven corrections stay free |
| Weekly AI Coach | V1 (Premium) | *Owner* (ADR 0010) | Depends on workout logging data |
| Basic Nutrition: age-appropriate guidance, meal log, Consumed Today, Recovery Nutrition, basic hydration | V1, free | *Owner* ([ADR 0013](decisions/0013-basic-nutrition-scope.md)) | Teen rules: no deficits, no calorie budgets, no weight-loss/supplement advice, no food guilt; nutrition + legal review before launch |
| Weight-loss / calorie-deficit framing | V1-18+ | *Owner* (ADR 0013) | Under 18: balanced nutrition, growth, hydration, recovery |
| Advanced nutrition analysis | V1 Premium | *Owner* (ADR 0010, 0013) | Age restrictions still apply |
| Calorie Magnifier (photo scan) | ~~V1-18+~~ **V1, 13+** (U11, 2026-11-27): teens use it as an educational tool; teen calorie numbers off until professional review | **DEFAULT** (owner: keep existing rules) | Needs `analyze-meal` source (R2) and user-session auth (R19) |
| Meal Builder, Cook for Your Goal | v1.x | *Owner* (ADR 0013) | Hidden by flag + backend restriction |
| ~~Supplements~~ → **Smart Supplements** | ~~v1.x, adults only~~ **Kept in the adult product (18+, frontend + backend); public release only after dietitian, medical and Canadian regulatory review — otherwise unapproved recommendations stay disabled in production** | *Owner* (ADR 0013, revised by [ADR 0029](decisions/0029-nutrition-two-experience-architecture.md)) | Revised 2026-11-27 |
| Intelligent Fridge | v1.x | *Owner* (ADR 0013) | Grocery Deals stay outside v1 |
| Photo-based meal logging | Disabled until verified | *Owner* ([ADR 0017](decisions/0017-private-meal-photo-storage.md)) | Private bucket, 5-min signed URLs, metadata stripping, user retention control; manual logging stays available |
| Grocery Deals / Member Offers | **Out of v1** | *Owner* (ADR 0012) | Flag + backend restriction |
| My Why | V1, conditional | *Owner* (ADR 0012) | Must pass encryption/privacy/voice/recovery-key/deletion reviews, else v1.x |
| Body Progress | V1 | *Owner* MVP | Age-appropriate safeguards; no body-image pressure; photos 18+ (DEFAULT) |
| My Vision | **Out of v1** | *Owner* (ADR 0012) | Code kept; hidden |
| Future Self AI image | **Out of v1** | *Owner* (ADR 0012) | Code kept; hidden |
| Journey | **Out of v1** | *Owner* (ADR 0012) | Stays behind `internal_feature_access` |
| Exercise videos (MoveKit) | Out until commercial license confirmed | *Owner* (ADR 0012) | `exercise-video` is a placeholder; all `pending_license` |
| Female anatomy art | v1.x (not a launch blocker) | *Owner* ([ADR 0014](decisions/0014-anatomy-cards-v1.md)) | v1 shows the 172 reviewed male cards to all users as exercise references |
| Wearables / Apple Health / BLE | **Out of v1** (v2) | *Owner* ([ADR 0023](decisions/0023-wearable-debug-screen-and-v2-wearables.md)) | Keep `FeatureFlags.enableWearables = false`; no health permissions or data in v1; debug screen kept, unreachable |
| Membership (freemium) | V1 | *Owner* (ADR 0010, [ADR 0025](decisions/0025-premium-billing-structure.md)) | Monthly + annual plans; prices, trial and AI limits open |
| Premium for ages 13–17 | Disabled until verified parent-approval mechanism | *Owner* ([ADR 0024](decisions/0024-minor-premium-purchases.md)) | Ask to Buy / Family Link / parent web checkout to evaluate |
| 7-day Premium trial (verified adults only) | Disabled until billing, entitlement, privacy and legal checks pass | *Owner* ([ADR 0026](decisions/0026-adult-premium-trial.md)) | No trials for minors or unverified age |
| Ads | Outside v1 launch scope; verified adult free tier only | *Owner* ([ADR 0015](decisions/0015-advertising-and-commercial-partnerships.md)) | Contextual, limited; never in workouts/pain/onboarding/nutrition logging; legal + privacy + supplement-safety review first |
| Affiliate / partner offers | Outside v1 launch scope; adults only | *Owner* (ADR 0015) | Disclosed; never influences coaching; never targeted with health data |

## 3. Launch requirements (not features, but blockers)

| # | Requirement | Why | Status |
| --- | --- | --- | --- |
| L1 | Minimum age **13+** + age gate at sign-up (under-13 blocked); 13–17 get the teen-safe feature set | Owner decision 2026-11-26; final legal confirmation pending | Not built |
| L2 | Age-based consent model ([ADR 0009](decisions/0009-age-and-consent-model.md)): under 13 blocked; 13 = verified parent/guardian consent before activation; 14–17 independent consent only where legally appropriate; 18+ adult; separate consent for sensitive data/AI features; withdrawal; re-check at 14 and 18; enforced in frontend **and** backend | Owner decision 2026-11-26; **professional legal review is a mandatory launch blocker** | Not built |
| L11 | Quebec French-language review | Owner decision (Canada launch) | Not started |
| L12 | Country rules configurable, not hard-coded | Owner: future international expansion | Not designed |
| L13 | Professional nutrition review of teen nutrition rules and copy | Owner (ADR 0013) | Not started |
| L14 | Meal-photo storage verified (private, signed URLs, deletion, consent) — blocks **photo logging only** | Owner (ADR 0017) | Not started; bucket state unverified |
| L15 | Professional review of effort-based progression, focus-area volume and recovery rules | Owner (ADR 0019, ADR 0020) | Not started |
| L16 | Remove or justify unused health/Bluetooth permissions and entitlements for v1 (HealthKit is in the iOS **Release** entitlements) | Owner ([ADR 0023](decisions/0023-wearable-debug-screen-and-v2-wearables.md)); store review | Not started |
| L17 | Minor subscription compliance (Canada/Quebec consumer law, Apple/Google billing rules, lifecycle review) — blocks **minor Premium only** | Owner ([ADR 0024](decisions/0024-minor-premium-purchases.md)) | Not started |
| L18 | Offline queue: privacy/legal review of 14-day retention and the expired-event resolution + final deletion policy | Owner ([ADR 0022](decisions/0022-web-offline-queue.md)) | Policy partly decided; review not started |
| L19 | Free-trial compliance: Canada/Quebec auto-renewal and trial rules, Apple/Google policies, reminder + cancellation validation — blocks **trial only** | Owner ([ADR 0026](decisions/0026-adult-premium-trial.md)) | Not started |
| L20 | **Food allergy safety** for all users: Canadian priority allergens + user-defined, allergy vs intolerance vs preference, catalog tags fixed, "Other" honoured, conservative unknown-ingredient handling, no allergen-free guarantees | Owner ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md)) | Decided; not implemented |
| L21 | **Server-side age enforcement for nutrition** (date of birth, unknown → teen-safe; strategies, logs, cached targets, `analyze-meal`, `todays-coach`, Smart Supplements) | Owner ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md), ADR 0009) | Decided; not implemented |
| L22 | **Teen Performance Fuel experience** (food-group logging, no numbers, safe goals) and adult calculation safety review with professional sign-off | Owner ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md); review via L13) | Decided; not implemented |
| L23 | Teen per-food calorie estimates (U11): dietitian + eating-disorder specialist approval — blocks **activation of teen calorie numbers only**; scanning and non-numerical guidance can ship without it | Owner ([ADR 0029](decisions/0029-nutrition-two-experience-architecture.md)) | Designed; disabled |
| L24 | AI spending protection: server-side rate limits, one in-flight request, idempotency, central AI budget (reservations, reconciliation, emergency switch) for every paid AI feature; rules-first training adjustments with pain substitutions independent of AI | Owner ([ADR 0030](decisions/0030-training-ai-spending-controls.md)) | Decided; not implemented; budgets/quotas open |
| L25 | One active training plan per user enforced in the database; atomic plan replacement (no partial plans, no gap without an active plan, stale requests rejected); duplicates resolved by archiving only | Owner ([ADR 0031](decisions/0031-single-active-training-plan.md)) | Decided; not implemented |
| L3 | In-app account deletion | Required by Apple App Store for apps with account creation | Not built (grep) |
| L4 | Privacy policy + terms, linked in app and store listing | Store requirement; sensitive health/body data | Not built (grep) |
| L5 | Age-aware feature gating (§2 "18+" rows) | Teen safety | Not built |
| L6 | Exercise-safety copy: simple, non-medical wording; the user chooses how to continue; emergency-type symptoms → stop and seek help | P4/P5, ADR 0027 | Partly in prompts/engines |
| L7 | Ads/affiliate policy decided (ADR 0015); legal, privacy and supplement-safety reviews before activation | Owner | Policy decided; reviews not started (not a v1 blocker unless ads ship in v1) |
| L8 | Zero Gemini dependencies: four test functions removed (after database-side callers are verified), client config file removed (committed), GitHub secret scanning on. Secret already absent and no key ever obtained (owner, 2026-11-27) → revocation N/A | R4, R30, [ADR 0018](decisions/0018-gemini-credential-remediation.md), [ADR 0028](decisions/0028-no-gemini-in-v1.md) | Open. Local file removed + guard test (uncommitted); production steps await approval ([checklist](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md)) |
| L9 | Backend reproducible from repo (missing migrations + functions) | R1, R2 | Not done |
| ~~L10~~ | ~~Pain avoid rules approved by a qualified expert~~ — **removed as a launch blocker 2026-11-27** ([ADR 0027](decisions/0027-simple-discomfort-adaptation.md)). Replaced by a small area → muscles/patterns mapping in code; an optional general content review does not block Workout Logging | Owner | Not a blocker |

## 4. Open decisions (owner questions with current defaults)

| # | Question | Current default |
| --- | --- | --- |
| Q1 | Exact MVP list | **Decided** ([ADR 0012](decisions/0012-canada-v1-mvp-scope.md)); do not expand without owner approval |
| Q2 | Journey in v1? | **Decided: out of v1** (ADR 0012) |
| Q3 | My Vision / Future Self at launch? | **Decided: both out of v1** (ADR 0012) |
| Q4 | Grocery Deals and Member Offers from day one? | **Decided: out of v1** (ADR 0012) |
| Q5 | Female anatomy for v1? | **Decided: v1.x**, not a launch blocker ([ADR 0014](decisions/0014-anatomy-cards-v1.md)) |
| Q6 | MoveKit videos: when and under which license? | **Decided:** not published without confirmed commercial licensing (ADR 0012); timing open |
| Q7 | Ads policy | **Decided** ([ADR 0010](decisions/0010-freemium-membership.md), [ADR 0015](decisions/0015-advertising-and-commercial-partnerships.md)) |
| Q8 | Membership | **Decided:** freemium, core loop free ([ADR 0010](decisions/0010-freemium-membership.md)). Open: pricing, billing periods, AI usage limits, parental purchase authorization |
| Q9 | Launch market | **Decided (owner, 2026-11-26): Canada only for v1.** Architecture must allow later international expansion without hard-coded country rules. English primary; review French requirements for Quebec before launch. Legal review needed: PIPEDA, provincial privacy laws, Quebec Law 25, children's privacy. Legal compliance is **not complete** until professional review is finished |
| Q10 | Languages | **English primary** (owner, with Canada launch); Quebec French requirements under review (L11); other languages UNKNOWN. UI strings are English today with no localization framework |
| Q11 | Success metric | **Decided:** weekly workout consistency ([ADR 0011](decisions/0011-success-metric-weekly-consistency.md)); exact events/calculations TODO before implementation |
| Q12 | Minimum age, parental consent, teen ad policy | **Decided:** 13+; parental consent under 14 ([ADR 0009](decisions/0009-age-and-consent-model.md)); legal review pending. Teen ad policy → Q7 |
| Q13 | Workout logging experience | **Decided** — [WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md) (sub-questions open there §8) |
| Q14 | What exactly is "Basic Nutrition" in v1? | **Decided** ([ADR 0013](decisions/0013-basic-nutrition-scope.md)) |
