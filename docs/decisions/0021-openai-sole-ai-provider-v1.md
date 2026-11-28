# ADR 0021: OpenAI is the sole AI provider for Canada v1

Status: Accepted by owner (2026-11-26). Documentation only.

## Decision

- **OpenAI only** in v1; initial default model **`gpt-5-mini`** (already used by
  `generate-training-plan` and `generate-future-self`), subject to availability, testing and
  launch readiness. Model selection is **configurable on the backend**.
- All AI requests go through **authenticated Supabase Edge Functions**.
- **No Gemini and no multi-provider gateway in v1.** Other providers are re-evaluated after
  launch on quality, latency, cost, privacy and safety.

## Responsibilities

- OpenAI: coaching explanations, approved nutrition analysis, supported training generation.
- Deterministic rules stay authoritative for safety, pain management, exercise eligibility and
  focus-area rebalancing ([ADR 0005](0005-deterministic-coach-engines.md),
  [ADR 0016](0016-exercise-alternative-service.md), [ADR 0020](0020-focus-area-adjustment.md)).
- AI never overrides validated safety rules; deterministic text fallback when AI is unavailable.

## Security and privacy

Server-side credentials only; authenticated and authorized requests; membership entitlements,
rate limits, quotas and spending controls; minimal personal data sent to the provider; review of
provider retention, privacy and teen safety before launch; AI output validated before display or
save; ads and affiliates never influence AI recommendations
([ADR 0015](0015-advertising-and-commercial-partnerships.md)).

## Update (2026-11-27)

- **Gemini is explicitly prohibited** in the active v1 architecture, and not replaced:
  [ADR 0028](0028-no-gemini-in-v1.md).
- Deployed `todays-coach` (`gpt-5-mini`, `omni-moderation-latest`) and `analyze-meal`
  (`gpt-4o-mini`) are verified as OpenAI. Production models stay unchanged during the
  security rollout; `gpt-5-mini` remains the default for new work.

## Open blockers kept

- Gemini credential verification and cleanup ([ADR 0018](0018-gemini-credential-remediation.md)).
- Recover and verify the deployed `todays-coach` and `analyze-meal` sources — **which provider
  they use today is Unknown**, so "OpenAI only" is unverified until their code is reviewed.
- Fix `analyze-meal` authentication (client sends the anon key) before photo meal logging.
- Finish the Supabase backend audit ([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md)).
