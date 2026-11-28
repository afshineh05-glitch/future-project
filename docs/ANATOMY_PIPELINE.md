# Anatomy pipeline

Subsection of Training (see [FEATURE_MAP.md](FEATURE_MAP.md)). Exercise anatomy cards are
PNGs shown in My Training and the Exercise Library.
Only reviewed **male** cards are published; female cards are all `pending_generation`.

## Flow (from `tool/` scripts and folders)

1. **Generate** — `tool/anatomy_production_agent.ps1` drives batches; providers
   include `tool/openai_anatomy_image_provider.ps1` (default model param
   `gpt-image-1.5`) and `tool/generate_deterministic_male_anatomy.ps1`. Prompt/template
   version in the manifest: `muscleup_anatomy_locked_v4`, template
   `male_neutral_anatomy_master_v4` under `assets/exercises/anatomy/templates/`.
2. **Validate / render** — `tool/validate_anatomy_artwork.ps1`, `tool/render_anatomy_card.ps1`.
3. **Review** — accepted cards land in `anatomy_batches/batch_NNN/male/mu_ex_<id>.png`;
   rejected ones in `anatomy_batches/batch_NNN/rejected/`. Who reviews and how is
   not recorded (UNKNOWN; commit `d1f6abe` says "reviewed").
4. **Publish** — `tool/publish_training_anatomy.ps1`:
   - collects every `mu_ex_*.png` under `anatomy_batches/`, skipping `rejected/` folders
     and names in `$excludedCanonicalNames` (currently only `mu_ex_stair_climber.png`);
     later paths (sorted) win for duplicate names;
   - copies them to `assets/exercises/anatomy/male/`;
   - rewrites the catalog: every exercise reset to `male_anatomy_asset: null`,
     `pending_generation`, then set to `approved` + canonical path iff the file exists.
   - It does not regenerate `canonical-exercise-catalog.ts`; the `anatomyReady` flags
     there must be kept in sync (enforced by test, generator UNKNOWN).
   - It writes the catalog JSON in place — running it modifies tracked files.

## Mapping rule (app side)

`ExerciseAnatomyService.resolveTrainingArtwork(canonicalId, asset, status)` returns
`assets/exercises/anatomy/male/<canonicalId>.png` only when `status == 'approved'`
and `asset` equals exactly that path; anything else → `null`. The UI then shows
"Anatomy coming soon". There is no fallback to legacy anatomy, name-matched art, or
another exercise's card (legacy `legacyExerciseName` fallback removed in `dffe0c0`).
If an approved file fails to load, `errorBuilder` also falls back to the placeholder.

## Current numbers (2026-11-26)

- 172 published male PNGs = 172 catalog `approved` = 172 server `anatomyReady: true`.
- 240 male `pending_generation`; 412 female `pending_generation`.
- Stair Climber: two copies (`mu_ex_stair_climber.png`, `..._production_copy.png`) in
  untracked `anatomy_batches/batch_014/rejected/`; excluded from publish "until a
  separately reviewed source is available" (script comment).
- Stale state files: `anatomy_generation_manifest.json` (2026-09-15) and
  `anatomy_batches/male_anatomy_checkpoint.json` (2026-09-17, `current_batch: batch_009`)
  predate the batch_010–014 work; untracked `anatomy_batches/male_anatomy_generation_progress.json`
  may be newer (not inspected in detail).

## Owner decision (2026-11-26)

v1 shows the reviewed male cards to all users; female cards follow in v1.x with the same
template and red/orange convention, after accuracy review; anatomy model selection will not
depend on account gender ([ADR 0014](decisions/0014-anatomy-cards-v1.md)).

## Changing anatomy safely

- Adding cards changes the 172 count pinned in `canonical_exercise_catalog_test.dart`
  and `exercise_library_catalog_test.dart`, and requires flipping `anatomyReady` in
  `canonical-exercise-catalog.ts`.
- Never point an exercise at another exercise's PNG; the resolver will reject it anyway.
- After republishing, the app's refresh clears the image cache (see [ARCHITECTURE.md](ARCHITECTURE.md)).
