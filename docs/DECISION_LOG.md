# Decision log (Canada v1)

Consolidated view of product and technical decisions as of 2026-11-27. Each line links to its
ADR, which is authoritative. ADRs 0001–0007 record decisions already encoded in the code or git
history; 0008–0026 were made by the owner on 2026-11-26; 0027 (simple discomfort adaptation)
on 2026-11-27. **None are implemented yet** unless the
ADR says so.

## Product direction

| Area | Decision | ADR |
| --- | --- | --- |
| Market | Canada only; English primary; Quebec French review pending; no hard-coded country rules | [LAUNCH_SCOPE](LAUNCH_SCOPE.md) Q9 |
| Platforms | iOS, Android, Web (Windows = development) | [PRODUCT_VISION](PRODUCT_VISION.md) |
| MVP | Foundation, Dashboard, Today's Coach, Training Plan, Exercise Library, Workout Logging, Basic Nutrition, My Why (conditional), Body Progress, safety features, Weekly AI Coach (Premium) | [0012](decisions/0012-canada-v1-mvp-scope.md) |
| Outside v1 | My Vision, Journey, Future Self, Grocery Deals, Member Offers, wearables | [0012](decisions/0012-canada-v1-mvp-scope.md), [0023](decisions/0023-wearable-debug-screen-and-v2-wearables.md) |
| Success metric | Weekly workout consistency, with safety rules for counting | [0011](decisions/0011-success-metric-weekly-consistency.md) |

## Teens, consent and safety

| Area | Decision | ADR |
| --- | --- | --- |
| Age and consent | Under 13 blocked; 13 needs verified parent consent; 14–17 independent where appropriate; re-check at 14 and 18; enforced front + back end | [0009](decisions/0009-age-and-consent-model.md) |
| Basic Nutrition | Guidance, meal log, Consumed Today, Recovery Nutrition, hydration; no deficits/calorie budgets/weight-loss/supplements for minors | [0013](decisions/0013-basic-nutrition-scope.md) |
| Coaching decisions | Deterministic engines decide; AI only explains or generates | [0005](decisions/0005-deterministic-coach-engines.md) |
| AI provider | OpenAI only in v1 (`gpt-5-mini` default, configurable server-side) | [0021](decisions/0021-openai-sole-ai-provider-v1.md) |

## Training and workouts

| Area | Decision | ADR |
| --- | --- | --- |
| Exercise catalog | Bundled 412-exercise catalog is the source of truth | [0001](decisions/0001-canonical-exercise-catalog.md) |
| Anatomy | Only the exercise's own card; "Anatomy coming soon" otherwise; 172 male cards for all users; female cards v1.x | [0002](decisions/0002-anatomy-no-substitutes.md), [0014](decisions/0014-anatomy-cards-v1.md) |
| Plan vs library | My Training personal; Exercise Library = full catalog | [0003](decisions/0003-my-training-vs-exercise-library.md) |
| Workout logging | Server event log, in-progress state on the server, online-first + encrypted offline queue | [0008](decisions/0008-workout-event-log-online-first.md), [spec](WORKOUT_LOGGING_SPEC.md) |
| Discomfort (revised 2026-11-27) | Simple adaptation input: stop the set; lighter / replace / skip / next / end; area remembered as a soft limitation the user can clear; no severity, no auto-end, no check-ins | [0027](decisions/0027-simple-discomfort-adaptation.md) |
| Effort | Easy 3 / Moderate 6 / Hard 8 / not rated NULL; optional | [0019](decisions/0019-three-word-effort-rating.md) |
| Alternatives | `ExerciseAlternativeService` from the repair scoring; safety exclusions first | [0016](decisions/0016-exercise-alternative-service.md) |
| Focus area | Rules first, AI explains; capped volume; Premium | [0020](decisions/0020-focus-area-adjustment.md) |
| Web offline | IndexedDB + WebCrypto; 14-day retention, never silent deletion | [0022](decisions/0022-web-offline-queue.md) |

## Money

| Area | Decision | ADR |
| --- | --- | --- |
| Membership | Freemium; core loop and all safety features free | [0010](decisions/0010-freemium-membership.md) |
| Billing | Monthly + annual (confirmed) | [0025](decisions/0025-premium-billing-structure.md) |
| Minors and Premium | Only with verified parent/guardian purchase approval | [0024](decisions/0024-minor-premium-purchases.md) |
| Trial | 7 days, verified adults only | [0026](decisions/0026-adult-premium-trial.md) |
| Ads and partners | Verified adults on Free only; allow/deny category lists; never influences coaching or uses health data | [0015](decisions/0015-advertising-and-commercial-partnerships.md) |

