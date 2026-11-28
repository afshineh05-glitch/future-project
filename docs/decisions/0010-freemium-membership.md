# ADR 0010: Freemium membership — core loop free, advanced coaching paid

Status: Accepted by owner (2026-11-26) for Canada v1. Not implemented.

## Free tier

My Foundation · personalized training plan · Exercise Library · workout logging and history ·
Today's Coach basics · basic nutrition · basic progress tracking · pain management and **all
safety features** · safety-related exercise substitutions and plan corrections.

## Premium membership

Weekly AI Coach · advanced AI coaching and Q&A · advanced nutrition analysis · advanced
progress analytics · advanced training-plan customization and adjustments · ad-free
experience for adults.

## Mandatory rules

1. Safety features are **never paywalled**.
2. Everyone **under 18 is ad-free** regardless of membership.
3. Teen-safety restrictions apply equally to free and premium users.
4. Membership never overrides age, consent, privacy or safety restrictions
   ([ADR 0009](0009-age-and-consent-model.md)).
5. After cancellation, users keep access to their workout history and personal data.
6. Free users can complete the core fitness journey without paying.
7. Advanced AI usage may have reasonable fair-use limits.
8. No manipulative upselling, especially for minors.

## Clarification (2026-11-26)

Focus-area plan rebalancing is Premium; pain/dislike swaps and equipment, duration and
difficulty adjustments are free ([ADR 0020](0020-focus-area-adjustment.md)). No upsells during
workouts, pain reporting or safety flows; entitlements are enforced server-side.

## Still open (separate decisions)

Pricing · AI usage limits. Billing periods: monthly + annual
([ADR 0025](0025-premium-billing-structure.md), confirmed). Parental purchase
authorization for minors: [ADR 0024](0024-minor-premium-purchases.md). Adult trial:
[ADR 0026](0026-adult-premium-trial.md).

## Consequences

- Entitlement checks must live on the backend too (premium AI functions), but must never
  gate safety paths (pain stop, safe alternatives, plan corrections for safety).
- "Adjust Plan" splits: safety-related corrections stay free; advanced customization is premium.
- Store billing (App Store / Google Play / web) is part of [ROADMAP.md](../ROADMAP.md) Phase 7.

## Revised 2026-11-27 (ADR 0029)

- **Allergy protections are always free** for every user.
- Performance Fuel keeps its approved Free/Premium split for adults; Calorie Magnifier and
  advanced nutrition analysis follow the approved adult rules.
- **Premium never unlocks adult nutrition features for minors** or users with unknown adult
  eligibility (numbers, Calorie Magnifier, Smart Supplements).
- Entitlement checks are server-side and never gate nutrition safety ([ADR 0029](0029-nutrition-two-experience-architecture.md)).

## Revised 2026-11-27 (U11 — Teen calorie information)

Calorie Magnifier is available to teens as an educational tool (numbers off until review). Its
Free/Premium tier for teens follows the adult tier decision; **Premium never turns on teen
calorie numbers, budgets, totals or deficits** ([ADR 0029](0029-nutrition-two-experience-architecture.md)).

## Revised 2026-11-27 (ADR 0030)

Training AI: **Free** keeps personalized core plans, four-week cycle progression, rule-based adjustments, exercise substitutions and all essential safety. **Premium** may add AI redesigns, advanced personalization, explanations and coaching. Quotas are **open** (2 Free / 10 Premium was not approved) and server-side configurable. Premium never bypasses age restrictions, exercise safety or the global AI budget ([ADR 0030](0030-training-ai-spending-controls.md)).
