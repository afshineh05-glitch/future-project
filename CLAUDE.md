# CLAUDE.md

MuscleUp: a Flutter + Supabase personal fitness app (training, coaching, nutrition,
vision/motivation, progress). Claude and Codex share one knowledge base in `docs/`;
[AGENTS.md](AGENTS.md) carries the same rules.

Reading order:
1. [docs/HANDOFF.md](docs/HANDOFF.md): session protocol and rules
2. [docs/README.md](docs/README.md): index of the full knowledge base
3. [docs/CURRENT_STATE.md](docs/CURRENT_STATE.md): what is built, uncommitted work, risks

Non-negotiables:
- The worktree contains the owner's uncommitted work. Never reset, revert, stash,
  clean, or delete it. Do not commit or push unless asked.
- Never print or move secrets (`lib/config/*_config.dart`, Supabase env vars).
- Ground statements in code/tests/git history; mark unknown intent as UNKNOWN/TODO.
- AI is OpenAI only in v1. Never add Gemini (SDK, endpoint, key or config) or another
  provider; `test/no_gemini_dependency_test.dart` enforces it ([ADR 0028](docs/decisions/0028-no-gemini-in-v1.md)).
