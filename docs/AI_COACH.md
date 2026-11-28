# AI and coaching

MuscleUp mixes **deterministic Dart/TS engines** (decide what matters) with **LLM calls**
(write plans, briefs and answers). The code states this split in several places. Model
names and prompts change, so re-check the files before relying on details.

## 1. Providers and where they are called

| Use | Where | Provider / model | Key |
| --- | --- | --- | --- |
| Training plan generate/adjust | `supabase/functions/generate-training-plan/index.ts` | OpenAI Responses, `gpt-5-mini`, `reasoning.effort: minimal`, JSON-schema output, `max_output_tokens` 4500/5200 | `OPENAI_API_KEY` (server) |
| Future Self photo check + image | `generate-future-self/index.ts` | OpenAI `omni-moderation-latest`, `gpt-5-mini` (vision), Images edits | `OPENAI_API_KEY` |
| Today's Coach brief / priority / Q&A | client → `todays-coach` | OpenAI `omni-moderation-latest` + `gpt-5-mini` (`store: false`) — from the deployed source; not in repo ([audit §6d](BACKEND_AUDIT_2026-11-26.md)) | `OPENAI_API_KEY` (server) |
| Meal photo analysis | `lib/services/ai_service.dart` → `/functions/v1/analyze-meal` | OpenAI `gpt-4o-mini` (hard-coded, no `store: false`) — from the deployed source; not in repo ([audit §6e](BACKEND_AUDIT_2026-11-26.md)) | `OPENAI_API_KEY` (server) |
| Anatomy art (offline) | `tool/openai_anatomy_image_provider.ps1` | OpenAI image, default `gpt-image-1.5` | local env |
| ~~Gemini~~ | **Prohibited in v1** ([ADR 0028](decisions/0028-no-gemini-in-v1.md)) | `gemini_config.dart` removed from the working tree 2026-11-27; guard test `test/no_gemini_dependency_test.dart` | Only the four deployed test functions still call it; removal pending owner approval ([checklist](GEMINI_REMOVAL_CHECKLIST_2026-11-27.md)) |

No LLM call is made directly from Flutter in the code found; AI goes through edge functions.

**Owner decision (2026-11-26):** OpenAI is the **sole AI provider for Canada v1**, default
`gpt-5-mini`, model configurable on the backend; no Gemini or multi-provider gateway in v1
([ADR 0021](decisions/0021-openai-sole-ai-provider-v1.md)). Unverified until the sources of
`todays-coach` and `analyze-meal` are reviewed.

## 2. Training plan engine (two stages)

1. `generate-training-strategy` (deterministic): reads `user_foundations`, clamps training
   days to 2–6, picks day templates (Full Body A/B/C for ≤3 days; Upper/Lower/Full/Conditioning
   above), writes `training_strategy_drafts` (`status: ready`). Comment: "Circumference
   measurements are optional progress metadata, never a gate."
2. `generate-training-plan` with `use_saved_strategy: true`: prompt "You are Stage 2 of the
   MuscleUp Training Plan Engine … DO NOT redo user analysis". Without a saved strategy a
   single-stage prompt ("You are the Training Plan Generator inside MuscleUp") is used.

Prompt rules (quoted from source): respect equipment, location, injuries, restrictions and
exercises to avoid; "If pain/restriction data exists, select conservatively"; "Fitness
programming only. Do not diagnose injuries or prescribe rehabilitation."; exercises
MUST come from the canonical catalog; muscles only from 19 canonical IDs. Adjust reasons:
`too_easy`, `dislike_exercise`, `missing_equipment`, `time_changed`, `physical_limitation`
("Do not restart the user's training philosophy from scratch").

Server-side guards: schema `enum` of 412 IDs, post-check that every returned ID exists, then
plan versioning (old plan `archived`, new `active`).

### Cost controls (decided 2026-11-27, not built)

[ADR 0030](decisions/0030-training-ai-spending-controls.md): rules-first adjustments, AI only for new cycles/redesigns/explanations, idempotency, rate limits, central AI budget. Model unchanged (`gpt-5-mini`). Plan: [TRAINING_AI_SPENDING_PLAN_2026-11-27.md](TRAINING_AI_SPENDING_PLAN_2026-11-27.md).

### Plan replacement (decided 2026-11-27, not built)

[ADR 0031](decisions/0031-single-active-training-plan.md): generated or rule-adjusted plans are validated and activated in one transaction; the current plan stays active until then; one active plan per user.

## 3. Deterministic coaching engines (Dart, unit-tested)

| Engine | Stated contract (doc comments) |
| --- | --- |
| `UnifiedCoachContextEngine` | Single priority. Order: user-reported pain/fatigue → recovery caution → recorded daily decision (lighter / planned) → weekly mission → wearable insight → learned patterns → general |
| `TodayMissionEngine` | "Selects one read-only action. It never records completion or alters a plan." |
| `ProactiveCoachEngine` (untracked) | "Deterministic evidence gate. It never changes plans or missions and never asks an AI model to decide whether a concern exists." Has `safetyClass` general / recoveryAware / safetySensitive and actions that route to screens |
| `WeeklyCoachEngine` | Missions: protectRecovery, improveTrainingNightSleep, improveWorkoutConsistency, reduceActivityLoad, maintainSuccessfulBehavior; follow-up outcomes |
| `BehaviorPatternLearningEngine` | "Learns descriptive patterns only. It never changes a plan or makes a daily decision" |
| `RecoveryContextEngine` + `WearableValidationService` + `MedicalValidationLibrary` | Conservative plausibility/freshness checks; reject impossible values |
| `EndOfDayCoachEngine`, `TodayCoachRecoveryAdvisor`, `TodayWeeklyMissionAdvisor` | Evening summary; recovery and weekly guidance for Today |
| `AdaptiveTraining*`, `ExerciseProgressionService` | Progression from workout history |
| Vision engines (`vision_intelligence`, `vision_progress`, `vision_milestones`, `vision_body_progress`) | Milestones "Personalizes presentation … without changing completion, progress, or locking rules" |

`CoachDailyDecisionService`: "Call only in response to an explicit user choice."

## 4. Fallbacks and failure behavior

- Today's Coach morning brief / smart priority: on any error, logs
  "Smart Morning Brief fallback used" / "Smart Priority fallback used" and keeps the **local
  rule-based** text ("the local rule-based priority remains available as a safe fallback").
- Q&A failure: snackbar "Today's Coach could not answer" / "Could not reach Today's Coach".
- Training generation timeout: "Plan generation took too long. Your saved Foundation is safe."
- Future Self: flagged photos return "Use a photo in regular workout clothing."
- Meal analysis: `AIService` retries up to `_maxAttempts` then throws `AIServiceException`.

## 5. Owner questions

1. Both functions are deployed; please download their source (CLI or dashboard). Which models do they use?
2. ~~Gemini~~ — not in v1 (ADR 0021); credential cleanup per ADR 0018.
3. Is there a written safety policy (e.g., age limits, eating-disorder handling in nutrition,
   pain escalation) beyond the prompt lines above?
4. Should the plan generator offer only the 392 coach-selectable exercises?
