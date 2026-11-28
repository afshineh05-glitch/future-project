# ADR 0008: Workout logging uses a server event log, online-first with an encrypted offline queue

Status: Accepted by owner (2026-11-26); not implemented.

## Decision

- A workout is a server-side session that can be `in_progress`; every set and action is saved
  as it happens.
- Actions are recorded as immutable events with a device-generated unique `event_id`, real
  occurrence time, session ID and sync status. The server applies each `event_id` once.
- Offline, events wait in an encrypted on-device queue and sync automatically; the workout
  never stops or loses data.
- Pain, body and health data stay out of any ad or affiliate system.

## Why (owner)

Final results alone are not enough to understand behavior; Coach, Vision, Journey and
Progress need what happened during the session. Teens are a primary audience, so collection
must be transparent, minimal and consented.

## Consequences

- Needs a migration (`in_progress` status, `workout_events`, idempotent ingestion).
- The existing `workout_sessions` / `workout_exercise_performances` tables become summaries.
- Details: [WORKOUT_LOGGING_SPEC.md](../WORKOUT_LOGGING_SPEC.md); Web queue design and the
  **14-day offline retention** policy for all platforms: [ADR 0022](0022-web-offline-queue.md).
