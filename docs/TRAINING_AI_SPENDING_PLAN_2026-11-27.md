# Training Plan AI Spending — implementation plan (2026-11-27)

Status: **Plan for owner approval. Nothing implemented, deployed, migrated or committed.**
Decision: [ADR 0030](decisions/0030-training-ai-spending-controls.md). Related: audit
[§6p](BACKEND_AUDIT_2026-11-26.md) (T2–T6), ADR 0016 (alternatives), ADR 0027 (discomfort),
ADR 0010/0024 (Premium), LAUNCH_SCOPE L15, L24.

Evidence labels: **[Deployed]** read from production function source via read-only MCP ·
**[Repo]** read in this repository · **[Local]** uncommitted local code (not in production) ·
**[Prod?]** production database state not verified (no `database` MCP access yet) ·
**[Estimate]** calculated, not measured.

---

## 1. Summary

Make every paid AI call pass through one server-side gateway (rate limit → duplicate check →
in-flight lock → budget reservation → OpenAI → usage reconciliation), move simple adjustments and
all pain substitutions to deterministic rules, keep AI for new cycles, full redesigns and
explanations, and introduce four-week cycle renewal on demand. Personalized AI plans, the
412-exercise catalog, anatomy mappings and `gpt-5-mini` stay.

## 2. Evidence: production vs repository

| Fact | Source | Notes |
| --- | --- | --- |
| `generate-training-plan` v43 behaves like HEAD (same 412-ID allowlist) | [Deployed] | Audit §6p |
| One `gpt-5-mini` call per `generate` (new plan) and per `adjust`; `generate` returns the existing active plan without AI | [Deployed] | |
| No rate limit, no in-flight lock, no idempotency, no budget | [Deployed] | T4 |
| Catalog sent twice per call (≈ 20.9k chars list + ≈ 12.3k chars schema enum) | [Deployed] measured | |
| ≈ $0.008–0.012 per generate, ≈ $0.012–0.015 per adjust | [Estimate] | `gpt-5-mini` list price $0.25 / $0.025 cached / $2.00 per 1M tokens; replace with logged `usage` |
| App timeout 75 s vs server OpenAI timeout 65 s; retries are full new requests | [Repo] + [Deployed] | |
| Possible duplicate active plans (non-atomic check) | [Deployed] code | Unique index in production: [Prod?] — Problem 3 |
| Cascade delete days/exercises on plan delete | [Prod?] | `training_*` tables are outside repo migrations (R1) |
| No cycle renewal at `cycle_end` | [Repo] + [Deployed] | Plans stay `active` indefinitely |
| `dynamic-processor`, `super-worker`: OpenAI, any signed-in user, unused by app | [Deployed] | Audit §6l; kept pending DB check |
| `edge_function_rate_limits` + `consume_edge_rate_limit` RPC | [Local] migration `202611260001`, not applied | Reusable |
| `_shared/rate_limit.ts`, `_shared/ai.ts` (timeout, controlled retry, model resolution) | [Local] | Reusable |
| `TrainingAnatomyRepairService` (muscle-based replacement scoring) | [Repo], used by the dead repair path | Reusable |
| `AdaptiveTrainingService` (`rank`, `fitToDuration`, `equipmentSubstitution`), `ExerciseProgressionService.recommend` | [Repo], tested, **not wired to any screen** | Reusable logic (Dart) |
| `exercise_preference_events` read by `adaptive_training_context_service.dart` | [Repo] | Table state [Prod?] |
| Nothing writes `workout_sessions` | [Repo] (R3) | Next-cycle history depends on Workout Logging |
| No entitlement / subscription code | [Repo] | Premium checks wait for billing |

## 3. Target request lifecycle (all AI features)

1. **Auth + age policy** (existing `_shared/auth.ts`, `_shared/policy.ts`).
2. **Emergency switch** (`AI_EMERGENCY_STOP` env or budget flag) → if on, skip to fallback.
3. **Rate limit** per user and feature (`consume_edge_rate_limit`).
4. **Idempotency:** client sends `Idempotency-Key` (UUID per user action, reused on retry).
   Same key + completed → return stored result, no charge. Same key + in progress → `409
   in_progress` with retry-after. Different key while another request is in flight → `409
   busy`.
