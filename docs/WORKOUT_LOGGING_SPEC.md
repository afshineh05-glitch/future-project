# Workout logging spec (v1 core loop)

Status: **DECIDED by owner 2026-11-26** for the items marked *Owner*; implementation not
started. Roadmap: [ROADMAP.md](ROADMAP.md) Phase 3. Architecture decision:
[ADR 0008](decisions/0008-workout-event-log-online-first.md).

```
Personal plan → start workout → log sets → finish workout → analyze progress → Coach advice
```

**Central behavior (owner, 2026-11-27):** help the user continue safely and flexibly instead of
forcing the original plan. Workout Logging, flexibility and Adjust Plan are the main features;
discomfort is one simple adaptation input, not a medical feature
([ADR 0027](decisions/0027-simple-discomfort-adaptation.md), which supersedes the earlier pain
scope — see §9).

## 1. Owner decisions

| # | Decision | Choice |
| --- | --- | --- |
| D1 | Where "in progress" lives | *Owner*: **on the server**. Add an `in_progress` session state (migration); every set is saved as it happens; a session survives app close, web refresh and device change |
| D2 | How a beginner logs a set | *Owner*: **one tap + optional edit**. Reps/weight prefilled from the plan; "Done" confirms; numbers editable; weight hidden for bodyweight exercises |
| D3 | "Something hurts" option | *Owner* (revised 2026-11-27): stop only the **current set**; the user picks **lighter**, **replace**, **skip**, **next exercise** or **end workout**. Nothing is forced; no severity scale; no automatic ending (§3 A) |
| D4 | Connectivity | *Owner*: **online-first + encrypted offline queue**. Online: each set/event saved immediately. Offline: events kept on device in an encrypted queue and synced automatically. No workout may stop or be lost because of connectivity |
| D5 | Data captured | *Owner*: an event log, not just the final result (§4) |
| D6 | Teen data rules | *Owner*: transparent, minimal, with user consent; behavioral data used only to personalize the Coach; **ads never access pain, body or health data** |

## 2. Session flow

1. **Start** from Today's Coach or a plan day → server creates/updates a session with
   `status = in_progress` and `started_at`. If an `in_progress` session exists, offer **Resume**.
2. **Exercise screen**: exercise name, anatomy or "Anatomy coming soon", planned sets/reps
   (reps can be a range like "8-10" or a time like "30 sec").
3. **Log set (D2)**: one tap "Done" with prefilled reps/weight; optional edit; optional effort
   word Easy / Moderate / Hard ([ADR 0019](decisions/0019-three-word-effort-rating.md)).
   Time-based sets use a countdown timer.
4. **Rest timer** from the plan's `rest_seconds`; actual rest duration is recorded.
5. **Skip / dislike / swap** an exercise (§3 B). Skipping is one tap and is never shown as
   failure.
6. **Something hurts** (always available, low-key; §3 A).
7. **Finish**: overall feeling and difficulty → `recovery_feedback`; `status` =
   completed or partial; `completed_at`, `actual_duration_minutes`.
8. **Leaving early** = partial session; the event log records where the user left.
9. **After**: one short Coach response from deterministic engines (P2, P4). If an area
   limitation is active, the Coach takes it into account but does not center the message on it.

## 3. Adjust Plan: three simple reasons (*Owner*, revised 2026-11-27)

All replacements come **only from the 412-exercise catalog**. Missing anatomy never blocks a
choice: the exercise shows "Anatomy coming soon". The user's choices are stored so future plans
learn what they prefer. Nothing is ever forced.

### A. A body area hurts or is injured (simple adaptation)

During a workout ("Something hurts"):
1. Stop only the **current set**.
2. Ask which **area** (simple list, see below) — no severity, no side, no medical questions.
3. Offer: **Make this exercise lighter** · **Replace the exercise** · **Skip this exercise** ·
   **Go to the next exercise** · **End workout**.
4. Apply the choice; never force a replacement or end the workout unless chosen.
5. Remember the area as an **active limitation** and, for the rest of this workout, make
   exercises that heavily involve it lighter (less load, fewer reps or sets) or optional.
6. Record the choice (`lighter` / `replaced` / `skipped` / `next` / `ended`) so future plans learn
   the user's preference.
7. The user can mark the area as **feeling better** or remove the limitation at any time
   (in the workout or in Adjust Plan). No scheduled check-ins.

From Adjust Plan ("A body area hurts or is injured"): adapt only the affected part of the plan —
related exercises lighter, fewer, optional or replaced. Do not rebuild the whole plan; do not ask
repeated medical questions.

