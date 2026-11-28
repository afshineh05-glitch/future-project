# ADR 0014: Anatomy cards in v1; female cards in v1.x

Status: Accepted by owner (2026-11-26).

## Decision

- v1 uses the existing **172 reviewed male cards** as exercise illustrations for **all users**.
  They are educational exercise references, not representations of the user's body.
- All existing reviewed anatomy assets are preserved.
- Exercises without a reviewed card keep the **"Anatomy coming soon"** placeholder
  ([ADR 0002](0002-anatomy-no-substitutes.md)). A missing card never blocks access to an
  exercise that has sufficient reviewed safety and execution instructions.
- **Female cards come in v1.x** and are **not a launch blocker**. They use the same standard
  template, front/back views and colors: **primary muscles red, secondary muscles orange**
  (already the pipeline convention: `tool/render_anatomy_card.ps1`, checked by
  `tool/validate_anatomy_artwork.ps1`).
- New cards require anatomical-accuracy and muscle-activation review before publishing.
- Future anatomy-model selection is planned **independently of the user's account gender**.

## Code notes

- `ExerciseAnatomyService.resolveTrainingArtwork` already uses the male set for everyone
  ("Training artwork describes the exercise, rather than the signed-in user's body").
- `ExerciseAnatomyService.resolve` / `resolveApproved` still choose by a male/female profile;
  future selection must not depend on account gender (TODO when female cards land).
- Open sub-question: what counts as "sufficient reviewed safety and execution instructions"
  per exercise (catalog has `coaching_cues`, `safety_notes`, `common_mistakes`)? TODO.