5. **Quota** (tier allowance per cycle/period, server config) — charged once per key.
6. **Budget reservation** (atomic RPC): reserve worst-case cost (input estimate × input price +
   `max_output_tokens` × output price) against global, feature and user budgets; refuse if any
   would be exceeded → fallback.
7. **OpenAI call** with timeout, `store: false`, no automatic duplicate retries for
   non-idempotent generations (controlled retry only before any provider response).
8. **Reconcile:** record actual `usage` tokens × model price; release the unused reservation.
   Timeout/unknown outcome → keep the reservation as `unknown` (counted as spent) until
   reconciliation.
9. **Validate and save** (catalog, safety rules §9, single active plan), then mark the key
   completed with a result reference.

Shared modules: `_shared/ai_gateway.ts`, `_shared/ai_budget.ts`, `_shared/idempotency.ts`
(built once; later used by `todays-coach`, `analyze-meal`, `generate-future-self`).

## 4. Edge Function changes

| Function | Change |
| --- | --- |
| `generate-training-plan` | Route through the gateway. Modes: `generate` (first plan / next cycle), `adjust` (**deterministic** by default, by `reason_code`), `redesign` (explicit AI redesign), optional `explain`. Old app builds sending `adjust` are routed to rules — no paid call. Input validation (T2), generic errors (T8), safe logs (T9), `store: false`, minimized profile (T12), eligible-catalog filtering + single catalog copy + cache-friendly prompt order (§6). Usage logged |
| `generate-training-strategy` | Commit the deployed source first (R18); add cycle context; unchanged otherwise (no AI) |
| New `_shared/training_rules.ts` | Deterministic adjustments and substitutions (§8), server-side, AI-independent |
| `dynamic-processor`, `super-worker` | No change; decommission after DB check (ADR 0030 §9) |
| Later | Same gateway for `todays-coach`, `analyze-meal`, `generate-future-self` (R32) |

## 5. Flutter changes (preserve UI)

- `training_plan_screen.dart`:
  - Send an `Idempotency-Key` per Generate / Adjust / Redesign action; reuse it on retry.
  - Align timeouts (client waits longer than server; on timeout, re-query status with the same
    key instead of starting a new request).
  - Handle `409 in_progress/busy`, `429 rate_limited`, `quota_reached`, `ai_paused` with friendly
    messages ("Quick adjustments still work").
  - Adjust Plan sheet **unchanged**; results arrive instantly for rule-based reasons.
  - New entry "Redesign my plan with AI" (shows remaining allowance when quotas exist).
  - Cycle-end card: "Your 4 weeks are complete — start your next cycle / keep current plan".
  - Remove the AI `catalog_migration` call from the dead repair path (R5; ADR 0016).
- Workout logging (when built): pain/discomfort swaps applied on device immediately using the
  same rules (parity fixtures with the server), synced as events.

## 6. Prompt optimization (quality preserved)

| Step | Effect | Guard |
| --- | --- | --- |
| Send the catalog once (keep the strict schema enum; drop the duplicate text list or shorten it to `id: name` for eligible items only) | −20–40% input | Catalog test: every returned ID ∈ 412 |
| Filter eligible exercises server-side (equipment, location, experience, avoid list, discomfort areas, approved rules) using the **server-side catalog** (ADR 0030 pending sentence) | Smaller, more focused prompt | Minimum candidate count per muscle group; fallback to the full catalog if too few |
| Static instructions first, user data last | Prompt caching discount on repeated prefix | Measure cached tokens in `usage` |
| Minimized profile (age band, no measurements) | Less data, fewer tokens | Personalization review |
| No regeneration while a valid plan exists | Already true for `generate` | Extend to cycles |
| Record `usage` (input, cached, output, reasoning) | Real costs | Ledger (§7) |

Quality check before rollout: side-by-side plan review on fixed test profiles (no model change).

## 7. Database migrations (additive; production schema to be confirmed first)

