# ADR 0005: Deterministic engines decide; AI only words and generates

Status: Accepted (encoded in code comments and tests)

## Decision

Coaching decisions (what matters today, whether a concern exists, which mission applies,
which single action to show) are made by pure, unit-tested Dart engines. LLMs are used for
generated content (training plans, briefs, answers, Future Self images) behind edge
functions, and the app keeps a local rule-based result when AI calls fail.

## Evidence

- `proactive_coach_engine.dart` (untracked): "never asks an AI model to decide whether a concern exists".
- `today_mission_engine.dart`: "It never records completion or alters a plan."
- `behavior_pattern_learning_engine.dart`: "never changes a plan or makes a daily decision".
- `todays_coach_screen.dart`: local priority "remains available as a safe fallback".
- Tests: `unified_coach_context_test.dart`, `today_mission_engine_test.dart`,
  `proactive_coach_engine_test.dart` †, `weekly_coach_engine_test.dart`, others.

## Consequences

New coaching logic belongs in an engine with tests; AI prompts must not become the source
of decisions. UNKNOWN: what the server-side `todays-coach` function does with this context.
