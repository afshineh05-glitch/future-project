# Product vision

Two sources, kept apart on purpose:
- **Owner input (2026-11-26)** — product decisions stated by the project owner in chat.
  These are authoritative intent even where the code does not show them yet.
- **Evidence in the repo** — what the app and its code already show.

Where the two differ, the gap is a roadmap item ([ROADMAP.md](ROADMAP.md)).

## 1. Purpose (owner input)

MuscleUp is not just a workout plan. It is a **personal companion for building exercise,
nutrition and lifestyle habits, and the motivation behind them** — especially for
**teenagers and people who don't know where to start exercising**. The audience is general,
but beginners and teens are the primary focus.

The app learns the user's real situation from **My Foundation** and gives **simple,
personal, doable guidance**. It must not overwhelm users with charts and data. Design must
be **simple, guided and low-risk** for beginners.

## 2. Product principles

| # | Principle | Source |
| --- | --- | --- |
| P1 | My Foundation is the center of understanding the user: goal, body, lifestyle, nutrition, measurements, progress photos | Owner; `my_foundation_screen.dart` 8 steps |
| P2 | Today's Coach gives one daily direction and a concrete action; it must not repeat the generic Training / Hydration / Recovery / Nutrition cards | Owner; `TodayMissionEngine` "Selects one read-only action" |
| P3 | Training plans are truly personal and use only valid catalog exercises | Owner; [ADR 0001](decisions/0001-canonical-exercise-catalog.md) |
| P4 | AI makes no medical or high-risk decisions. Deterministic engines decide; AI explains and motivates | Owner; [ADR 0005](decisions/0005-deterministic-coach-engines.md) |
| P5 | The user's own feeling, pain and fatigue outrank watch or plan data | Owner; `UnifiedCoachContextEngine` |
| P6 | Measurements can be skipped: no fake values, 7 days to complete, the app stays open, only measurement-dependent features are limited | Owner; `measurement_completion_service.dart` † (`completionWindow` 7 days), Body Progress gate in `intelligent_coach_screen.dart` |
| P7 | Nutrition is part of overall coaching, not a separate app (goal/plan, meal log, calorie scan, food suggestions, Fridge and grocery deals) | Owner; Nutrition screens |
| P8 | My Vision, Future Self and My Why build motivation and the user's future identity | Owner; Vision screens |
| P9 | My Why is private and encrypted on the device | Owner; [my_why_v1_privacy.md](my_why_v1_privacy.md) |
| P10 | Body Progress tracks real body change, not just weight | Owner; `body_progress_checks`, 21-day cycle |
| P11 | Anatomy shows only the correct image for that exact exercise; wrong substitutes are forbidden | Owner; [ADR 0002](decisions/0002-anatomy-no-substitutes.md) |
| P12 | Wearables are kept, not deleted; completed for version 2 | Owner; [ADR 0006](decisions/0006-wearables-feature-flag.md) |
| P13 | Journey is limited for now but part of the long-term product | Owner; `internal_feature_access` gate |
| P14 | Teens are a primary audience, so privacy, age limits, exercise-advice safety and age-appropriate ads are product requirements | Owner |

## 3. Business and platforms (owner input)

- **Revenue:** mixed — affiliate marketing, membership/subscription, advertising.
  Code evidence: `commerce_events` table, "Member Offers — Optional savings, separate from
  nutrition guidance". No membership or ad code exists yet.
- **Version 1 market:** Canada only; English primary; Quebec French requirements to be
  reviewed; built so other countries can be added later without hard-coded rules.
- **Version 1 platforms:** iOS, Android, Web. Windows is the development environment, not a
  v1 target (the untracked release contract test currently also asserts Windows).
- **Version 1 goal:** the core exercise experience — training plan and coaching — on mobile
  and web. Wearables (e.g. Apple Watch) move to version 2.

## 4. The core loop (owner input)

```
Personal plan → start workout → log sets → finish workout → analyze progress → Coach advice
```

This loop is **not built yet**: no app code writes `workout_sessions` or
`workout_exercise_performances` (see [CURRENT_STATE.md](CURRENT_STATE.md) R3). Until it
exists, Coach, Vision, Journey and Progress cannot learn from real behavior. It is the top
product priority of version 1 ([ROADMAP.md](ROADMAP.md) Phase 3,
[WORKOUT_LOGGING_SPEC.md](WORKOUT_LOGGING_SPEC.md)).

## 5. User journeys

1. **First run:** Welcome ("Trust your belief. Let your actions bring it to life.") → sign up
   → My Foundation (About You, Your Goal, Body Details, Lifestyle, Nutrition, Measurements —
   skippable for 7 days, Body Photos, Finish) → Dashboard.
2. **Daily loop:** Dashboard → Today's Coach → one action → workout or nutrition step →
   (planned) log workout → Coach reacts.
3. **Training:** generate plan → see today's session → (planned) do and log it → adjust plan.
4. **Nutrition:** targets → meal log / calorie scan → food suggestions → Fridge and deals.
5. **Motivation:** My Vision → milestones, Future Self, My Why.
6. **Progress:** Body Progress check every 21 days; measurements.

## 6. Open product decisions

Tracked with conservative defaults in [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) §4. Still open:
MoveKit licensing timing; membership pricing, billing periods, AI fair-use limits and
parental purchase authorization. MVP scope is fixed in
[ADR 0012](decisions/0012-canada-v1-mvp-scope.md) — My Vision, Future Self, Journey, Grocery
Deals, Member Offers and wearables are outside v1. Ads and partnerships:
[ADR 0015](decisions/0015-advertising-and-commercial-partnerships.md). (Decided: launch market, primary
language, workout logging UX, minimum age 13+ and consent model
[ADR 0009](decisions/0009-age-and-consent-model.md), freemium membership
[ADR 0010](decisions/0010-freemium-membership.md), success metric
[ADR 0011](decisions/0011-success-metric-weekly-consistency.md).)
