# ADR 0002: Show "Anatomy coming soon" instead of substitute artwork

Status: Accepted

## Decision

An exercise shows anatomy art only if its own canonical PNG
(`assets/exercises/anatomy/male/<canonical_id>.png`) is published with status `approved`.
Otherwise the UI shows "Anatomy coming soon". No legacy, name-matched, or other-exercise
artwork is used. Anatomy readiness does not restrict which exercises the generator may pick.

## Evidence

- `ExerciseAnatomyService.resolveTrainingArtwork` doc comment ("Legacy, non-canonical
  anatomy paths are deliberately rejected").
- `generate-training-plan/index.ts` comment: client "never substitutes unrelated artwork".
- `dffe0c0` removed the legacy-name fallback and the `anatomyReady` filter; tests assert both.

## Open question

`TrainingAnatomyRepairService` (from `4db1ef3`) can replace a saved plan *exercise* with
an anatomy-ready one. The uncommitted working tree stops hiding unmatched rows, which
makes that repair path unreachable (confirmed 2026-11-26; risk R5 in CURRENT_STATE). Whether exercise replacement should remain
is UNKNOWN — see [CURRENT_STATE.md](../CURRENT_STATE.md).
