# MuscleUp knowledge base

Shared project documentation for humans and coding agents (Codex via `AGENTS.md`,
Claude via `CLAUDE.md`). Everything here is grounded in code, tests, migrations,
scripts and git history as of HEAD `dffe0c0` plus the uncommitted working tree on
2026-11-26. Product intent stated by the owner in chat on 2026-11-26 is labeled
**Owner input**. Anything else not supported by evidence is marked **UNKNOWN** or **TODO**.

## Reading order (zero to hundred)

| # | Doc | Answers |
| --- | --- | --- |
| 1 | [HANDOFF.md](HANDOFF.md) | Rules for working safely in this repo; session protocol |
| 2 | [CURRENT_STATE.md](CURRENT_STATE.md) | What is built, what is uncommitted, risks, tech debt, milestones |
| 3 | [PRODUCT_VISION.md](PRODUCT_VISION.md) | Why the product exists, audience, principles, core loop (owner input + evidence) |
| 4 | [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) | What ships in v1, what is 18+ / hidden / v2, launch blockers, open decisions |
| 5 | [ROADMAP.md](ROADMAP.md) | Ordered phases from now to v2, with exit criteria |
| 5a | [WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md) | Decided design of the v1 core loop: session, sets, pain, Adjust Plan, event log, offline |
| 6 | [FEATURE_MAP.md](FEATURE_MAP.md) | Every screen and feature, navigation, how features connect |
| 7 | [ARCHITECTURE.md](ARCHITECTURE.md) | Stack, layering, state, sources of truth, caching, platforms |
| 8 | [DATA_MODEL.md](DATA_MODEL.md) | Supabase tables, RPCs, storage, edge functions, exercise catalog contracts |
| 9 | [AI_COACH.md](AI_COACH.md) | AI providers, prompts, safety rules, deterministic engines, fallbacks |
| 10 | [FEATURE_RATIONALE.md](FEATURE_RATIONALE.md) | Why key choices were made (owner input + evidence) and open questions |
| 11 | [SECURITY_PRIVACY.md](SECURITY_PRIVACY.md) | Secrets, RLS, private storage, encryption, debug tooling |
| 12 | [TESTING.md](TESTING.md) | Test strategy, exact commands, what each suite pins |
| 13 | [ANATOMY_PIPELINE.md](ANATOMY_PIPELINE.md) | Exercise anatomy art (one subsection of Training) |
| 14 | [decisions/](decisions/) | ADRs for decisions the code or history clearly encodes |
| 15 | [BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) | Read-only backend/repo audit: deployed functions, unmanaged schema, workout writers, Gemini, uncommitted changes |
| 16 | [DECISION_LOG.md](DECISION_LOG.md) | One-page summary of all decisions (ADRs 0001–0031), open items and launch blockers |
| 17 | [SUPABASE_READONLY_AUDIT_GUIDE.md](SUPABASE_READONLY_AUDIT_GUIDE.md) | Beginner guide for safely providing what the audit still needs |
| 18 | [IMPLEMENTATION_REPORT_2026-11-26.md](IMPLEMENTATION_REPORT_2026-11-26.md) | Local fixes for analyze-meal, my-why-recovery-key, todays-coach: status per finding, tests, files |
| 19 | [DEPLOYMENT_PLAN_2026-11-26.md](DEPLOYMENT_PLAN_2026-11-26.md) | Not-executed production order, compatibility checks, verification, rollback, KEK rotation |
| 20 | [GEMINI_REMOVAL_CHECKLIST_2026-11-27.md](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md) | Owner-approval checklist to reach zero Gemini dependencies in production (not executed) |
| 21 | [NUTRITION_ENGINE_PLAN_2026-11-27.md](NUTRITION_ENGINE_PLAN_2026-11-27.md) | Approved-architecture implementation plan for Performance Fuel, teen/adult experiences, allergies, Smart Supplements (not started) |
| 22 | [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md) | Training Plan AI spending: rules-first adjustments, AI gateway, budgets, cycles (not started) |
| 23 | [SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md](SINGLE_ACTIVE_PLAN_PLAN_2026-11-27.md) | One active training plan per user: DB invariant, transactional replacement, cleanup, rollback (not started) |

Pre-existing feature docs (kept as written):
[my_why_v1_privacy.md](my_why_v1_privacy.md), [journey_v2_internal_access.md](journey_v2_internal_access.md).

## Conventions

- Cite evidence as a repo path (and commit hash where useful).
- Say whether a fact comes from HEAD or from the uncommitted working tree.
- When you change a fact, a count, or a risk, update [CURRENT_STATE.md](CURRENT_STATE.md).
