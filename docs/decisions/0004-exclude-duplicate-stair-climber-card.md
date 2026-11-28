# ADR 0004: Exclude the duplicated Stair Climber anatomy card from publishing

Status: Accepted (temporary)

## Decision

`tool/publish_training_anatomy.ps1` skips `mu_ex_stair_climber.png`. The exercise stays in
the 412-item catalog with `male_anatomy_status: pending_generation`, so it shows
"Anatomy coming soon".

## Evidence

Script comment: the Edge cache contained two copies of the card; keep it out "until a
separately reviewed source is available". Both copies are in untracked
`anatomy_batches/batch_014/rejected/`.

## TODO

No test enforces the exclusion. Remove the exclusion only after a reviewed card exists,
and update the 172 counts and the server `anatomyReady` flag together.
