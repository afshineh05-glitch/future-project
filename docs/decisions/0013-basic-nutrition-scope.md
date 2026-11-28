# ADR 0013: Basic Nutrition for Canada v1

Status: Accepted by owner (2026-11-26). **Professional nutrition and legal review required
before launch.**

## Basic Nutrition (free)

Age-appropriate daily nutrition guidance · meal logging · Consumed Today · post-workout
Recovery Nutrition · basic hydration guidance.

## Teen safety requirements (under 18)

- No calorie-deficit targets; no numerical calorie budgets; no restrictive dieting guidance.
- No weight-loss or supplement recommendations.
- Focus on balanced nutrition, adequate energy, healthy growth, hydration and recovery.
- No food guilt, restrictive-eating language or body-image pressure.
- Never "earn food with exercise" or "compensate for eating with exercise".
- Respect food allergies and dietary restrictions.
- AI nutrition estimates are never presented as exact measurements or medical advice.

## Deferred

Meal Builder (v1.x) · Cook for Your Goal (v1.x) · Intelligent Fridge (v1.x) · Supplements
(v1.x, adults only, pending professional review) · Grocery Deals (outside v1).

## Other rules

- Calorie Magnifier and calorie-deficit features stay **adults only**.
- Advanced nutrition analysis is **Premium** ([ADR 0010](0010-freemium-membership.md)), still
  subject to age restrictions and launch readiness.
- Before enabling **photo-based meal logging**, verify the privacy and storage policies of the
  `meal-images` bucket (the app currently assumes a public bucket —
  [BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §2).

## Implementation notes (from code)

- Existing goal options in My Foundation include "Lose Fat" and "Look Better"; nutrition-engine
  handles `lose_fat`/`fat_loss`. Both need age-aware handling for under-18 users.
- Existing nutrition screen sections: Meal Builder, Consumed Today, Recovery Nutrition
  Requirements, Cook for Your Goal, Member Offers (`nutrition_home_screen.dart`); deferred
  ones must be hidden by flag and backend restriction ([ADR 0012](0012-canada-v1-mvp-scope.md)).

## Revised 2026-11-27 (ADR 0029)

Earlier text above is kept for history. Owner revisions ([ADR 0029](0029-nutrition-two-experience-architecture.md)):

- **Performance Fuel remains a core feature**, with two server-decided experiences: teen
  (13–17 and unknown eligibility; no numbers) and adult (numbers with safety controls, plus an
  optional Simple Mode).
- Teens: food-group logging, hydration, age-appropriate Recovery Nutrition, allergies and
  preferences, habit-focused AI coaching; goals limited to strength, fitness, energy, recovery and
  athletic performance (**no fat-loss/weight-loss goals**, no numeric macro targets either).
- **Supplements — revised:** "v1.x, adults only" becomes **Smart Supplements kept in the adult
  product (18+ only, frontend and backend)**, released only after dietitian, medical and Canadian
  regulatory review; if review is not done by launch, the code stays and unapproved
  recommendations are disabled in production. No automatic creatine/caffeine recommendation, no
  unreviewed personalized doses.
- **Food allergy safety is a launch blocker for everyone** and always free.
- Meal Builder, Cook for Your Goal, Intelligent Fridge and Grocery Deals remain **deferred**
  (unchanged); preserving code does not expand v1 scope.
- Exact transition at age 18: **open**.

## Revised 2026-11-27 (U11 — Teen calorie information)

Revises "Calorie Magnifier and calorie-deficit features stay adults only": **Calorie Magnifier
stays available to teens (13+) as an educational tool**; per-food/per-meal calorie **estimates**
for teens are designed but **disabled until professional nutrition and eating-disorder review**.
Unchanged for teens: no numerical calorie budgets, deficits, remaining counters, cumulative
calorie dashboards, excessive-calorie warnings or restrictive guidance
([ADR 0029](0029-nutrition-two-experience-architecture.md) U11 section).
