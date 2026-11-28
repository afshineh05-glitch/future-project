# ADR 0031: One active training plan per user, replaced atomically

Status: Accepted by owner (2026-11-27) — architecture **E + C + D + B** from the Problem 3
consultation. Decisions only: no code, migrations, archiving, deletion, deployment, commit or
push. Production verification is authorized separately.

Plan: [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](../SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md).
Related: [ADR 0030](0030-training-ai-spending-controls.md) (request lock, idempotency),
[ADR 0027](0027-simple-discomfort-adaptation.md) (discomfort rules), audit §6p T5/T6.

## Context

- **[Deployed]** `generate-training-plan` v43 checks for an active plan, waits 30–65 s for
  OpenAI, then inserts — two requests in that window both insert an active plan. `adjust` swaps in
  three separate statements (insert archived → archive old → activate new). Deployed
  `dynamic-processor` uses the same pattern and is callable by any signed-in user.
- **[Repo]** The app times out at 75 s and retries create new requests; all four readers pick the
  newest active plan (`order created_at desc limit 1`), so duplicates are hidden, not prevented.
  `workout_sessions.plan_id` → `training_plans` is `on delete set null`, so deleting plans would
  detach history.
- **[Prod?]** Whether a uniqueness rule exists, whether duplicates exist, RLS write policies and
  cascade settings on `training_*` are unverified (tables are outside repo migrations, R1).

## Decision

### 1. Single active plan
At most **one active plan per user**, enforced **in the database** (preferably a unique partial
index on `user_id where status = 'active'`, after verifying the production schema). Frontend
protection alone is insufficient. All previous plans and workout history are preserved;
historical plans are **never deleted** to resolve duplicates.

### 2. Safe, atomic replacement
- The current plan stays active while a replacement is generated.
- The whole new plan is validated before activation: approved **server-side 412-exercise
  catalog**, anatomy mappings, equipment restrictions, exercise exclusions, ADR 0027 rules.
- Saving the plan with its days and exercises, archiving the previous plan and activating the new
  one happen in **one database transaction**; any failure rolls back and the existing plan stays
  active.
- No incomplete plans, orphaned rows or moments without an active plan.
- **Stale requests** cannot overwrite a newer plan or a later safety-related adjustment.

### 3. Concurrency (integrated with ADR 0030)
One AI training request in flight per user; server-side locking; idempotency keys;
duplicate-request protection; safe retries; after a timeout the app checks the original request's
status instead of starting another paid request; protection against multiple devices, direct API
calls and legacy functions.

### 4. Existing duplicates
First verify in production. If duplicates exist: a reviewed, deterministic selection policy
(most recent workout activity, then newest valid plan); workout-session links preserved;
redundant active plans **archived with a recorded reason**, never deleted; aggregate before/after
counts reported; ambiguous cases handled conservatively. **No cleanup without separate owner
approval.**

### 5. Preserved functionality
Personalized AI plans · four-week cycles · Adjust Plan · training history and workout-logging
relationships · progress tracking · Today's Coach integration · free pain-related adaptations and
substitutions · existing UI and branding. `dynamic-processor` and `super-worker` remain
decommissioning candidates pending dependency verification.

## Consequences

- New launch blocker L25 (single active plan + atomic replacement).
- Problem 3 work shares the request lock and idempotency tables with ADR 0030 (P0) and the cycle
  columns with ADR 0030 P4; sequencing in the plan.
