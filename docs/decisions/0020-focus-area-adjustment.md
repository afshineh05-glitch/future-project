# ADR 0020: Focus-area plan adjustment — deterministic rules first, AI explains

Status: Accepted by owner (2026-11-26). **In Canada v1, subject to backend readiness and
professional review of training volume and recovery rules.** Not implemented.

## Deterministic rebalancing engine

- Configurable limits. Proposed **maximum** for the focus area: **+1 exercise and +2 weekly
  sets** (upper limits, not targets).
- Matching reductions elsewhere without breaking minimum training balance; **total weekly
  volume does not increase**.
- Counts primary and secondary muscle involvement of compound exercises.
- Preserves workout duration, training frequency, available equipment and recovery.
- Exercise picks via `ExerciseAlternativeService` ([ADR 0016](0016-exercise-alternative-service.md)).

## Mandatory safety rules

Respect age, experience, Foundation restrictions, recovery status and pain exclusions; never
restore pain-excluded exercises automatically; safety exclusions before scoring; repeated
adjustments cannot bypass **cumulative** volume limits; no excessive focus on one muscle group;
age-appropriate limits for minors; no appearance pressure or unrealistic transformation
framing; if no valid adjustment exists, keep the current plan and explain why.

## AI role

- AI explains the **already validated** changes in beginner-friendly language; it never
  changes exercises, sets, volume or safety restrictions ([ADR 0005](0005-deterministic-coach-engines.md)).
- The explanation is written by **OpenAI**, the sole v1 provider
  ([ADR 0021](0021-openai-sole-ai-provider-v1.md)), through an authenticated edge function.
- A deterministic text explanation is the fallback when the AI is unavailable.

## User experience

Before/after comparison; shows which exercises and sets change; **explicit approval before
saving**; cancel and restore the previous plan (still subject to current safety restrictions);
completed workouts and history preserved; changes apply to **future workouts only**.

## Backend and testing

Server-side validation before saving; versioned plans with no partial updates (the existing
`training_plans.status` active/archived pattern in `generate-training-plan` is a starting
point). Tests: volume caps, cumulative adjustments, recovery spacing, equipment restrictions,
pain exclusions, no-valid-adjustment. Safety-related adjustments stay free.

## Tier (owner, 2026-11-26): Premium

Focus-area rebalancing is **advanced training plan customization** → Premium
([ADR 0010](0010-freemium-membership.md)).

- **Free:** personalized plan; pain- and dislike-related replacements; equipment, duration and
  difficulty adjustments; all safety-related plan corrections.
- **Premium:** focus-area rebalancing; advanced customization; Weekly AI Coach; other approved
  Premium features.

Rules:
- Safety adjustments are never paywalled; if a focus change is needed **for safety**, the
  safety correction is free.
- Premium never overrides age restrictions, pain exclusions, recovery requirements or
  cumulative volume caps; the rules-first architecture above stays.
- Entitlements enforced **server-side**, not only in the UI.
- No upsells during active workouts, pain reporting or safety flows.
- After cancellation/expiry: keep the last valid plan and workout history; safety corrections
  continue; new advanced customization requests need active Premium.
- No unhealthy body-image goals or excessive training, especially for minors.

## Follow-up

AI provider decided: OpenAI ([ADR 0021](0021-openai-sole-ai-provider-v1.md)).

## Note (2026-11-27)

"Pain exclusions" and "pain rules" in this ADR now mean the simple **area limitations** of
[ADR 0027](0027-simple-discomfort-adaptation.md): related exercises are made lighter, fewer,
optional or replaced, and the user can clear the limitation. No severity scale or medical rules.