## Security and data

| Area | Decision | ADR |
| --- | --- | --- |
| Provider keys | Server-side only | [0007](decisions/0007-provider-secrets-server-side.md) |
| Gemini credential | Treat as exposed until verified; revoke if real; remove file; no automatic history rewrite. **Resolved 2026-11-27:** no key ever obtained, secret absent → revocation N/A | [0018](decisions/0018-gemini-credential-remediation.md) |
| Nutrition architecture | Performance Fuel kept; server-decided teen (no numbers) and adult (numbers + safety, optional Simple Mode) experiences; Smart Supplements adult-only after professional review; allergy safety a free launch blocker; date of birth replaces typed age; Teen Premium never unlocks adult nutrition; age-18 transition **open**. Revises 0013, 0009, 0010, 0024 | [0029](decisions/0029-nutrition-two-experience-architecture.md) |
| Single active training plan | At most one active plan per user, enforced in the database (unique partial index after production verification); new plan + days + exercises saved, old archived and new activated in one transaction; stale requests rejected; integrated with ADR 0030 locks/idempotency; existing duplicates archived (never deleted) only after verification and separate approval | [0031](decisions/0031-single-active-training-plan.md) |
| Training AI spending | Personalized AI plans, 412 catalog and model preserved; 4-week cycles generated when the user returns (no background generation); rules-first adjustments; pain substitutions free and AI-independent; rate limits, one in-flight request, idempotency; leaner prompts; **central AI budget system** (daily/monthly, per-user/feature, reservations, reconciliation, emergency switch); Free/Premium AI allowances differ but **quotas and budgets open**; `dynamic-processor`/`super-worker` kept pending DB check | [0030](decisions/0030-training-ai-spending-controls.md) |
| Teen calorie information (U11) | Calorie Magnifier + food logging kept for teens as educational tools; per-food estimates designed, off until nutrition + eating-disorder review; never budgets, remaining counters, cumulative dashboards, deficits or excess warnings; Teen Premium never bypasses. Revises 0013, 0029, 0010, 0024 | [0029](decisions/0029-nutrition-two-experience-architecture.md) |
| No Gemini in v1 | OpenAI exclusively; zero Gemini SDKs, endpoints, credentials or deployed callers; not replaced by another provider; guard test enforces it | [0028](decisions/0028-no-gemini-in-v1.md) |
| Meal photos | Private bucket, owner-only, 5-minute signed URLs; photo logging off until verified | [0017](decisions/0017-private-meal-photo-storage.md) |
| Wearables | Flag kept off; debug screen kept, unreachable | [0006](decisions/0006-wearables-feature-flag.md), [0023](decisions/0023-wearable-debug-screen-and-v2-wearables.md) |
| Stair Climber card | Excluded from publishing until a reviewed source exists | [0004](decisions/0004-exclude-duplicate-stair-climber-card.md) |

## Still open

| Item | Needs |
| --- | --- |
| Premium prices and annual discount | Owner (business) |
| AI fair-use limits and spending caps | Owner + cost data |
| Expired offline-event resolution period and final deletion | Privacy/legal review |
| MoveKit video licensing and timing | External agreement |
| Quebec French requirements | Legal review |
| "Sufficient reviewed safety and execution instructions" per exercise | Owner + expert |

## Launch blockers

The full list with status is [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) §3 (L1–L19). The most urgent
ones are:
1. Supabase access to finish the backend audit ([SUPABASE_READONLY_AUDIT_GUIDE.md](SUPABASE_READONLY_AUDIT_GUIDE.md)).
2. Recover the `todays-coach` and `analyze-meal` sources; fix `analyze-meal` authentication.
3. Commit the valid `generate-training-strategy` (HEAD holds Dart code).
4. Gemini production removal and credential verification (L8;
   [checklist](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md), owner approval needed).
5. Professional legal (L1, L2, L17, L19), training-safety (L15) and nutrition (L13) reviews.
   (L10 pain avoid rules was removed as a blocker on 2026-11-27, ADR 0027.)
6. Build workout logging, consent and age gating, account deletion and the privacy policy.
