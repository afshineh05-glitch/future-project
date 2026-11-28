# ADR 0018: Gemini credential — verify, rotate if real, remove

Status: Accepted by owner (2026-11-26). **Documentation only.** Credential verification stays
an **open security blocker**. Nothing revoked, deleted, deployed, committed or rewritten.

## Facts ([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §4)

`lib/config/gemini_config.dart` defines an unused `apiKey`, added in `6550f25`, pushed to
`origin/main`. Its format does not match a Google API key, **but it is treated as potentially
exposed until verified** — format is not proof of harmlessness.

## Update (2026-11-27)

Two deployed near-duplicate Edge Functions, `test` and `test-gemini`, read the same named
**server** secret `GEMINI_API_KEY` and have no in-function authentication, authorization, rate
limit, spending cap or timeout
([BACKEND_AUDIT_2026-11-26.md](../BACKEND_AUDIT_2026-11-26.md) §6h–§6i). Neither has an app or
repository caller and neither is required for Canada v1. This corrects the earlier belief that
`test-gemini` was the sole confirmed Gemini API caller. Credential activity and equality with the
client constant remain unverified. The remediation covers the client constant, both functions and
the server secret; see the revised decommissioning plan in §6i.

**Step 9 (2026-11-27):** `test2` is a third near-duplicate reading the same `GEMINI_API_KEY`
secret, with no in-function auth and callable with only the anon key (audit §6k). Confirmed
Gemini callers: **`test`, `test2`, `test-gemini`**. The decommissioning plan applies to all three;
revocation still waits for the review of `dynamic-processor`, `rapid-worker` and `super-worker`.

**Steps 10–12 (2026-11-27):** `rapid-worker` is a **fourth** Gemini connectivity test (same
secret, no auth, model `gemini-3.5-flash`). `dynamic-processor` and `super-worker` use OpenAI only
(audit §6l). Confirmed Gemini callers: **`test`, `test2`, `test-gemini`, `rapid-worker`**. Before
revocation, confirm that the deployed sources of the seven repo-backed functions do not read
`GEMINI_API_KEY` (audit §6n A).

**Discovery complete (2026-11-27):** none of the remaining 13 deployed functions reads
`GEMINI_API_KEY` or calls a Google AI endpoint (audit §6o). The four tests are the only callers,
so revocation has no product impact. **Local code cleanup done:** `lib/config/gemini_config.dart`
was deleted from the working tree (no importers; diff was newline-only) and a guard test added
([ADR 0028](0028-no-gemini-in-v1.md)). The deletion is uncommitted and the value remains in git
history. Constant check (value never printed): 27 characters, `[A-Z0-9_]` only — not a Google API
key (`AIza…`, 39 chars), not an OAuth token, no placeholder words. It cannot work as a Gemini API
key, so it is **not a confirmed exposed credential**; the owner still confirms in Google that no
key or project uses it. Production steps: [GEMINI_REMOVAL_CHECKLIST_2026-11-27.md](../GEMINI_REMOVAL_CHECKLIST_2026-11-27.md).

**Owner confirmation (2026-11-27):** `GEMINI_API_KEY` is **absent** from Supabase Secrets, and the
owner **never obtained a Gemini API key**. So: the four test functions cannot reach Gemini (each
returns "GEMINI_API_KEY not found"); the client constant is not a credential; **revocation (plan
step 3) and secret removal are not applicable** unless an actual credential is discovered later.
The owner approved the completed local cleanup (step 4, uncommitted). Deleting the four functions
(step 5) stays **pending** until database-side callers (cron, `pg_net`, webhooks, triggers) are
verified. This ADR's credential blocker is **resolved by owner confirmation**; only the function
deletion and the commit remain.

## Plan

1. **Verify** (owner): check the value in Google AI Studio / Google Cloud. Never print, log or
   reproduce it.
2. **Finish deployed-function discovery first:** `test`, `test2`, `test-gemini` and `rapid-worker`
   are the confirmed Gemini callers; check the deployed sources of the seven repo-backed functions
   for `GEMINI_API_KEY` before changing the shared secret. Collect read-only invocation/log
   metadata for all four confirmed functions.
3. **If real:** after dependencies are identified, revoke promptly; rotate only if a reviewed
   backend still needs Gemini; review usage, billing, restrictions, quotas and suspicious activity;
   confirm the old value no longer works; review repository visibility and historical exposure.
4. **Clean up code** (implementation phase): confirm no product callers (none found by grep);
   remove the file in a normal commit. No Gemini credentials in Flutter source, client env
   files, APKs or IPAs.
5. **Decommission connectivity tests** (separate owner approval): disable all four — `test`,
   `test2`, `test-gemini` and `rapid-worker` — not only one, after the discovery/usage review.
6. **Future Gemini use:** only via authenticated Supabase Edge Functions; key in Supabase
   Secrets; provider API restrictions; authN/authZ, rate limits, quotas, abuse protection;
   privacy, teen-safety and data-minimization rules; never return credentials or log them
   ([ADR 0007](0007-provider-secrets-server-side.md)).
7. **GitHub:** enable secret scanning and push protection where available; review the repo for
   other exposed credentials. **No automatic history rewrite**; any rewrite or force-push
   needs separate explicit owner approval.