| # | Object | Purpose | Access |
| --- | --- | --- | --- |
| S1 | `ai_model_prices` (model, input/cached/output USD per 1M, effective_from) | Model-specific pricing | Service role / admin only |
| S2 | `ai_budgets` (scope: global/feature/user-default, period: day/month, limit_usd, warn_percentages, enabled, emergency_stop) | Admin-controlled budgets | Admin only |
| S3 | `ai_usage_ledger` (user_id, feature, model, idempotency_key, status reserved/committed/released/unknown, reserved_usd, tokens, actual_usd, provider_request_id, timestamps) | Per-user/feature tracking, reconciliation | Service role only; retention policy (B8) |
| S4 | `ai_requests` (user_id, feature, idempotency_key unique, request_hash, status, result_ref, expires_at) + partial unique index `(user_id, feature) where status = 'in_progress'` | Idempotency + one in-flight request | Service role only |
| S5 | `ai_allowances` (tier, feature, period, allowance) + `ai_allowance_usage` | Server-configurable Free/Premium quotas | Service role / admin |
| S6 | RPCs `reserve_ai_budget`, `commit_ai_usage`, `release_ai_budget`, `ai_budget_status` (security definer, row locks, service role only) | Atomic reservations | Service role only |
| S7 | `training_plans`: `cycle_number`, `previous_plan_id`, `generated_by` (`ai`/`rules`), status `completed`; **one active plan per user** — designed in [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md) (ADR 0031) | Cycles, history, T5 | Depends on [Prod?] schema |
| S8 | `training_adjustments` (plan, reason, rule applied, before/after summary) — or reuse the workout event log | Audit of deterministic changes | Owner-readable |
| — | Apply local `202611260001` (`edge_function_rate_limits`) | Rate limiting | Already written [Local] |

Before writing S7/S8: run the read-only checks in audit §7a (indexes, FKs, duplicate active plans)
and confirm `training_*` columns in production.

## 8. Deterministic adjustments (rules first)

| Reason | Rule | Building block | Review |
| --- | --- | --- | --- |
| Too hard | Lower sets/reps/load or rest increase by fixed steps; simpler variation | `ExerciseProgressionService` ideas | L15 |
| Too easy | Conservative step up **only if** recovery/effort checks pass (never automatic otherwise) | Progression + effort ratings (ADR 0019) | L15 |
| Dislike exercise | Replace with same pattern/muscles; remember preference | `TrainingAnatomyRepairService` scoring, `exercise_preference_events`, ADR 0016 | — |
| Missing equipment | Filter and substitute | `AdaptiveTrainingService.equipmentSubstitution` | — |
| Time changed | Trim lower-priority accessories, keep main lifts | `AdaptiveTrainingService.fitToDuration` | L15 |
| Pain / physical limitation | ADR 0027: area → affected muscles/patterns; lighter, fewer, optional or replaced; no rebuild; free, immediate, AI-independent | Planned `ExerciseAlternativeService` | L15 (area mapping) |
| Focus area | Rebalance volume (ADR 0020) | Rules | L15 |

The Dart services hold the scoring logic today; the server needs a TypeScript equivalent (§4)
with shared JSON fixtures so app and server give identical results.

## 9. Exercise safety (AI cannot override)

Every plan — AI or rules — passes server-side validation before save: catalog IDs; avoid list;
equipment; discomfort areas (ADR 0027); teen/beginner limits once approved (audit §6g, L15);
bounds on sets, reps, rest, load. Violations are replaced deterministically or the plan is
rejected; AI output never bypasses this step.

## 10. Four-week cycle management

- `cycle_end` reached → plan shown as **complete** (still usable; history preserved).
- User returns → "Start next cycle" (or "Keep current plan").
- Next-cycle context: consistency, completed sessions, effort ratings, discomfort events,
  adjustments, preferences, goals, equipment, limitations — **depends on Workout Logging**
  (R3). Until it exists, use Foundation + adjustments + preferences.
- Difficulty never increases automatically without safety and recovery checks; until L15
  approves progression rules, next cycles **hold or reduce** difficulty only.
- One AI generation per started cycle, generated on demand; no background jobs.

## 11. Budget exhaustion and fallback

| Function | When the AI budget is exhausted / switch on |
| --- | --- |
| Existing plans, workout logging, progress, history | Unaffected |
| Rule-based adjustments, pain substitutions | Unaffected |
| New cycle | "AI planning is paused — continue your current plan" (safe default). Rule-based new-cycle generation only after professional validation (B5) |
| Redesign / explanations | Temporarily unavailable, clear message |
| Warnings | At configurable percentages (e.g. 50/80/100%) → log + admin notification (channel B4) |

