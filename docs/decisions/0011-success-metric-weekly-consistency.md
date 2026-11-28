# ADR 0011: Primary success metric — weekly workout consistency

Status: Accepted by owner (2026-11-26) for Canada v1. Calculation spec and analytics events
are **TODO before implementation**.

## Primary metrics

- **Weekly Workout Adherence** = completed planned workouts ÷ eligible planned workouts.
- **Consecutive active weeks** with at least one valid logged workout.

## Secondary metrics

First workout completion · Day-1 / Day-7 / Day-30 retention · training plan adherence ·
AI Coach engagement · daily and weekly active users · premium conversion among eligible adults.

## Safety and measurement rules

1. Never penalize scheduled rest days.
2. Workouts the user ends because of discomfort or for safety reasons are
   **excluded** from adherence and tracked separately.
3. Partial workouts are kept as `partial`, never counted as completed.
4. No reward for excessive training or workouts beyond safe recommendations.
5. No guilt-based notifications, competitive streak pressure or manipulative engagement
   mechanics — especially for minors.
6. A week with no eligible planned workouts is **not** a failed week.
7. Revenue and engagement metrics never override user safety.

## Dependencies

- Reliable workout logging ([WORKOUT_LOGGING_SPEC.md](../WORKOUT_LOGGING_SPEC.md)) and backend
  verification ([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md)).

## To define before implementation

- Exact analytics events (likely derived from the workout event log), calculation rules
  (week boundaries/time zone, what makes a workout "eligible" and "valid"), and required
  database fields (e.g. a cancellation reason distinguishing safety cancellations).
- Teen-appropriate analytics consent ([ADR 0009](0009-age-and-consent-model.md)).
