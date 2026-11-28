create table if not exists public.training_strategy_drafts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  strategy jsonb not null,
  training_days integer not null check (training_days between 2 and 6),
  cycle_weeks integer not null default 4 check (cycle_weeks between 1 and 12),
  status text not null default 'ready' check (status in ('ready', 'building', 'failed')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.training_strategy_drafts enable row level security;

drop policy if exists "Users can read their own training strategy" on public.training_strategy_drafts;
create policy "Users can read their own training strategy"
  on public.training_strategy_drafts for select to authenticated
  using (auth.uid() = user_id);

comment on table public.training_strategy_drafts is
  'Short-lived, user-owned Strategy Engine output consumed by generate-training-plan.';
