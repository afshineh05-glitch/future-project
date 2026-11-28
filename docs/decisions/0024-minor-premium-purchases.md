# ADR 0024: Premium for ages 13–17 only with verified parent/guardian purchase approval

Status: Accepted by owner (2026-11-26). Documentation only. **Minor Premium purchasing stays
disabled until a compliant approval mechanism is verified.**

## Eligibility

| Age | Premium |
| --- | --- |
| Under 13 | No account ([ADR 0009](0009-age-and-consent-model.md)) |
| 13–17 | Only with **verified parent or legal guardian purchase approval** |
| 18+ | Standard adult subscription flow |

Under-18 users stay ad-free regardless of membership; account activation and consent rules
are unchanged.

## Purchase architecture

- iOS: evaluate Apple **Ask to Buy** and supported StoreKit approval mechanisms.
- Android: evaluate **Google Family Link** and supported Google Play approval mechanisms.
- Web: verified parent/guardian-completed checkout, subject to platform billing rules.
- Do not assume family controls are enabled or cover every subscription case.
- A reliable approval is required **before** activating a minor's entitlement; if it cannot be
  verified, the user stays Free.
- Purchases and entitlements are validated **server-side**; prevent unauthorized purchases and
  entitlement bypass.

## Teen-safe Premium

Age-appropriate Weekly AI Coach, advanced training customization, approved advanced progress
and nutrition features. Premium **never** unlocks adult-only features; no ads, affiliate
offers, supplement recommendations or adult-only nutrition tools for minors.

## Ethical monetization

No aggressive upselling, countdown timers, artificial scarcity, body-image pressure or
manipulative prompts; none during workouts, pain reporting or safety flows; clear price, billing
frequency, renewal, cancellation and refund information for the purchaser; repeated purchase
requests must not become pressure on parents.

## Privacy and parental boundaries

- Purchase approval is **separate** from health-data consent and account-activation consent.
- Paying does **not** give a parent access to the minor's private health information, journal,
  workout history or AI conversations.
- Minimize verification data; define approval withdrawal, cancellation and age-transition
  (turning 18) procedures.

## Launch requirements

Canadian and Quebec legal review for minor subscriptions and consumer protection; current Apple
and Google billing rules verified; privacy, teen-safety and subscription-lifecycle reviews; Free
access to all core fitness and safety features preserved.

## Revised 2026-11-27 (ADR 0029)

Explicit: **Teen Premium cannot unlock adult nutrition features** — no calorie or macro numbers,
calorie deficits, fat/weight-loss goals, Calorie Magnifier, Smart Supplements or supplement
advertising. Teen Premium may add habit-focused coaching within the teen experience ([ADR 0029](0029-nutrition-two-experience-architecture.md)).

## Revised 2026-11-27 (U11 — Teen calorie information)

Correction to the note above: teens may use **Calorie Magnifier** (educational, numbers disabled
until professional review). Teen Premium still cannot unlock calorie budgets, remaining counters,
cumulative calorie dashboards, deficits, weight/fat-loss goals, numeric macro targets or Smart
Supplements ([ADR 0029](0029-nutrition-two-experience-architecture.md)).
