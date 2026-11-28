-- Training plans now use stable canonical IDs from the bundled 412-item
-- MoveKit catalog. The legacy exercises table is no longer authoritative and
-- does not contain those IDs, so its foreign key rejects otherwise valid plans.
-- Catalog membership is enforced by generate-training-plan before rows reach
-- this table.

alter table public.training_exercises
  drop constraint if exists training_exercises_exercise_id_fkey;

comment on column public.training_exercises.exercise_id is
  'Stable canonical exercise ID validated by the Training Plan generator; not a legacy exercises-table key.';

create index if not exists training_exercises_exercise_id_idx
  on public.training_exercises (exercise_id);
