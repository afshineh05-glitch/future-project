# Single active training plan — implementation plan (2026-11-27)

Status: **Plan for owner approval. Nothing implemented, migrated, archived, deleted, deployed or
committed.** Decision: [ADR 0031](decisions/0031-single-active-training-plan.md). Shares
infrastructure with [ADR 0030](decisions/0030-training-ai-spending-controls.md) /
[TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md).

Evidence labels: **[Deployed]** production function source (read-only MCP) · **[Repo]** this
repository · **[Prod?]** production database state, not yet verified · **[Assumption]** design
assumption to confirm.

---

## 1. Evidence

| Fact | Label |
| --- | --- |
| `generate`: check active → OpenAI (≤ 65 s) → insert `active`; no lock | [Deployed] v43 |
| `adjust`: insert `archived` → archive old → activate new (3 statements, no transaction); restores old if activation fails | [Deployed] |
| Failed save deletes the new plan and relies on cascade for days/exercises | [Deployed]; cascade [Prod?] |
| `dynamic-processor` writes plans with the same pattern; any signed-in user | [Deployed] (audit §6l) |
| App: 75 s timeout, `_isGenerating` guards one screen only, retry = new request | [Repo] |
| Readers (`training_plan_screen`, `adaptive_training_context_service`, `future_vision_service`, `recovery_nutrition_service`) take the newest active plan | [Repo] |
| `workout_sessions.plan_id`, `training_day_id` → `on delete set null`; `workout_exercise_performances.training_exercise_id` → `on delete set null` | [Repo] migration `202608240001`; applied state [Prod?] |
| `training_plans/days/exercises` columns, constraints, indexes, RLS, triggers | [Prod?] — not in any repo migration (R1) |
| Whether duplicates exist; whether clients can update `status` directly | [Prod?] |

## 2. Production verification (authorized separately)

Run the read-only queries in the Problem 3 consultation (audit §7a item 5 plus the extended
set: columns/constraints/indexes/triggers, RLS + policies, status counts, duplicate counts with
creation gaps, linked sessions, users without an active plan, orphan days/exercises). Metadata and
counts only. The results decide:

| Result | Consequence |
| --- | --- |
| 0 users with > 1 active plan | Skip cleanup (§5); go straight to the index |
| Duplicates exist | Cleanup migration prepared for separate approval |
| A unique active index already exists | Keep it; verify definition |
| Clients can update/insert `training_plans` | Tighten RLS (writes only via service role / RPC) |
| No cascade on days/exercises | The transactional RPC makes cascade unnecessary for failed saves; orphan count reported |
| Status values other than `active`/`archived` | Map in the constraint design |

## 3. Database design

### 3.1 New columns (additive) — `training_plans`
`archived_at timestamptz`, `archived_reason text` (`replaced`, `adjusted`, `cycle_completed`,
`duplicate_cleanup`), `replaced_by_plan_id uuid`, `source_request_key text` (idempotency key),
`based_on_plan_id uuid` (stale-request check). Cycle columns from ADR 0030 S7
(`cycle_number`, `previous_plan_id`, `generated_by`) can be added in the same migration.

### 3.2 Invariant
```sql
create unique index training_plans_one_active_per_user
  on public.training_plans (user_id) where status = 'active';
```
Created only after verification and (if needed) cleanup. [Assumption] table size allows a
normal (non-concurrent) build inside a migration; if large, build `concurrently` outside a
transaction.

### 3.3 Transactional RPC (service role only)
`public.replace_active_training_plan(p_user_id uuid, p_based_on_plan_id uuid, p_request_key text,
p_plan jsonb) returns uuid` — `security definer`, `set search_path = ''`, execute granted to
`service_role` only:

1. `pg_advisory_xact_lock(hashtextextended(p_user_id::text, 0))` — serializes a user's writes.
2. Idempotency: if a plan with `source_request_key = p_request_key` exists → return it.
3. Stale check: current active plan id must equal `p_based_on_plan_id` (both null for a first
   plan). Otherwise raise `stale_request` — the newer plan (including later safety adjustments)
   wins.
4. Validate payload (non-empty days, exercises present, numeric bounds; catalog IDs checked in the
   Edge Function and, optionally, against a catalog table — §3.4).
5. Insert plan (`status = 'archived'` placeholder), days, exercises.
6. Archive the old active plan (`archived_reason`, `archived_at`, `replaced_by_plan_id`).
7. Activate the new plan.
8. Commit — any error rolls back everything; the previous plan stays active.

`generate` of a first plan uses the same RPC with `p_based_on_plan_id = null`; if a plan already
exists it returns `already_active` (the Edge Function returns the existing plan, as today).

### 3.4 Catalog enforcement in the database (option)
A `canonical_exercises` table synced from the generated catalog would allow a foreign key on
`training_exercises.exercise_id`. Existing rows may contain legacy/unmatched IDs (R5), so the FK
would be `not valid` (new rows only) or a trigger. **Owner decision D3.**

### 3.5 RLS
If verification shows client write policies on `training_*`, replace them with read-only owner
policies; all writes via the RPC. Readers keep working (select policies unchanged).

## 4. Edge Function and concurrency (with ADR 0030)