**Areas:** the 10 values already used by My Foundation's injury question (`Knee`, `Ankle / Foot`,
`Hip`, `Lower Back`, `Upper Back`, `Shoulder`, `Elbow`, `Wrist / Hand`, `Neck`, `Other`).
`Other` only records the report; it does not change exercise selection.

**Area → exercise mapping:** a small, conservative mapping in code from each area to the catalog
muscles / movement patterns that heavily involve it (for example `Shoulder` → front, side and rear
delts, rotator cuff; vertical push). Used to down-weight and reduce volume, not as a medical
exclusion list. Not a launch blocker; a general professional content review is welcome but does
not block Workout Logging.

**Safety (minimal):** never diagnose; simple non-medical wording. Only if the user voluntarily
indicates an emergency-type symptom (chest pain, trouble breathing, fainting) show the existing
stop-and-seek-help message; ending the workout is still the user's choice.

### B. Dislikes the exercise
- Replace it (catalog alternative) or skip it; optional reason.
- Replacement keeps the goal: same muscle, level, equipment and plan structure.
- Persist a `disliked` preference.

### C. Wants to focus on a specific area
- Not a single swap: rebalance **volume, number of exercises and recovery** across the plan
  for the new focus, so the plan does not break or become too heavy.
- Deterministic rebalance with capped limits, explicit user approval, future workouts only
  ([ADR 0020](decisions/0020-focus-area-adjustment.md)).

### What exists today vs. what is missing

| Need | Existing | Gap |
| --- | --- | --- |
| Adjust Plan sheet | Reasons `too_difficult`, `too_easy`, `dislike_exercise`, `missing_equipment`, `time_changed`, `physical_limitation`, `other` (`training_plan_screen.dart`) | No "focus area" reason; works on the whole plan, not mid-workout |
| Server adjust | `generate-training-plan` `mode: adjust`; prompt rules for `dislike_exercise` and `physical_limitation` ("Do not diagnose or prescribe rehabilitation") | Not callable per exercise mid-session; AI-based, so not deterministic |
| Same-purpose matching | `TrainingAnatomyRepairService.bestReplacement` scores movement pattern, body region, primary/secondary muscles, equipment, type, mechanics, difficulty; requires same pattern or a shared primary muscle | Currently filters to anatomy-ready exercises; that filter must be **removed** for this use |
| Area-aware adaptation | Catalog muscles and `movement_pattern` per exercise | Needs the small area → muscles/patterns mapping above (code, not a reviewed medical dataset); `contraindication_tags` are too generic to use |
| Progressions/regressions | Catalog fields `alternative_ids`, `regression_ids`, `progression_ids` | **Empty for all 412** |
| Preference memory | `exercise_preference_events` with signals completed, skipped, replaced, added, removed, liked, disliked, excluded | No writer; generator does not read it yet |

> **2026-11-27 (ADR 0030):** Adjust Plan reasons are handled by deterministic rules first; a simple adjustment never silently becomes a paid AI request. Pain/discomfort substitutions are free, immediate and independent of AI quotas and OpenAI availability. Next-cycle planning will use this event log (history, consistency, effort, discomfort).

> **2026-11-27 (ADR 0031):** workout sessions always reference the single active plan; plans are archived, never deleted, so `workout_sessions.plan_id` links are preserved.

## 4. Event log (*Owner*)

Events to record:
- workout start, pause, finish; partial session and where the user left
- set done, edited, skipped
- weight, reps, rest duration, RPE
- discomfort reported: body area and the user's choice (lighter / replaced / skipped / next /
  ended); area limitation set or cleared
- exercise skipped or disliked
- Adjust Plan used and its reason; suggested alternative accepted or rejected
- requested muscle focus
- online/offline at event time; sync time

Every event has: **unique `event_id`** (generated on the device), **real occurrence time**,
**session ID**, **sync status**. The server must accept the same `event_id` only once
(idempotent), so reconnecting never creates duplicates.

### Mapping to existing tables

- `workout_sessions` — one row per session (add `in_progress`; D1).
- `workout_exercise_performances` — summary per exercise (`completed_sets`,
  `perceived_difficulty`, `performed_sets` jsonb, `substituted_from_exercise_id`,
  `substitution_reason`).
- `exercise_preference_events` — dislike / exclude / replace memory.
- **New** (proposal): an append-only `workout_events` table (`event_id` unique, `user_id`,
  `session_id`, `type`, `occurred_at`, `received_at`, `payload` jsonb, owner-only RLS).
  Summaries above are derived from it. Discomfort areas live here, not in shared analytics.

