# ADR 0009: Age and consent model for Canada v1

Status: Accepted by owner (2026-11-26), **pending final professional legal review**
(mandatory launch blocker). Not implemented.

## Decision

| Age | Rule |
| --- | --- |
| Under 13 | Account creation prohibited |
| 13 | Verified parent or legal guardian consent required **before account activation** |
| 14–17 | Independent consent permitted only where legally appropriate and meaningful consent can be established |
| 18+ | Adult consent model |

Also:
- Everyone under 18 stays in the **teen-safe experience** ([LAUNCH_SCOPE.md](../LAUNCH_SCOPE.md) §2 "18+" rows stay hidden).
- Sensitive health data, body photos, wearable data and optional AI features need
  **separate consent** and a privacy assessment.
- Users can **withdraw consent** and **delete their account**.
- Consent and permissions are **re-assessed at ages 14 and 18**.
- Enforced on **both frontend and backend** (UI gating alone is not enough; RLS/edge
  functions must check consent state).

## Context

Market is Canada only for v1 (PIPEDA, provincial laws, Quebec Law 25 — which uses 14 as a
consent age for personal information). Teens are a primary audience.

## Consequences / work

- Store date of birth (or verified age band) and consent records with timestamps and scope.
- Parent/guardian verification flow for 13-year-olds (method: TODO, legal input).
- Backend checks before writing sensitive data (body photos, pain/health events, wearables,
  Future Self images).
- Age-transition jobs or checks at 14 and 18.
- Related: [WORKOUT_LOGGING_SPEC.md](../WORKOUT_LOGGING_SPEC.md) §6 (pain data is health data).
- Premium purchase approval for 13–17 is a **separate** approval from these consents and gives
  parents no access to the minor's private data ([ADR 0024](0024-minor-premium-purchases.md)).

## Revised 2026-11-27 (ADR 0029)

- The self-typed `age` field is replaced by a **date of birth**; age eligibility is computed
  **on the server**; storage minimized; casual manipulation prevented.
- **Unknown or unconfirmed adult eligibility → teen-safe restrictions** for every age-gated
  feature (nutrition numbers, Calorie Magnifier, Smart Supplements).
- A self-declared date of birth is **not** verified identity; the age-assurance and
  parental-consent mechanism remains subject to Canadian and Quebec legal/privacy review.
- Minimum age 13 and the consent rules above are unchanged. Age-18 transition: open ([ADR 0029](0029-nutrition-two-experience-architecture.md)).
