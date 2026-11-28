# ADR 0027: Discomfort is a simple adaptation input, not a medical feature

Status: Accepted by owner (2026-11-27). **Supersedes** the pain-management parts of
[WORKOUT_LOGGING_SPEC.md](../WORKOUT_LOGGING_SPEC.md) (2026-11-26 version), ADR 0016 rules 2, 4,
5 and 9, ADR 0022's "Severe pain auto-ends the workout", and LAUNCH_SCOPE blocker L10.

## Central behavior

> "Help the user continue safely and flexibly instead of forcing the original plan."

Workout Logging, flexibility and Adjust Plan are the main features. Discomfort or an injured
area is **one simple input** used to adapt the workout.

## Decision

When the user reports discomfort or an injured area (for example the shoulder):

1. Stop only the **current set**.
2. Show simple choices: **Make this exercise lighter** · **Replace the exercise** ·
   **Skip this exercise** · **Go to the next exercise** · **End workout**.
3. Never force a replacement, and never end the whole workout unless the user chooses to.
4. Skipping is always easy and is **not** treated as failure.
5. Remember the affected **body area** for workout adaptation.
6. Reduce or limit exercises that heavily involve that area for the rest of the workout and in
   future plan adjustments.
7. Where appropriate, reduce planned load, reps, sets or total volume.
8. Offer a different canonical exercise when a suitable alternative exists.
9. All replacements come from the canonical 412-exercise catalog.
10. Anatomy availability never controls exercise eligibility.
11. Record what the user chose, so future plans learn whether they prefer lighter work,
    replacement or skipping.
12. The user can remove the limitation or say the area feels better at any time.
13. Simple, non-medical wording; never diagnose.

Coach: knows about an active area limitation and adapts to it, but does not keep raising it,
does not run scheduled "do you still have pain?" check-ins, and does not ask medical questions.

Minimal general safety only: if the user volunteers an emergency-type symptom (for example
chest pain, trouble breathing, fainting), advise them to stop and seek appropriate help. The
existing urgent-symptom text in Today's Coach stays.

## Adjust Plan — three simple reasons

| Reason | Behavior |
| --- | --- |
| A body area hurts or is injured | Adapt the affected part only: related exercises lighter, fewer, optional or replaced; no full-plan rebuild; no repeated medical questions |
| Dislikes an exercise | Replace or skip it; remember the preference |
| Wants more focus on an area | Rebalance volume across the plan without blindly adding work ([ADR 0020](0020-focus-area-adjustment.md)) |

## Removed or simplified (from the 2026-11-26 decisions)

| Previous requirement | Now |
| --- | --- |
| Pain severity Mild / Moderate / Severe | **Removed** — no severity or numeric scoring |
| Severe pain auto-ends the workout (also offline, ADR 0022) | **Removed** — the user always chooses; only a voluntary emergency-type symptom gets stop-and-seek-help advice |
| Left / right / both side for two-sided areas | **Removed** from v1 (area only) |
| Body map UI (later) | **Removed** from scope |
| Coach check-in after N days ("Do you still have pain?") and its open timing | **Removed** — the user clears the limitation when they want |
| "Pain is the Coach's highest priority for the following days" | **Simplified** — the Coach knows the limitation but does not center the experience on it |
| Region → movement "avoid rules" approved by a qualified expert as a **launch blocker** (L10) | **Simplified** — a small, conservative area → muscles / movement-pattern mapping in code; **not** a launch blocker; a general professional content review remains welcome but does not block Workout Logging |
| Hard pain exclusions "until cleared through the approved workflow" | **Simplified** — an area limitation reduces or limits related exercises; specific exercises the user skipped or replaced are remembered as preferences; the user can clear it |
| "Pain-related replacement rules require professional medical review before launch" (ADR 0016 rule 9) | **Removed** as a gate |
| Pain events with location + severity + time | **Simplified** — `discomfort_reported` event with area and the user's choice |
| My Foundation's 10-area list | **Kept** as the simple list of areas (Knee, Ankle / Foot, Hip, Lower Back, Upper Back, Shoulder, Elbow, Wrist / Hand, Neck, Other) |
| No diagnosis; data never used for ads | **Kept** |

## Consequences

- `ExerciseAlternativeService` (ADR 0016) keeps deterministic, catalog-only ranking without an
  anatomy filter, and never forces a replacement; area limitations act as soft down-weighting /
  volume reduction instead of a medical exclusion engine.
- No new blocker for Workout Logging from pain mappings.
- ADR 0011: workouts the user ends because of discomfort are still kept out of the adherence
  failure count (they are not failures).
