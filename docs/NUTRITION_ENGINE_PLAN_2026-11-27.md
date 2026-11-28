# Nutrition Engine — implementation plan (2026-11-27)

Status: **Plan for owner approval. Nothing implemented, deployed, migrated or committed.**
Decisions: [ADR 0029](decisions/0029-nutrition-two-experience-architecture.md) (revises ADRs 0013,
0009, 0010, 0024), **including the U11 revision (teen calorie information, 2026-11-27)**. Risk: R34.

Evidence labels: **[Repo]** = read in this repository; **[Deployed]** = read via read-only MCP;
**[Prod?]** = production database state not yet verified (the `database` MCP group is not
enabled; see §4.3).

---

## 1. Principles

1. **Preserve, then restrict.** Keep Performance Fuel, its screens, branding and data; add an
   experience layer, don't rebuild.
2. **The server decides.** Age band and experience are computed by Edge Functions and database
   policies. The app only renders what the server allows.
3. **Fail closed.** Unknown age, missing data or an unreviewed rule → teen-safe or non-numerical
   fallback.
4. **No invented clinical rules.** Engineering guardrails now; clinical thresholds only after
   professional sign-off (§9).
5. **Preserve user data.** No deletes. Data that a user may no longer see stays stored but
   unreadable until eligibility allows.

## 2. Existing features to preserve

| Feature | Today | Teen experience | Adult experience |
| --- | --- | --- | --- |
| Performance Fuel card [Repo] | Calories, protein, carbs, fat, fiber, hydration, "why" | **Kept, same branding**: plate-balance guidance, hydration, "why" — no numbers | Unchanged numbers + safety rules (§9); Simple Mode toggle |
| Consumed Today [Repo] | "X / Y kcal", "kcal left", macro bars | Food-group checklist (protein foods, vegetables & fruit, whole grains, dairy/alternatives, water) | Unchanged |
| Food logging [Repo] | `nutrition_food_logs` with numbers; manual + Calorie Magnifier | **Kept** (U11): food and food-group entries; per-food calorie estimate stored only if/when teen numbers are approved; never daily totals | Unchanged |
| Hydration [Repo] | Target litres from engine | Kept (simple daily guidance + post-workout reminder) | Kept |
| Recovery Nutrition [Repo] | Client-side math: protein/carbs/water + "Estimated burn ~X kcal" | Food-based suggestions; **no burn number** | Numbers kept; burn estimate labelled rough (review §9) |
| Nutrition Profile [Repo] | Diet, allergies, avoid/dislike, meals, cooking, budget | Kept + new allergy model (§7) | Kept + new allergy model |
| Calorie Magnifier [Deployed/Repo] | Live for everyone in production | **Kept as an educational tool** (U11): food identification, food groups, balanced-plate feedback; per-food calorie estimate (labelled "estimate") designed but **off until professional review** | Kept (Premium per ADR 0010) |
| Smart Supplements [Repo] | Client-side, visible to all, creatine "Recommended" | **Not available** | Kept design; **disabled until reviewed** (§8) |
| Today's Coach nutrition answers [Repo, local] | Local fix has teen rules; production unchanged | Habit-focused, teen output guard | Adult rules |
| Meal Builder, Cook for Your Goal, Intelligent Fridge, Member Offers [Repo] | Visible | Hidden | Code preserved; **hidden in v1** (deferred, ADR 0013) unless separately approved |

## 3. Age model and server-side enforcement

### 3.1 Age band

One shared definition (extends local `supabase/functions/_shared/policy.ts`):
`under13 | age13 | teen14to17 | adult | unknown`, computed from **date of birth** on the server
(time zone: `America/Toronto` or user locale — open item U9). `adult` only when a date of birth
exists and the user is ≥ 18; everything else → **teen-safe**.

### 3.2 Date of birth (ADR 0009 revision)

- New table **`user_age_profiles`** (`user_id` PK, `date_of_birth date`, `declared_at`,
  `change_count`, `last_changed_at`, `source text default 'self_declared'`). Separate from
  `user_foundations` so it can have stricter policies and be excluded from AI payloads.
- RLS: owner may **select** own row; **no direct insert/update**. Writes go through an RPC /
  Edge Function `set-date-of-birth` that: validates the date; blocks < 13 (existing rule);
  allows the first declaration; limits later changes (e.g. one correction, then support review —
  exact policy U4); never lowers to bypass consent; records an audit timestamp, not the old value
  (minimization — U5).
