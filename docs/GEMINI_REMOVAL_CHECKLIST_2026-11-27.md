# Gemini removal — production checklist (2026-11-27)

Status: **Prepared for owner approval.** Owner update 2026-11-27: `GEMINI_API_KEY` is **absent**
from Supabase Secrets and the owner **never obtained a Gemini API key**. The local cleanup is
**approved and complete** (not committed). No function has been deleted and nothing has been
committed or pushed.

Goal: **zero active Gemini dependencies** in MuscleUp Canada v1
([ADR 0028](decisions/0028-no-gemini-in-v1.md)), with OpenAI and Google Maps unchanged and no
replacement provider.

## What the audit established

| Item | Finding | Evidence |
| --- | --- | --- |
| Deployed Gemini callers | Only `test`, `test2`, `test-gemini`, `rapid-worker`. None checks who is calling, so the public anon key is enough. With the secret absent, each one fails at its own `GEMINI_API_KEY` check (500 "not found") before reaching Google, so **no Gemini call or spend is possible**. They still reveal configuration state and are dead code | Audit §6h, §6i, §6k, §6l; owner confirmation |
| Other 13 deployed functions | None read `GEMINI_API_KEY` or call `generativelanguage.googleapis.com` | Audit §6c–§6g, §6l, §6o |
| App and repo | No Gemini SDK, endpoint or caller. `lib/config/gemini_config.dart` **removed locally** (approved); guard test added | [ADR 0018](decisions/0018-gemini-credential-remediation.md) |
| Feature impact | **None.** OpenAI features and `GOOGLE_MAPS_API_KEY` (grocery geocoding) stay | AI_COACH.md, audit §6o |
| Client constant | Not in Google key format, and the owner never obtained a Gemini key → **not a credential** | Value never printed |
| Audit copies | Byte-exact copies of all four functions are in `audit/deployed_functions/2026-11-26/` | Audit §6h–§6l |

## Steps

Each step needs its own **yes** from the owner.

### Step 0 — Verify database-side dependencies first (read-only)

**Gate:** the four functions stay deployed until this check is done. A function can also be
invoked from the database (`pg_cron` + `pg_net`, database webhooks, or triggers), and none of those
can be seen with the current functions-only MCP access.

1. Run the read-only SQL in [BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §7a, or
   approve adding the `database` MCP feature group (read-only) so Claude can run it. Expected: no
   job, webhook, trigger or function body that names `test`, `test2`, `test-gemini` or
   `rapid-worker`.
2. Dashboard → Edge Functions → each of the four → *Invocations* / *Logs*: note call counts for
   the last 30–90 days. Calls would mean that something (or someone) still hits them.

### Step 1 — Delete the four Gemini test functions (after Step 0)

Dashboard → Edge Functions → *function* → Settings → **Delete function**, repeated for `test`,
`test2`, `test-gemini` and `rapid-worker`. CLI equivalent, run by the owner:

```powershell
supabase functions delete test --project-ref <project-ref>
```
```powershell
supabase functions delete test2 --project-ref <project-ref>
```
```powershell
supabase functions delete test-gemini --project-ref <project-ref>
```
```powershell
supabase functions delete rapid-worker --project-ref <project-ref>
```

Do **not** touch `dynamic-processor` or `super-worker` here; they use OpenAI and have their own
decision (audit §6l).

### ~~Step 2 — Revoke the Gemini key in Google~~ — **Not applicable**

The owner never obtained a Gemini API key. This step comes back **only if** an actual credential
is discovered, for example in Google AI Studio or Cloud Console, in a log or in another
repository.

### ~~Step 3 — Remove the Supabase secret~~ — **Not applicable**

`GEMINI_API_KEY` is already absent from Supabase Secrets (owner confirmation, 2026-11-27).

### Step 4 — Commit the local cleanup (separate approval)

Done in the working tree and approved, but not committed: `lib/config/gemini_config.dart` deleted
and `test/no_gemini_dependency_test.dart` added. When the commit is approved, stage **only** these
paths:

```powershell
git add -- lib/config/gemini_config.dart test/no_gemini_dependency_test.dart
```

The old constant stays in git history (`6550f25`). It is not a credential, so **no history
rewrite**.

### Step 5 — GitHub hardening (recommended, independent)

Repository → Settings → *Code security* → enable **Secret scanning** and **Push protection**.

## Verification

| Check | Expected |
| --- | --- |
| Edge Function list (Dashboard or read-only MCP) | 13 functions; the four absent |
| A request to `https://<project-ref>.supabase.co/functions/v1/test-gemini` (and the other three) | 404 / not found |
| Supabase Secrets | No `GEMINI_API_KEY` (already true) |
| `flutter test --no-pub test/no_gemini_dependency_test.dart` | Passes (passes now) |
| `git grep -n -i gemini -- . ':!docs' ':!audit'` after the commit | No output |
| App smoke test: Today's Coach, training plan, Future Self, grocery search | Unchanged |

## Rollback

- **Functions:** none expected. The audit copies allow redeployment, but that would contradict
  ADR 0028 and needs a new owner decision.
- **Commit:** `git revert <commit>`. Not recommended.

## Out of scope here

`dynamic-processor` / `super-worker` (audit §6l), the `generate-training-plan` drift (audit §6p),
and V1–V9, which stay open.
