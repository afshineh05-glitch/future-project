# ADR 0019: Three-word effort rating (simplified RPE)

Status: Accepted by owner (2026-11-26) for Canada v1. Not implemented. **Professional review of
progression and safety rules required before launch.**

## Scale

| Word shown | Stored value |
| --- | --- |
| Easy | 3 |
| Moderate | 6 |
| Hard | 8 |
| Skipped / not rated | `NULL` |

"Moderate" (not "Good"): the rating measures perceived **effort**, not workout quality. The
numbers are a **simplified three-level scale**, not precise RPE measurements.

## User experience

Optional; never required to finish a set or workout. Optional set-level and end-of-workout
ratings, with few prompts during workouts. Words, not numbers, in the default UI. Free for all
users. A 1–10 advanced interface may come later.

## Data

- Compatible with `workout_exercise_performances.perceived_difficulty` (`numeric`, nullable,
  `check between 1 and 10`, from `202608240001`) — **verify the deployed constraint** before
  implementation ([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md)).
- Set-level effort is distinct from overall workout effort: set level in `performed_sets`
  (jsonb) and/or the workout event log; overall effort in the session summary
  (`recovery_feedback` or a new field — TODO in the logging migration).
- Never generate a rating when the user skips.

## AI Coach rules

Effort is one input among many; use trends across several workouts; never raise intensity from
a single "Easy"; respect age, experience, recovery, Foundation restrictions and pain exclusions;
never reward excessive effort or training to failure.

## Safety

Effort is separate from pain reporting; "Hard" does not mean pain; pain rules always override
effort-based progression ([WORKOUT_LOGGING_SPEC.md](../WORKOUT_LOGGING_SPEC.md) §3 A).

## Note (2026-11-27)

"Pain exclusions" and "pain rules" in this ADR now mean the simple **area limitations** of
[ADR 0027](0027-simple-discomfort-adaptation.md): related exercises are made lighter, fewer,
optional or replaced, and the user can clear the limitation. No severity scale or medical rules.