- Security-definer SQL function **`public.age_band(uid uuid)`** used by RLS policies and Edge
  Functions, so the definition lives in one place.
- **Existing users** have only a typed `age` [Repo: `user_foundations.age`]. Recommended:
  prompt everyone for a date of birth; until provided, the band is `unknown` → teen-safe, **except**
  an optional, owner-approved grace rule (U3).
- `user_foundations.age` stays (training and other engines read it) but becomes derived/updated
  from the date of birth; nutrition no longer trusts it.

### 3.3 Enforcement points (all server-side)

| Path | Bypass today (verified) | Fix |
| --- | --- | --- |
| `nutrition-engine` `performance_fuel` [Deployed] | No age check; adult formula for teens | Check band first; teen/unknown → **teen guidance payload** (no numbers); adult → numbers or Simple Mode |
| `nutrition-engine` `meal_builder` [Deployed] | Numeric meal targets for anyone | Adult numbers mode only; v1 hidden (deferred) — return 403 `feature_unavailable` unless enabled |
| Cached `nutrition_strategies` rows [Repo RLS] | Select policy `auth.uid() = user_id` → a minor can read old adult targets through the REST API | Add `and public.age_band(auth.uid()) = 'adult'` to the select policy; add `experience` column; bump `calculation_version` so caches regenerate. Rows kept, not deleted |
| `nutrition_food_logs` [Repo RLS] | Client inserts numbers directly, including `source = 'calorie_magnifier'` | Allow food-group entries (§4.2); for non-adults a trigger stores Magnifier entries **without** calorie/macro numbers while teen estimates are disabled; totals and target comparisons are computed only for adults — never returned for teens |
| `analyze-meal` [Deployed] | No age check in production | **Revised by U11:** change the local handler from "18+ only" to **age-aware**: adults get the full result; teens and unknown age get the analysis with calorie/macro numbers **removed on the server** while the server flag `TEEN_CALORIE_ESTIMATES_ENABLED` is off (default off until review); never totals. Teen output passes a guard (no restrictive wording) |
| `todays-coach` [Repo local] | Production lacks teen rules; the client sends `dailyContext` (could include nutrition numbers) | Deploy local teen rules; server **drops** client-supplied nutrition numbers for non-adults; output guard already blocks calorie/supplement content for teens |
| Smart Supplements [Repo] | Entirely client-side static catalog | Serve content from a server function only to adults and only `review_status = approved` (§8) |
| Recovery Nutrition [Repo] | Client-side math from cached targets | Teen payload from server (food-based); adult numbers derived server-side or from adult-only strategy |
| Premium [Repo] | **No entitlement system exists in code** (grep: no premium checks) | Server checks added when billing exists; never gate safety; never unlock adult features for minors |

## 4. Database

### 4.1 Current (repo migrations; production unverified)

| Table | Created by | RLS [Repo] | Notes |
| --- | --- | --- | --- |
| `nutrition_profiles` | `202608180001` | Owner CRUD | `food_allergies text[]` with values None/Nuts/Dairy/Eggs/Seafood/Gluten/Other (no check constraint on values) |
| `nutrition_strategies` | `202608200001` | Owner **select only** (writes by service role) | Numeric columns `NOT NULL`, `calories_target > 0` |
| `nutrition_food_logs` | `202608200002` | Owner CRUD | `calories/protein/carbs/fat NOT NULL` |
| `user_foundations` | **outside repo** (R1) [Prod?] | Unknown | `age` (typed), `primary_goal` (shared with training, vision, coach) |
| `meal_scans`, `meal-images` | outside repo [Prod?] | Unknown | Calorie Magnifier history |

### 4.2 Proposed migrations (additive; no data deleted)

