# ADR 0029: Nutrition — one architecture, two age-appropriate experiences

Status: Accepted by owner (2026-11-27), as Option B of the R34 consultation **with owner
modifications**. Product and architecture decision only — **not implemented, not deployed**.
Professional nutrition, medical and Canadian legal/regulatory review remain required.

Revises: [ADR 0013](0013-basic-nutrition-scope.md) (supplements, teen goals, adult scope),
[ADR 0009](0009-age-and-consent-model.md) (date of birth), [ADR 0010](0010-freemium-membership.md)
and [ADR 0024](0024-minor-premium-purchases.md) (Premium boundaries). Earlier text in those ADRs is
kept for history; each carries a "Revised 2026-11-27" note.

Plan: [NUTRITION_ENGINE_PLAN_2026-11-27.md](../NUTRITION_ENGINE_PLAN_2026-11-27.md).

## Context (verified 2026-11-27)

The deployed `nutrition-engine` treats a 13–17-year-old exactly like an adult (adult BMR formula,
fat-loss deficits, numeric calorie budgets, "kcal left"). Smart Supplements rank creatine as
"Recommended" and show caffeine doses to every user; production `analyze-meal` has no age check;
the allergy system ignores "Other" and misses soy, sesame, mustard and sulphites (audit R34,
[BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §6q).

## Decision

### 1. Performance Fuel stays the core feature (not removed, not renamed)

One nutrition architecture; the **server** decides the experience from the age band.

| | **Teen experience (13–17, and unknown/unconfirmed adult eligibility)** | **Adult experience (18+)** |
| --- | --- | --- |
| Branding | Performance Fuel | Performance Fuel |
| Guidance | Balanced nutrition, healthy habits | Daily calorie estimate + protein/carb/fat targets, personalized guidance |
| Logging | **Food-group logging**, no calorie or macro counting | Food logging with numbers |
| Hydration | Yes | Yes |
| Recovery Nutrition | Age-appropriate, food-based | Yes |
| Allergies and diet preferences | Yes | Yes |
| AI nutrition coaching | Safe, habit-focused | Personalized, with safety rules |
| Goals | Strength, fitness, energy, recovery, athletic performance | Adds **safe** weight-management goals |
| Calorie Magnifier | ~~**No**~~ → **Yes, as an educational tool** (U11): scanning and non-numerical feedback; per-food calorie estimates designed but **off until professional review** | Yes (per Free/Premium rules) |
| Optional Simple Mode | — (teen mode is already number-free) | **Yes**: balanced meals, food quality, habits, hydration, recovery, consistency, without calorie/macro counting; keeps all safety features |

**Never in the teen experience:** numerical calorie budgets · calorie deficits · numerical macro
targets · weight-loss or fat-loss goals · ~~Calorie Magnifier~~ (revised by U11) · supplement recommendations or
supplement advertising · exercise-calorie compensation / food-earning messages · restrictive
eating or body-image-focused recommendations. **Premium never bypasses these.**

Adult screens are **not redesigned** beyond what safety requires. Preserving functionality does
**not** expand Canada v1 scope: Meal Builder, Cook for Your Goal, Intelligent Fridge and Grocery
Deals stay deferred per ADR 0013 unless separately approved.

### 2. Smart Supplements — kept as an adult-only feature, gated by review

- Eligible users **18+ only**; never minors or users with unknown adult eligibility; enforced on
  frontend **and** backend.
- Never presented as necessary for goals; food, hydration, sleep and recovery come first.
- Evidence-supported vs uncertain information clearly separated; contraindications, interactions
  and warnings included; no diagnosis, no unsupported medical claims; nothing dangerous, illegal
  or inappropriate.
- **No automatic recommendation** of creatine, caffeine or anything else to every adult; **no
  unreviewed personalized doses**.
- Existing Smart Supplements design preserved where possible.
- **Release gate:** qualified dietitian, medical and Canadian regulatory review. If not complete
  before launch, the code stays but **unapproved recommendations are disabled in production**.
- Future adult affiliate partnerships possible only with separate approval, transparent
  disclosure, product safety review and age restrictions ([ADR 0015](0015-advertising-and-commercial-partnerships.md)).

### 3. Food allergy safety — mandatory launch blocker, free for everyone

Cover Canada's priority allergens (peanuts, tree nuts, milk, eggs, soy, sesame, mustard, fish,
crustaceans and molluscs, wheat and triticale, added sulphites) plus user-defined allergies.
Separate allergies from intolerances, dietary preferences and gluten-related medical needs
(e.g. celiac disease). Fix catalog tags (tofu, tempeh, seeds, sauces, composite foods). "Other"
is never silently ignored. Unknown or incomplete ingredient data is handled conservatively. Never
claim a meal is allergen-free from AI, a photo or incomplete data; state cross-contamination and
packaged-label limits. Allergy protection is never Premium.

