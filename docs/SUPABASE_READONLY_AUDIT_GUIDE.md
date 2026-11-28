# How to finish the Supabase audit safely (beginner guide)

Goal: give an agent (or yourself) what is needed to finish
[BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) **without changing anything** and
**without sharing secrets**.

## Golden rules

1. **Never paste secrets into a chat**: no passwords, access tokens, service-role keys, API keys
   or full connection strings.
2. Only **read**. Run only the `select` queries below; never run `insert`, `update`, `delete`,
   `drop`, `alter`, `create`, `grant` or `truncate`.
3. Never run `supabase db push`, `supabase db reset`, `supabase migration repair`,
   `supabase functions deploy` or `supabase secrets set` for this audit.
4. Before you share any output, read it and remove anything that looks like a key, token,
   password, email address or personal data.

## Part A — Get the two missing function sources (easiest way: dashboard)

1. Sign in at supabase.com and open the MuscleUp project.
2. Go to **Edge Functions**.
3. Open **todays-coach**. Find its code (the "Code" or "Details" view).
4. Copy the code into a new file in this repo at
   `supabase/functions/todays-coach/index.ts` (create the folder). Do the same for
   **analyze-meal** → `supabase/functions/analyze-meal/index.ts`.
5. Check the copied code: if it contains a literal key or password, **remove it** and write
   `Deno.env.get("NAME")` instead. Real keys belong only in Supabase **Secrets**.
6. Don't commit yet. Tell the agent the files are there; it will review them read-only.

### Alternative: Supabase CLI (more technical)

Uses `npx` (Node.js is already installed); no global install needed.

```powershell
npx supabase login
```

`login` opens a browser; the token is stored on your computer, not in the chat.

```powershell
npx supabase functions download todays-coach
```

```powershell
npx supabase functions download analyze-meal
```

Run these from the project folder (`C:\Users\afshi\future_project`); it is already linked to
the project (`supabase/.temp/project-ref`). They only **download**; they do not change the
deployed functions.

## Part B — Read the schema, access rules and storage settings (SQL editor)

1. In the dashboard, open **SQL Editor** → **New query**.
2. Paste the queries from [BACKEND_AUDIT_2026-11-26.md](BACKEND_AUDIT_2026-11-26.md) §7, wrapped
   in a **read-only transaction** so nothing can change even by mistake:

```sql
begin;
set transaction read only;

-- paste the §7 queries here, one after another

rollback;
```

3. Run them. The results show columns, row-level security, policies, triggers, foreign keys,
   indexes, applied migrations and storage buckets/policies.
4. Export or copy the results (CSV or text). Check them for secrets or personal data (the
   queries return structure and counts, not user rows; the one count query returns only a
   number).
5. Save them as files in the repo, for example `docs/audit_results/2026-11-26/*.csv`, and
   tell the agent. Don't commit unless you decide to.

## Part C — What the agent will do next (read-only)

- Mark each item in the audit as Verified / Missing / Unknown.
- Answer: does `meal-images` exist, and is it public? Who writes `workout_sessions` (triggers or
  functions)? What RLS protects `user_foundations`, `meal_scans`, the training tables and
  `coach_daily_history`?
- Review the two function sources for AI provider, prompts, safety rules and auth handling.
- Propose (not apply) baseline migrations and fixes for your approval.

## Step 9 — recover `test2` safely (next audit step)

1. In Supabase Dashboard, open **Edge Functions → test2 → Code**.
2. Create this new local folder (do not overwrite another audit copy):
   `C:\Users\afshi\future_project\audit\deployed_functions\2026-11-26\test2\`.
3. Save every displayed source file there with its original relative name and UTF-8 encoding.
   Do not edit the dashboard source and do not click Deploy, Test or Invoke.
4. Before saving/sharing, inspect the copy locally. If a literal secret is present, replace only
   its value with `<REDACTED>` in the **audit copy**. Never paste the real value into chat. Do not
   replace normal calls such as `Deno.env.get("GEMINI_API_KEY")`; those contain a variable name,
   not the secret.
5. Open **test2 → Settings** and record whether **Verify JWT** is ON or OFF. Do not change it.
6. If invocation/log counts are already visible, record only aggregate counts/time ranges and
   redact user data, tokens, prompts, request bodies and provider responses. Do not generate a new
   invocation to obtain statistics.
7. Report only:
   - relative filenames and byte sizes;
   - whether any literal secret was redacted (yes/no only);
   - Verify JWT ON/OFF;
   - already-visible aggregate invocation statistics, or “not collected”.

Do not invoke, deploy, delete or modify `test2`; do not inspect or change Supabase Secrets; do not
commit or push. The agent will then verify completeness, dependencies, authentication, privacy,
cost/error exposure and Canada-v1 necessity before proceeding to Step 10.

## If something goes wrong

- If you accidentally pasted a secret anywhere: rotate it in the Supabase dashboard
  (Project Settings → API / Database) right away.
- If a query errors, stop and share only the error message, without any credentials.

## Option C — Supabase MCP for Claude Code (read-only, added 2026-11-27)

Configured locally (untracked files, nothing deployed):

- `.mcp.json` — server `supabase`, Supabase's hosted MCP endpoint with
  `project_ref=<this project only>`, `read_only=true`, `features=functions` (Edge Functions tools
  only; database, storage and account tools are not loaded). No key or token is stored in the
  file; sign-in happens in the browser (OAuth).
- `.claude/settings.local.json` — denies every Supabase write/execute tool even if offered:
  `deploy_edge_function`, `apply_migration`, `execute_sql`, branch create/delete/merge/reset/
  rebase, `create_project`, `pause_project`, `restore_project`, `confirm_cost`,
  `update_storage_config`.

Rules for any agent using it: list and read function source only; save copies into a **new**
`audit/deployed_functions/<date>/<name>/` folder (never overwrite an existing copy); never print
secrets; do not read personal user records. Enable the `database` feature group later only with
owner approval, and keep `read_only=true`.

Connect (owner): open a new Claude Code session in this folder, approve the project MCP server
from `.mcp.json`, then sign in to Supabase in the browser when asked (`/mcp` → `supabase` →
Authenticate in the Claude Code terminal). A session that was already running before `.mcp.json`
existed cannot load it.

## Status after Steps 9–12 (2026-11-27, via MCP)

Steps 9–12 (`test2`, `dynamic-processor`, `rapid-worker`, `super-worker`) were retrieved through
the read-only MCP server and reviewed (audit §6k–§6m) — no manual copying needed. MCP tools seen:
only `list_edge_functions` and `get_edge_function`.

Next (audit §6n):
- **A. Remaining Edge Functions** — `generate-training-plan` first, then `generate-future-self`,
  `grocery-search`, `nutrition-engine`, `resolve-food-image`, `exercise-video`,
  `test-spoonacular-food-images`. Uses the existing `functions` feature group; no new permission.
- **B. Database and storage** — requires the owner to approve adding `database` (and later
  `storage`) to `features=` in `.mcp.json`, keeping `read_only=true`. Until approved, use the
  read-only SQL in Part B above. Queries return metadata and counts only, never user rows.
