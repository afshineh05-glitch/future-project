# Roadmap

Status: **DRAFT** (2026-11-26). Order agreed with the owner in chat, with security moved
first and a teen-safety phase added. No dates: timing is UNKNOWN. Scope per feature lives in
[LAUNCH_SCOPE.md](LAUNCH_SCOPE.md); risk IDs (R#) refer to [CURRENT_STATE.md](CURRENT_STATE.md).

Phase 0 is housekeeping that protects existing work; it is the owner's call because it
touches uncommitted files.

| Phase | Goal | Blocks |
| --- | --- | --- |
| 0 | Land the 89 uncommitted changes in reviewed commits | everything |
| 1 | Security: verify/remove the Gemini credential, meal-photo privacy, analyze-meal auth | release |
| 2 | Backend reproducible: missing migrations + edge functions | 3, 6 |
| 3 | **Workout logging — the core loop** | 5, Coach/Vision/Journey learning |
| 4 | Teen safety and store requirements | release |
| 5 | Stabilize Training and AI Coach on real workout data | release quality |
| 6 | iOS, Android, Web readiness | release |
| 7 | Monetization: membership, then affiliate and ads | revenue |
| 8 | Version 2: Wearables, Journey, videos, female anatomy | — |

## Phase 0 — Protect current work (owner)

- Review and commit the uncommitted themes listed in CURRENT_STATE §1 (visual identity, release
  identity, proactive coach, measurement completion, training changes, wearables flag) in
  small commits. Agents must not do this without explicit instruction.
- R5 decided: dead repair path is removed and its scoring becomes `ExerciseAlternativeService`
  in Phase 3 ([ADR 0016](decisions/0016-exercise-alternative-service.md)).
- Exit: `git status` clean except intentional untracked items; full `flutter test` green.

## Phase 1 — Security (R4, R19, R20)

- Gemini credential: owner verifies; revoke/rotate if real; remove the unused file; enable
  GitHub secret scanning + push protection; history rewrite only with separate explicit
  approval ([ADR 0018](decisions/0018-gemini-credential-remediation.md)).
- Make `meal-images` private with signed URLs per [ADR 0017](decisions/0017-private-meal-photo-storage.md)
  (verify real state first); call `analyze-meal` with the user's session.
- Exit: no provider secret in Flutter code.

## Phase 2 — Backend reproducible (R1, R2)

- Export schema + RLS for `user_foundations`, `meal_scans`, `training_plans`,
  `training_days`, `training_exercises`, `coach_daily_history`, and bucket `meal-images`
  into migrations. Note: `202608240001` already references `training_plans` and
  `training_days` via foreign keys, so a fresh database cannot apply it today.
- Bring `todays-coach` and `analyze-meal` source into `supabase/functions/` (both deployed;
  download with the Supabase CLI or copy from the dashboard).
- Commit the valid `generate-training-strategy` (HEAD holds Dart code; R18).
- Start from the read-only SQL in [BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §7.
- Exit: a fresh Supabase project can be built from the repo; migration tests cover the new files.

## Phase 3 — Workout logging (core loop)

```
Personal plan → start workout → log sets → finish workout → analyze progress → Coach advice
```

**What already exists:** tables `workout_sessions` (`plan_id`, `training_day_id`,
`scheduled_at`, `started_at`, `completed_at`, `status` ∈ completed/partial/skipped,
planned/actual duration, `recovery_feedback` jsonb) and `workout_exercise_performances`
(`exercise_id`, planned sets, target reps, `completed_sets`, `perceived_difficulty` 1–10,
`performed_sets` jsonb, substitution fields), plus `exercise_preference_events`, all with
owner-only RLS. Readers already exist: adaptive training, weekly coach, behavior patterns,
daily activity, recovery context, Vision, Journey, End-of-Day coach.

**What is missing:** every write path and all UI.

**Decided (owner, 2026-11-26)** — full spec in [WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md),
decision record [ADR 0008](decisions/0008-workout-event-log-online-first.md):
- In-progress state on the server (new `in_progress` status); every set saved immediately.
- One-tap set logging with optional edits; weight hidden for bodyweight exercises.
- **Flexibility first (revised 2026-11-27, [ADR 0027](decisions/0027-simple-discomfort-adaptation.md)):**
  "Something hurts" stops only the current set and offers lighter / replace / skip / next /
  end. Nothing is forced; skipping is easy and never a failure. The affected area becomes a
  soft limitation (related exercises lighter, fewer, optional or replaced) that the user can
  clear. No severity scale, no automatic ending, no scheduled check-ins, no medical feature.
- Adjust Plan has three simple reasons: a body area hurts, dislike, focus area.
- Online-first with an encrypted offline queue; idempotent event log with unique `event_id`.
- Body/health data never reaches ads or affiliate systems.

New data work: a small area → muscles / movement-pattern mapping in code (not a reviewed
medical dataset and **not a launch blocker**). Catalog `alternative_ids`/`regression_ids`/
`progression_ids` are empty for all 412, so alternatives come from `ExerciseAlternativeService`
scoring.

Exit: a user can complete the full loop on mobile and web; engine tests use real logged data;
Weekly Coach and Today's Coach react to it.

## Phase 4 — Teen safety and store requirements

Covers [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) L1–L7: age gate and minimum age, parental consent
where required, in-app account deletion, privacy policy and terms, age-aware feature gating
(body photos, Future Self, calorie scanning, deficits, supplements, ads, affiliate), and
exercise-safety copy. Needs legal review for the chosen market (Q9, Q12).
Exit: store review checklists for Apple and Google pass; legal sign-off.

## Phase 5 — Stabilize Training and AI Coach

- Plan adjustments use logged data (too easy / too hard / missed sessions).
- Today's Coach: one action, no generic card repetition (P2) — audit the current screen.
- Review the `todays-coach` prompts once their source is in the repo (Phase 2) against P4/P5.
- Decide whether the plan generator offers all 412 exercises or only the 392 coach-selectable ones.
- Add missing contract tests (slug rule, Stair Climber exclusion).

## Phase 6 — iOS, Android, Web readiness

- Builds, signing and store listings for `io.muscleup.app`; web hosting and auth redirects.
- Run and fix on real devices (development so far was on Windows).
- Platform permissions for camera, microphone (My Why voice), photos; remove Windows-only
  assumptions from v1 paths; remove or justify HealthKit/Bluetooth entitlements and
  permissions not used in v1 (L16). Update `four_platform_release_contract_test.dart` † if Windows
  leaves the v1 target list.
- Exit: release candidates on all three platforms.

## Phase 7 — Monetization

Order: membership → affiliate → ads.
- Membership: freemium decided ([ADR 0010](decisions/0010-freemium-membership.md)); minors only
  with verified parent purchase approval ([ADR 0024](decisions/0024-minor-premium-purchases.md));
  monthly + annual plans ([ADR 0025](decisions/0025-premium-billing-structure.md)); still to
  decide prices, trial and AI fair-use limits; build store billing and backend entitlement
  checks that never gate safety features.
- Ads and affiliate: policy decided ([ADR 0015](decisions/0015-advertising-and-commercial-partnerships.md));
  verified adults only, contextual and limited, category allow/deny lists, never influencing
  coaching; activation after legal, privacy and supplement-safety reviews.
- Affiliate / Member Offers: adults only, clearly labeled, kept separate from guidance
  (`commerce_events` table exists).

## Phase 8 — After v1 (outside the MVP, ADR 0012)

- My Vision, Future Self, Journey, Grocery Deals, Member Offers: code kept, hidden by flags
  and backend restrictions until the owner approves them.

- Wearables: Apple Health, Apple Watch, Android Health Connect, activity/recovery insights;
  re-enable `FeatureFlags.enableWearables` only after consent, privacy, security and safety
  reviews ([ADR 0006](decisions/0006-wearables-feature-flag.md),
  [ADR 0023](decisions/0023-wearable-debug-screen-and-v2-wearables.md)).
- Journey for all users; exercise videos once MoveKit licensing exists; female anatomy cards.