Admin controls in v1: budget rows and env flags managed by the owner (no admin UI yet).

## 12. Free and Premium (quotas open)

| Capability | Free | Premium |
| --- | --- | --- |
| Personalized AI plan + next cycles | ✓ | ✓ |
| Rule-based adjustments, substitutions | ✓ unlimited (rate limits only for abuse) | ✓ |
| Pain substitutions and safety | ✓ always | ✓ always |
| AI redesigns | Allowance **open** | Larger allowance **open** |
| Advanced personalization, explanations, coaching | Basic | ✓ |
| Bypass age/safety/global budget | Never | **Never** |

No billing exists [Repo]: until it does, everyone uses the Free configuration; tier is read on the
server only.

## 13. Automated tests

- Gateway: idempotent replay returns the same result and charges once; concurrent requests →
  one runs, one gets `409`; rate limit; emergency switch; budget refusal; reservation release;
  `unknown` outcome kept reserved.
- Budget RPCs: atomicity under parallel calls (SQL tests); monthly and daily windows; per-feature
  and per-user scopes.
- `generate-training-plan`: `adjust` never calls OpenAI for rule reasons; `redesign` calls once;
  input validation; generic errors; no raw model output in logs; catalog single copy; eligible
  filtering keeps minimum candidates.
- Rules: each reason with fixtures; pain substitution works with OpenAI mocked as down; never
  increases difficulty without passing checks; Dart/TS parity fixtures.
- Safety validator rejects avoid-list, wrong equipment and discomfort-area exercises from AI output.
- Cycles: completed plan preserved; next cycle generated once per key; no generation for
  inactive users.
- Flutter: idempotency key reused on retry; friendly messages for 409/429/quota/paused; Adjust
  Plan sheet unchanged (widget test).

## 14. Professional and other reviews

| Review | Scope | Blocks |
| --- | --- | --- |
| Qualified exercise professional (L15) | Adjustment rules, progression/recovery, discomfort area mapping, teen/beginner limits, rule-based new-cycle fallback | Rules release; cycle progression |
| Privacy | Per-user usage ledger (personal data), retention | S3 retention |
| Legal/consumer (light) | Disclosing Premium AI allowances in Canada/Quebec | Premium quotas |
| Business | Budgets, quotas, margins | §15 |

## 15. Priorities

| Phase | Work | Notes |
| --- | --- | --- |
| **P0 — immediate protection** | Rate limit + one in-flight request + idempotency + emergency switch on `generate-training-plan`; input validation; aligned timeouts | Small; stops scripts and double charges |
| **P1 — budget ledger** | S1–S6, reservations, reconciliation, usage logging | Enables real cost data |
| **P2 — rules-first adjustments** | `_shared/training_rules.ts`, `adjust` → rules, safety validator | Needs L15 for final rule values |
| **P3 — prompt optimization** | Eligible filtering, single catalog, caching order | Quality comparison first |
| **P4 — four-week cycles** | S7, cycle-end UX, next-cycle context | Coordinate with Problem 3 and Workout Logging |
| **P5 — Premium allowances** | S5 with billing | After pricing decision |
| Later | Gateway for Today's Coach, Nutrition, Future Self | R32 |

## 16. Open business decisions

| # | Decision |
| --- | --- |
| B1 | Daily and monthly AI budgets (global, per feature) |
| B2 | Free and Premium AI redesign allowances (2/10 not approved) |
| B3 | What counts as a "redesign" vs a rule-based adjustment |
| B4 | Warning thresholds and who is notified, by which channel |
| B5 | New-cycle behavior when the budget is exhausted (pause vs validated rules) |
| B6 | Reconciliation source (logged `usage` only vs also OpenAI's organization usage/cost reports — requires an admin key; availability to be verified) |
| B7 | Per-user hourly/daily caps (abuse limits) |
| B8 | Retention of the usage ledger |
| ~~B9~~ | **Closed 2026-11-27:** the server-side 412-exercise catalog is authoritative for selection, eligibility, filtering and validation of all AI and rule-based plans |
| ~~B10~~ | **Closed 2026-11-27:** ADR 0027 is authoritative; no severity scale restored |
| B11 | Decommission `dynamic-processor` / `super-worker` after the DB check |