## 5. Offline queue (D4)

- Queue stored on device, **encrypted**. Existing building blocks: `flutter_secure_storage`
  (keys) and `cryptography` (used by My Why AES-256-GCM).
- **Web:** IndexedDB + WebCrypto AES-GCM with non-extractable per-user/session keys, explicit
  sync states, online-only fallback when unsupported; the "Something hurts" choices work
  offline ([ADR 0022](decisions/0022-web-offline-queue.md)).
- **Retention (all platforms):** 14 days per event; reminder from day 7; at day 14 sync or
  explicit discard — never silent deletion. Final expired-event resolution period: open
  (privacy review).
- Events sent in order; retry with backoff; delete from the queue only after the server
  confirms the `event_id`.
- UI shows a small "saved" / "will sync" status; never blocks the workout.

Metric dependency: the primary success metric
([ADR 0011](decisions/0011-success-metric-weekly-consistency.md)) needs an end reason that
separates "ended because of discomfort" (never counted as failure) from other partial
sessions, and must keep `partial` distinct from `completed`. Skipped exercises are not failures.

## 6. Privacy and teen rules (D6)

- Collect only the events above; explain them in plain language at first use; consent
  required (exact consent flow: [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) L1–L2).
- Discomfort areas and other body/health data: never shared with ad or affiliate systems;
  never used for ad targeting.
- Users can view and delete their workout history (ties to account deletion, L3).

## 7. Work items (in order)

1. Migration: `in_progress` status; `workout_events` table + RLS + unique `event_id`;
   ingestion RPC that applies events idempotently and updates summaries.
2. Device event store + encrypted offline queue + sync service (with tests for duplicates,
   ordering, offline → online).
3. Session UI: start/resume, set logging, timers, finish, leave early.
4. In-workout adaptation: lighter (load/reps/sets), replace, skip, next, end — with
   `ExerciseAlternativeService` ([ADR 0016](decisions/0016-exercise-alternative-service.md),
   as narrowed by [ADR 0027](decisions/0027-simple-discomfort-adaptation.md)): catalog-only,
   no anatomy filter, deterministic, never forced.
5. Area limitation: the 10-area list, a small area → muscles/patterns mapping in code,
   "feels better / remove" action. No severity, no side, no body map, no check-ins.
6. Plan generation and Adjust Plan read active area limitations (down-weight / lighter volume)
   and remembered choices (dislikes, preference for lighter vs replace vs skip).
7. Case C focus rebalance.
8. Engines (weekly coach, adaptive training, behavior patterns, Vision, Journey) verified on
   real logged data.

## 8. Open questions

1. ~~Pain regions, severity, check-ins~~ — **superseded 2026-11-27** by
   [ADR 0027](decisions/0027-simple-discomfort-adaptation.md) (area only, user choices, no
   severity, no check-ins).
2. How much lighter is "lighter" by default (e.g. −1 set and −20 % load)? Small product tuning
   choice; a sensible default is fine until data exists.
3. Does an area limitation expire on its own, or only when the user removes it? Current default:
   only when the user removes it or marks "feels better".
4. ~~Focus rebalance~~ — decided: deterministic rules, AI explains
   ([ADR 0020](decisions/0020-focus-area-adjustment.md)); Premium; explanations by OpenAI
   ([ADR 0021](decisions/0021-openai-sole-ai-provider-v1.md)).
5. ~~RPE~~ — decided: Easy 3 / Moderate 6 / Hard 8 / not rated NULL, optional
   ([ADR 0019](decisions/0019-three-word-effort-rating.md)).
6. ~~Web offline storage and retention~~ — decided ([ADR 0022](decisions/0022-web-offline-queue.md));
   expired-event resolution period and final deletion policy open (privacy review).

## 9. Scope change log

**2026-11-27 (owner): pain scope narrowed** — see
[ADR 0027](decisions/0027-simple-discomfort-adaptation.md) for the full table. Removed: severity
scale, Severe auto-end, left/right side, body map, scheduled Coach check-ins, expert-approved
avoid rules as a launch blocker (L10), "pain is the Coach's top priority". Simplified: hard pain
exclusions → soft area limitation with lighter/fewer/optional/replaced exercises that the user
can clear; pain events → `discomfort_reported` with area + choice. Kept: My Foundation's
10-area list, catalog-only replacements, no anatomy gating, no diagnosis, no ad use of health
data, minimal emergency-symptom advice.
