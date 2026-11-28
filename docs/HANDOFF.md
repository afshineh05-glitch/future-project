# Handoff protocol (shared by Codex and Claude)

`AGENTS.md` (Codex) and `CLAUDE.md` (Claude) both point here and to
[README.md](README.md), which lists the full reading order.

## Start of session

1. Run `git status --short` and compare with [CURRENT_STATE.md](CURRENT_STATE.md) §1.
   The worktree holds the owner's uncommitted work.
2. Read, in order: [README.md](README.md) → [CURRENT_STATE.md](CURRENT_STATE.md) →
   [PRODUCT_VISION.md](PRODUCT_VISION.md) → [LAUNCH_SCOPE.md](LAUNCH_SCOPE.md) →
   [ROADMAP.md](ROADMAP.md) → [FEATURE_MAP.md](FEATURE_MAP.md) →
   [ARCHITECTURE.md](ARCHITECTURE.md) → topic docs for the area you will touch.
3. For the area you will touch, open the code and tests named in the docs and confirm the
   facts are still true. Docs can be stale; code wins.

## Rules for every session

- Never reset, revert, stash, clean, checkout over, or delete files you did not create.
  Never commit or push unless the user explicitly asks.
- Never print or copy secrets: `lib/config/*_config.dart`, Supabase function env vars.
- Do not touch Supabase data, deployed functions, or external services unless asked.
- Never run `flutter pub upgrade`; `pubspec.yaml`/`pubspec.lock` carry uncommitted changes.
- Ground statements in code/tests/migrations/`git log`. Unknown intent → `UNKNOWN` / `TODO`
  and a precise owner question; never invent rationale.
- Respect pinned contracts: 412 catalog IDs, 172 approved male cards, server allowlist sync,
  "Anatomy coming soon" without substitutes ([DATA_MODEL.md](DATA_MODEL.md)). Changing them
  means updating the tests that pin them.
- Coaching decisions go in deterministic engines with tests, not in prompts
  ([ADR 0005](decisions/0005-deterministic-coach-engines.md)).
- Provider keys stay in edge functions ([ADR 0007](decisions/0007-provider-secrets-server-side.md)).

## Before you finish

1. Run `git diff --check` and the relevant suites from [TESTING.md](TESTING.md); report which
   you ran, their results, and which you skipped and why.
2. Update [CURRENT_STATE.md](CURRENT_STATE.md) if you changed a fact, count, risk or
   milestone. Add an ADR in `docs/decisions/` only for a decision the user made or the code
   clearly encodes.
3. Final message: files changed, commands run and results, open questions for the owner.