| # | Migration | Purpose |
| --- | --- | --- |
| N1 | `user_age_profiles` + `age_band()` + `set_date_of_birth` RPC | Server-side age (§3.2) |
| N2 | `nutrition_strategies`: add `experience text` (`teen`, `adult_numbers`, `adult_simple`); allow teen rows with numeric columns **null** (relax `NOT NULL` with a check: numbers required only when `experience = 'adult_numbers'`); select policy adds adult check for numeric rows | Teen guidance stored safely; cached adult targets unreadable for minors |
| N3 | `nutrition_food_logs`: add `entry_kind` (`numeric`, `food_group`), `food_groups text[]`; numbers nullable when `entry_kind = 'food_group'`; trigger nulls calorie/macro numbers on non-adult entries while teen estimates are disabled (U11) | Teen food-group logging; existing rows untouched (`entry_kind` default `numeric`) |
| N4 | `nutrition_profiles`: add `allergens text[]` (canonical codes, check-constrained), `other_allergies text[]`, `intolerances text[]`, `medical_diets text[]` (e.g. celiac), `allergy_review_needed boolean`; keep `food_allergies` and back-fill conservatively (§7.3) | New allergy model without losing data |
| N5 | `nutrition_preferences` (or columns): `simple_mode boolean`, `numbers_opt_in_at` (age-18 transition, §10), `numeric_guidance_paused boolean` (health screen, §9) | Adult mode choices with minimal health data |
| N6 | `supplement_content` (`id`, content JSON, `review_status`, `reviewed_by_role`, `reviewed_at`) — no user data | Server-served, review-gated Smart Supplements |

Each migration gets a static test like the existing `*_migration_test.dart` files.

### 4.3 Read-only production check needed before migrations

The `database` MCP feature group is **not enabled** (only `list_edge_functions` and
`get_edge_function` are available). Run in the SQL editor (metadata and counts only), or approve
adding the read-only `database` group:

```sql
-- Nutrition tables: columns, constraints, RLS, policies, triggers
select table_name, column_name, data_type, is_nullable, column_default
from information_schema.columns
where table_schema = 'public'
  and table_name in ('nutrition_profiles','nutrition_strategies','nutrition_food_logs',
                     'user_foundations','meal_scans')
order by table_name, ordinal_position;
select conrelid::regclass, conname, pg_get_constraintdef(oid) from pg_constraint
where conrelid::regclass::text in ('nutrition_profiles','nutrition_strategies','nutrition_food_logs');
select tablename, policyname, cmd, qual, with_check from pg_policies
where schemaname = 'public'
  and tablename in ('nutrition_profiles','nutrition_strategies','nutrition_food_logs',
                    'user_foundations','meal_scans');
select event_object_table, trigger_name, action_statement from information_schema.triggers
where event_object_table in ('nutrition_profiles','nutrition_strategies','nutrition_food_logs');

-- Which nutrition migrations are applied
select version, name from supabase_migrations.schema_migrations
where version like '202608%' or version like '202611%' order by version;

-- Counts only (no row contents): allergy values in use, strategies by version, log sources
select unnest(food_allergies) as allergy, count(*) from public.nutrition_profiles group by 1;
select calculation_version, count(*) from public.nutrition_strategies group by 1;
select source, count(*) from public.nutrition_food_logs group by 1;

-- Age distribution in bands only (how many users the change affects)
select case when age is null then 'unknown' when age < 18 then 'under_18' else 'adult' end as band,
       count(*) from public.user_foundations group by 1;
```

## 5. Edge Function changes

| Function | Changes |
| --- | --- |
| `nutrition-engine` | Bring repo in line with deployed first (R34 drift). Add: age band; experience routing; teen payload (plate guidance, food groups, hydration, recovery examples, "why"); adult safety layer (§9); Simple Mode payload; shared allergen module (§7); `calculation_version` → `v2` with experience in the fingerprint; generic errors with codes; per-user rate limit (`_shared/rate_limit.ts`); body-size limit; `meal_builder` behind a server flag (deferred) |
| `analyze-meal` | Deploy the local 18+ handler; responses say "estimate", never "allergen-free" (§7.4) |
| `todays-coach` | Deploy local teen rules; ignore client nutrition numbers for non-adults; reuse the shared allergen and supplement policies |
| `smart-supplements` (new) | Adults only; `review_status = approved` only; production flag off until review; no doses unless reviewed |
| `set-date-of-birth` (new, or RPC) | §3.2 |
| Shared | `_shared/policy.ts` (age band from DOB), `_shared/nutrition_policy.ts` (experience, forbidden-content lists), `_shared/allergens.ts` |

## 6. Flutter changes (minimal, render what the server returns)