- `generate-training-plan` (and the future `adjust`/`redesign` modes):
  1. ADR 0030 gateway: rate limit → idempotency key → in-flight lock → budget.
  2. Read the active plan id (`based_on`).
  3. Generate (AI) or compute (rules).
  4. Validate against the server-side catalog, anatomy mappings, equipment, exclusions, ADR 0027.
  5. Call `replace_active_training_plan`.
  6. Map errors: `stale_request` → 409 with the current plan; `already_active` → existing plan;
     idempotent replay → stored result.
- Rule-based adjustments and pain substitutions use the same RPC (fast, no AI) so they can never
  be overwritten by an older AI request (stale check).
- Legacy writers: `dynamic-processor` cannot create a second active plan once the index exists
  (its insert fails); decommission after the DB check (ADR 0030 §9).

## 5. Duplicate cleanup (only if duplicates exist; separate approval)

Deterministic per-user selection among active plans:

1. Plan with the most recent linked workout activity
   (`max(coalesce(workout_sessions.completed_at, started_at, created_at))`; columns per repo
   migration `202608240001`, production [Prod?]).
2. If none have activity: the newest by `created_at` (what all screens show today).
3. **Ambiguous** (e.g. activity on more than one plan within the same day, or equal timestamps)
   → do not change automatically; report the count for manual review.

Others → `status = 'archived'`, `archived_reason = 'duplicate_cleanup'`, `archived_at = now()`.
Nothing deleted; workout-session links untouched. A `training_plan_cleanup_log` table records
plan IDs and previous status only (no content) for rollback. Report: users affected, plans
archived, ambiguous users left — before and after counts.

## 6. Flutter changes (UI preserved)

- Idempotency key per Generate/Adjust/Redesign action, reused on retry (ADR 0030).
- On timeout: poll request status with the same key (no new paid request); show "Your plan is
  still being created…".
- Handle `409 stale_request` ("Your plan changed — showing the latest version") and `409 busy`.
- Keep showing the current plan while a replacement is generated (no empty state).
- Remove the AI `catalog_migration` call from the dead repair path (R5).
- Readers unchanged (they already pick the single active plan).

## 7. Backward compatibility

| Client | Behavior |
| --- | --- |
| Current app builds (no idempotency key) | Server assigns a per-request key; in-flight lock + index + RPC still prevent duplicates; a concurrent second request gets `409` (shown as a generic error by old builds) |
| Response shapes | Unchanged for success (`created`, `planId`, `cycleStart`…) |
| Old `adjust` calls | Routed to rules or AI per ADR 0030; saved via the RPC |

## 8. Migration sequencing

| Step | Content | Approval |
| --- | --- | --- |
| 0 | Read-only production verification (§2) | Authorized separately |
| 1 | Columns (§3.1), cleanup log table, RPC (§3.3), RLS tightening if needed | Migration approval |
| 2 | Cleanup (§5) — only if duplicates exist | **Separate approval** |
| 3 | Unique partial index (§3.2) | Migration approval |
| 4 | Deploy Edge Function using the gateway + RPC | Deployment approval |
| 5 | App update (keys, timeout polling, 409 handling) | Release |
| 6 | Decommission `dynamic-processor` / `super-worker` | After DB dependency check |

The index (3) must come after cleanup (2); the Edge Function (4) must come after the RPC (1).

## 9. Rollback

| Step | Rollback |
| --- | --- |
| Columns / log table | Leave in place (harmless) or drop |
| RPC | Redeploy previous function version (audit copy) that does not call it; drop RPC |
| Cleanup | Drop the index first, then restore statuses from `training_plan_cleanup_log` |
| Index | `drop index training_plans_one_active_per_user` |
| Edge Function | Redeploy the saved deployed version (`audit/deployed_functions/2026-11-27/generate-training-plan/`) |
| RLS tightening | Re-create the previous policies (captured during verification) |

## 10. Automated tests

- **SQL/RPC:** two concurrent replacements for one user → one succeeds, one `stale_request`; a
  failure mid-insert leaves the old plan active and no orphans; idempotent key returns the same
  plan; first-plan path; `already_active`; unique index rejects a second active row; cleanup
  selection fixtures (activity, newest, ambiguous) and no deletes.
- **Edge Function:** parallel `generate` → one OpenAI call, one plan; timeout replay returns the
  same result; stale AI result after a safety adjustment is rejected; validation rejects
  out-of-catalog, excluded, wrong-equipment and ADR 0027-conflicting exercises.
- **Static migration tests** (like existing `*_migration_test.dart`): index definition, RPC
  `security definer` + `search_path`, grants to `service_role` only, no `delete` in cleanup.
- **Flutter:** key reused on retry; timeout → status polling; 409 messages; current plan stays
  visible during replacement.

## 11. Open decisions

| # | Decision |
| --- | --- |
| D1 | Cleanup selection policy details once real numbers are known (§5) |
| D2 | How ambiguous users are resolved (manual review vs ask the user in-app) |
| D3 | Catalog foreign key / trigger in the database (§3.4) |
| D4 | Exact statuses (`completed` for finished cycles vs `archived`) — coordinate with ADR 0030 cycles |
| D5 | Retention of `training_plan_cleanup_log` |