### 4. Age handling

Replace the self-typed age with a **date of birth**; age eligibility computed **on the server**;
data-minimized storage; protection against casual manipulation; **unknown → teen-safe**; existing
minimum age 13 and parental-consent rules unchanged (ADR 0009). A self-declared date of birth is
**not** verified identity. The age-assurance and consent mechanism stays subject to Canadian and
Quebec legal/privacy review.

### 5. Transition at 18 — **open**

Not decided. Options (A: adult functionality becomes available without auto-activating calorie
targets; B: the user actively chooses numerical Performance Fuel) are compared in the plan.
Fixed constraint: turning 18 **never** automatically creates a calorie deficit or changes
existing nutrition goals.

### 6. Adult calculation safety

Comprehensive review of BMR/energy expenditure, deficit and surplus rules, minimum energy,
protein method, unrealistic macros, carbohydrate and fat minimums, hydration, underweight users,
unsafe target weights, pregnancy and breastfeeding, relevant medical conditions, eating-disorder
risk, post-workout nutrition and calorie-burn estimates. **No clinical thresholds are invented or
finalized without evidence and professional review**; where information is insufficient the app
uses a **non-numerical fallback** and suggests professional guidance. Sensitive medical data is
minimized.

### 7. Server-side enforcement

All age and safety rules are enforced on the server (Edge Functions and database policies), not
only by hidden buttons, Flutter screens or AI prompts — including cached recommendations, saved
strategies, historical targets, direct REST/API requests and AI responses. Existing user data is
preserved.

## Consequences

- Allergy safety, server-side age enforcement and the teen experience become launch blockers
  (LAUNCH_SCOPE L20–L22).
- R34 moves from "finding" to "decided; implementation planned".
- Open items: age-18 transition; exact clinical rules; age-assurance/consent mechanism; Simple
  Mode default for adults; Premium boundaries for adult nutrition details (see plan §11).

## Revised 2026-11-27 (U11 — Teen calorie information)

Owner decision. History above is kept; struck text was revised by this section.

- Performance Fuel, **Calorie Magnifier / food scanning** and **food logging** are preserved for
  all eligible users **13+**. For teens, Calorie Magnifier is an **educational nutrition tool**,
  not a dieting tool.
- **Designed, not active:** estimated calorie information for **individual meals and foods** for
  teens. It stays **disabled** until professional nutrition **and** eating-disorder safety review
  is complete. Until then teens get scanning, food identification, food groups and
  non-numerical guidance.
- AI calorie information is always labelled an **estimate**, never an exact measurement.
- **Never for teens:** daily calorie budgets · remaining-calorie counters · cumulative
  calorie-counting dashboards (daily/weekly totals) · calorie deficits · "too many calories"
  warnings · encouragement to eat less, skip meals, compensate with exercise or diet
  restrictively. Numeric macro targets remain excluded (unchanged).
- Teen guidance focuses on healthy growth, strength, energy, athletic performance, balanced
  nutrition, recovery and hydration.
- Smart Supplements stay **18+ only**. **Teen Premium never bypasses** any of this.
- Enforced on frontend, backend (Edge Functions), database access (RLS/triggers) and AI responses.
- Branding, design and functionality preserved wherever possible.