- `nutrition_home_screen.dart`: switch on server `experience`; teen variant of the Performance
  Fuel card and Consumed Today (food groups); hide Calorie Magnifier, Smart Supplements, Meal
  Builder, Cook for Your Goal, Intelligent Fridge, Member Offers for teens (deferred ones hidden
  for everyone in v1 by flag); remove "Estimated burn" for teens.
- `nutrition_profile_screen.dart`: new allergy UI (priority allergens, Other with free text,
  intolerances, celiac/medical diet), keeps the existing layout.
- `my_foundation_screen.dart`: date-of-birth input replaces the age field; teen goal list
  (hide `lose_fat`, `maintain_weight` for teens — U6); existing teen goal values preserved in
  the database and mapped server-side to a non-weight goal for nutrition.
- `calorie_scanner_screen.dart` / `meal_analysis_result_screen.dart`: **kept for teens** (U11) with
  a teen result variant (food identification, food groups, balanced-plate tips, no numbers while
  disabled; per-food estimate slot designed behind the server flag); "estimate" wording for all;
  no totals or "remaining" views for teens.
- `recovery_nutrition_service.dart`, `smart_supplement_service.dart`: consume server payloads;
  static supplement catalog removed from the client build once served by the server (U8).
- Adult Simple Mode toggle in Nutrition settings.
- Feature flags in `lib/config/feature_flags.dart` for deferred sections (UI only; server flags are
  authoritative).

## 7. Allergy catalog corrections

### 7.1 Canonical allergen codes

`peanut`, `tree_nut`, `milk`, `egg`, `soy`, `sesame`, `mustard`, `fish`,
`crustacean_mollusc`, `wheat_triticale`, `sulphite`, plus `other:<text>`. Separate lists for
**intolerances** (e.g. lactose), **medical diets** (celiac → gluten sources: wheat, barley, rye,
oats unless certified), and **preferences** (diet type, dislikes). *Final list and labels need
allergy/dietitian review.*

### 7.2 Catalogs to correct (four separate sources today)

| Catalog | Size [Repo/Deployed] | Known problems |
| --- | --- | --- |
| `nutrition-engine` `FOOD_CATALOG` | 34 foods | Tofu/tempeh lack soy; seeds lack sesame; "nuts" lumps peanut and tree nut; "seafood" lumps fish and shellfish; "gluten" vs wheat; composite "mixed vegetables" unspecified |
| `cook_for_goal_recipe_service.dart` | 10 recipes | Uses codes users can't select (`soy`); sauces/composites need ingredient-level tags |
| `intelligent_fridge_service.dart` | 37 items | Same vocabulary problem |
| `meal_builder_substitution_service.dart` | uses `food.allergens` | Same vocabulary problem |

Plan: one shared allergen table/module (server) used by all four, with `contains`,
`may_contain` and `unknown` per food. Every catalog item reviewed.

### 7.3 Back-fill of existing profiles (conservative, nothing deleted)

`Nuts` → `peanut` + `tree_nut`; `Seafood` → `fish` + `crustacean_mollusc`; `Gluten` →
`wheat_triticale` + flag "confirm: allergy or celiac?"; `Other` → `allergy_review_needed = true`
and **meal suggestions paused** until the user specifies it; `Dairy` → `milk`; `Eggs` → `egg`.
Users are asked to confirm.

### 7.4 Handling rules

- Unknown or incomplete ingredient data for a user with any allergy → the food is **not
  suggested** (shown as "ingredients unknown").
- No "allergen-free" or "safe for you" claims from AI, photos or incomplete data; Calorie
  Magnifier results carry an allergy disclaimer.
- Packaged foods: "always check the label; recipes can change; cross-contact is possible".
- Allergy protection is never behind Premium.

## 8. Smart Supplements safeguards

- Server-served, adult-only, review-gated (`supplement_content.review_status`); production flag
  **off** until dietitian, medical and Canadian regulatory review are done.
