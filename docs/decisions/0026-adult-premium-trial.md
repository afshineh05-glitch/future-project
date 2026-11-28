# ADR 0026: 7-day Premium free trial for verified adults

Status: Accepted by owner (2026-11-26). Documentation only. **Trial activation stays disabled
until billing, entitlement, privacy and legal requirements are verified.** Pricing is not set by
this decision.

## Eligibility

- One 7-day trial per eligible **adult (18+)** account.
- Under 18: no trial offers or trial upsells; parent-approved paid Premium for 13–17 is unchanged
  ([ADR 0024](0024-minor-premium-purchases.md)).
- Unknown or unverified age: not eligible until age eligibility is established.
- Eligibility and entitlements enforced server-side; privacy-preserving protection against
  repeated-trial abuse.

## Trial experience

All approved and available Premium features, including Weekly AI Coach — with a meaningful chance
of at least one Weekly AI Coach interaction during the trial (subject to safety and usage
limits) — advanced training customization, approved advanced nutrition tools and progress
analytics. Ad-free. Same safety, recovery, privacy and AI-usage safeguards as paid Premium.
Deferred or unapproved features stay locked.

## Billing and transparency

Before activation, show trial length, exact expiry date, price, currency, billing frequency,
taxes and renewal terms. Explicit agreement to any automatic conversion; never charge without
valid authorization. Reminders about 48 h and 24 h before the first charge where supported.
Accessible management and cancellation; explain whether cancelling ends access immediately or at
expiry per platform rules. Follow verified Apple, Google and web billing rules.

## Ethical monetization

No misleading claims, hidden charges or pre-selected consent; no scarcity, countdowns or
body-image pressure; no repeated or aggressive prompts; no promotions during workouts, pain
reporting, emergency guidance or safety flows; Free tier clearly available without a trial; never
target trial offers with health, pain, nutrition, body, wearable or journal data.

## Expiry and cancellation

Without conversion the account returns to **Free**; workout, nutrition and progress history and
the last valid plan are kept; new Premium-only requests disabled; all free core and safety
features continue; no data deleted because a trial ends. Adult free-tier ads return only if ads
are separately approved and enabled ([ADR 0015](0015-advertising-and-commercial-partnerships.md)).

## Backend and financial controls

Authoritative server-side trial start/expiry; no resets via reinstall, device change or platform
switch; entitlements synced across iOS, Android and Web; handle restore, billing failures,
refunds, cancellations and delayed notifications; AI usage limits and spending controls; measure
activation, Premium engagement, conversion, cancellation, refunds and AI cost per trial — never
optimizing conversion at the expense of safety or privacy.

## Launch requirements

Canadian and Quebec consumer-protection, auto-renewal and free-trial review; current Apple and
Google subscription policies verified; reminder and cancellation behavior validated on all
platforms. Re-evaluate a 14-day trial after launch with real conversion, retention and AI-cost
data.

## Open

- Pricing (separate decision).
- ~~Billing intervals~~ — owner confirmed monthly + annual ([ADR 0025](0025-premium-billing-structure.md)).
