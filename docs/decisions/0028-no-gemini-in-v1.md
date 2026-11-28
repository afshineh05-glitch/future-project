# ADR 0028: Zero Gemini dependencies in MuscleUp Canada v1

Status: Accepted by owner (2026-11-27). Extends [ADR 0021](0021-openai-sole-ai-provider-v1.md)
and closes the code side of [ADR 0018](0018-gemini-credential-remediation.md).

## Decision

MuscleUp v1 (Canada) uses **OpenAI exclusively**. Gemini is **prohibited** in the active
architecture:

- No Gemini SDK or package (`google_generative_ai`, `firebase_ai`/`firebase_vertexai`,
  `@google/genai`, …) in `pubspec.yaml` or Edge Functions.
- No call to `generativelanguage.googleapis.com` or any `x-goog-api-key` header.
- No Gemini credential in Flutter source, client env files, builds, or Supabase secrets
  (`GEMINI_API_KEY` is absent from Supabase Secrets — owner confirmed 2026-11-27; no Gemini key was ever obtained).
- No deployed Edge Function that calls Gemini, test functions included.
- Gemini is **not replaced** by another provider; no multi-provider gateway.

Re-introducing Gemini (or any second provider) after v1 needs a new ADR.

## Evidence (2026-11-27)

- **Deployed:** all 17 Edge Functions reviewed via read-only MCP. Gemini callers are only the four
  connectivity tests `test`, `test2`, `test-gemini`, `rapid-worker`; the other 13 read no
  `GEMINI_API_KEY` and call no Google AI endpoint
  ([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §6o).
- **Repo:** the only reference was the unused `lib/config/gemini_config.dart` (no importers). It
  was **removed from the working tree** on 2026-11-27 (not yet committed; still in git history).
- **Feature impact:** none. Every v1 AI feature (training plan, Today's Coach, meal analysis,
  Future Self, anatomy art tooling) uses OpenAI. `grocery-search` uses the Google **Maps**
  geocoding API (`GOOGLE_MAPS_API_KEY`), which is not Gemini and stays.

## Enforcement

`test/no_gemini_dependency_test.dart` fails if `lib/`, `supabase/functions/`, `web/`, `tool/`,
`tools/`, `pubspec.yaml` or `pubspec.lock` mention Gemini, its endpoint, its key header or its
SDKs, or if `lib/config/gemini_config.dart` reappears. It reports file:line only, never content.

## Production cleanup

Not executed. Owner-approved steps: [GEMINI_REMOVAL_CHECKLIST_2026-11-27.md](../GEMINI_REMOVAL_CHECKLIST_2026-11-27.md).