- Remove automatic statuses: creatine is no longer "Recommended" for everyone; caffeine is no
  longer generically dosed. Status vocabulary reviewed ("may help some adults", "evidence
  limited").
- Each item: food-first alternative, evidence level, contraindications and interactions,
  "talk to a pharmacist/doctor if…", Health Canada product licence reminder (NPN — regulatory
  wording to be reviewed).
- No personalized doses unless the reviewed content provides them.
- Banned categories (ADR 0015): fat burners, diet pills, steroids, SARMs, unauthorized products.
- No affiliate links until separately approved (ADR 0015).

## 9. Adult calculation safety (engineering guardrails now, clinical rules after review)

| Topic | Current [Deployed] | Proposed engineering guardrail (no clinical threshold invented) | Needs professional decision |
| --- | --- | --- | --- |
| BMR / energy | Mifflin-St Jeor + additive activity factor | Keep for adults; show a **range**, label "estimate" | Formula choice; activity factor values |
| Deficit / surplus | Fat loss: max of 85% TDEE, TDEE−500, 1.2×BMR, fixed floor; gain +8%/+300 | Keep until reviewed; never auto-applied at 18 | Floors, max deficit, rate-of-change limits |
| Underweight / unsafe target | Target only checked ±30% | If goal is fat loss and BMI or target suggests underweight → **non-numerical fallback** + professional guidance | Cut-offs |
| Protein | g/kg of current (or average) weight, up to 2.0 | Cap expressed per reference weight; flag unrealistic results → fallback | Method and caps |
| Carbs / fat | Carbs = remainder; fat 25–35% kcal, ≥ 40 g | Detect very low carb results → fallback | Minimums |
| Hydration | 0.035 L/kg + training, 2–5 L | Keep as general guidance | Wording, upper bound |
| Pregnancy, breastfeeding, medical conditions, eating-disorder history | Not asked | One optional yes/no screen; "yes" → Simple Mode suggested, numbers paused, resources shown; store **only** `numeric_guidance_paused` | Screen wording, resources (e.g. NEDIC) |
| Calorie-burn estimates | MET-based number shown | Adults: labelled rough, optional; never "eat back" framing | Whether to show at all |
| Post-workout nutrition | Client math | Server-side; food examples first | Amounts |

## 10. Age-18 transition (decision still open)

| | **A. Available, not activated** | **B. Active choice required** |
| --- | --- | --- |
| What happens at 18 | Adult features (Calorie Magnifier, reviewed Smart Supplements, Simple/Numbers settings) become available; Performance Fuel stays in a number-free view until the user opens numbers | The user sees one "Choose your Performance Fuel style" step: Simple Mode or Numbers |
| Advantages | Least friction; no surprise numbers; nothing to dismiss | Clear consent to numbers; good moment to show the health screen (§9); clean audit record (`numbers_opt_in_at`) |
| Disadvantages | Users may not discover numbers; "available" vs "active" is a subtle state to build | One extra step; may feel like a gate |
| Risk | Low | Lowest |

**Recommendation:** a combination that stays simple: at 18, adult features become **available**
(A), and **numbers start only after one explicit tap** ("Turn on Performance Fuel numbers"),
which also shows the optional health screen (B's safety benefit). In both options existing goals
are unchanged and **no deficit is created automatically**. Awaiting owner decision (U1).

## 11. Free / Premium boundaries

| Feature | Teen Free | Teen Premium | Adult Free | Adult Premium |
| --- | --- | --- | --- | --- |
| Allergy protection | ✓ | ✓ | ✓ | ✓ |
| Performance Fuel (teen guidance) | ✓ | ✓ | — | — |
| Performance Fuel numbers / Simple Mode | — | — | ✓ (per ADR 0010 basic) | ✓ |
| Food logging | food groups | food groups | ✓ | ✓ |
| Hydration, Recovery Nutrition | ✓ | ✓ | ✓ | ✓ |
| Habit-focused AI coaching | basic | more coaching (teen rules) | basic | advanced |
| Calorie Magnifier | educational, tier as adults (open) | educational; **Premium never enables numbers** | — | ✓ |
| Advanced nutrition analysis | — | **never** | — | ✓ |
| Smart Supplements | — | **never** | after review | after review (tier U7) |

No entitlement system exists yet [Repo]; Premium checks land with billing (ROADMAP Phase 7).

## 12. Review requirements (before public release)

| Review | Scope | Blocks |
| --- | --- | --- |
| Registered dietitian (incl. paediatric) | Teen content, food groups, adult formulas, guardrails, recovery, hydration | L13, L22 |
| Dietitian + eating-disorder specialist | **Activation of teen per-food calorie estimates** (U11): wording, placement, frequency, safeguards | Teen calorie estimates flag |
| Physician / medical | Health screen, contraindications, eating-disorder handling | L22, Smart Supplements |
| Allergy specialist / dietitian | Allergen taxonomy, catalog tags, wording | L20 |
| Canadian regulatory (Health Canada NHP rules, advertising) | Smart Supplements content and claims | Smart Supplements release |
| Legal / privacy (PIPEDA, Quebec Law 25) | Date of birth, age assurance, consent, data minimization | L2, L21 |
| Eating-disorder specialist | Copy in both experiences | L22 |

## 13. Automated tests

- **Policy unit tests** (`node --test`): age band from DOB incl. birthday edges and time zone;
  unknown → teen-safe; teen payload never contains numeric calorie/macro fields; forbidden
  goals mapped; Simple Mode payload; guardrail fallbacks.
- **U11 tests**: teen/unknown `analyze-meal` responses contain no calorie/macro fields while the
  flag is off; with the flag on, only per-food estimates labelled "estimate" — never totals,
  budgets, remaining counters or warnings; teen logs never return aggregates.
- **Handler tests** (`_tests/`): `nutrition-engine` teen/adult/unknown; `meal_builder` blocked;
  rate limit; generic errors; `smart-supplements` refuses minors/unknown/unreviewed;
  `analyze-meal` age (exists); `todays-coach` drops client numbers for teens.
- **Allergen tests**: every catalog item has complete tags; each priority allergen excludes the
  right foods; `Other` pauses suggestions; unknown ingredients excluded; no "allergen-free" text.
- **Migration static tests**: RLS includes the age check; numeric columns conditional;
  back-fill mapping; no `delete` statements.
- **Flutter widget tests**: teen Nutrition screen shows no "kcal", "g protein" or supplement
  section; adult screen unchanged (golden/visual tests as in `dashboard_visual_test.dart`);
  Simple Mode hides numbers.
- **Guard test**: scan teen payload builders and teen copy for forbidden terms.

## 14. Priorities

| Phase | Work | Why first |
| --- | --- | --- |
| **P0 — stop exposure** | Server age check in `nutrition-engine`; deploy age-aware `analyze-meal` (teen numbers stripped); Smart Supplements production flag off; RLS age condition on `nutrition_strategies` | Highest-risk paths, smallest changes |
| **P1 — allergy safety (L20)** | Taxonomy, catalog fixes, back-fill, conservative handling | Affects every user; launch blocker |
| **P2 — date of birth (L21)** | N1, onboarding change, existing-user prompt | Foundation for all age rules |
| **P3 — teen Performance Fuel (L22)** | Teen payload, food-group logging (N2/N3), teen goals, recovery | Core teen experience |
| **P4 — adult safety + Simple Mode** | Guardrails, health screen, Simple Mode (N5) | After professional input |
| **P5 — Smart Supplements server move** | N6, `smart-supplements`, reviewed content | Release only after review |
| **P6 — Premium boundaries** | With billing | Depends on Phase 7 |

Each phase: local implementation + tests → owner review → deployment plan → owner approval.

## 15. Open decisions

| # | Decision |
| --- | --- |
| U1 | Age-18 transition (§10) |
| U2 | Adult default: Numbers or Simple Mode for new adult users |
| U3 | Existing users without a date of birth: strict `unknown` (teen-safe) vs a time-limited grace using the typed age |
| U4 | Date-of-birth correction policy (how many changes, support review) |
| U5 | What age-change history to keep (minimization) |
| U6 | Teen goal list: keep "Build Muscle" (as strength)? hide "Maintain Weight"? Effect on training/vision engines that share `primary_goal` |
| U7 | Smart Supplements tier for adults (Free or Premium) |
| U8 | Remove the static supplement catalog from the client build, or keep it disabled |
| U9 | Time zone used for birthdays |
| U10 | Whether teens may still store numeric log entries they type themselves (data minimization vs simplicity) — now tied to U11 |
| ~~U11~~ | **Decided 2026-11-27:** teen calorie information — Calorie Magnifier and logging kept for teens as educational tools; per-food estimates designed, **disabled until professional nutrition + eating-disorder review**; never budgets, remaining counters, cumulative dashboards, deficits or excessive-calorie warnings (ADR 0029 U11) |
