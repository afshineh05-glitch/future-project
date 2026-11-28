create table if not exists public.proactive_coach_interventions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  signal_type text not null check (signal_type in (
    'missedRoutineRisk', 'returnAfterGap', 'repeatedShortenedWorkouts',
    'recoveryAdherenceRelationship', 'nutritionRhythm', 'strongRoutine',
    'weeklyPriorityDrift', 'bodyProgressContext'
  )),
  detected_at timestamptz not null,
  local_date date not null,
  priority text not null check (priority in ('low', 'medium', 'high')),
  confidence_band text not null check (confidence_band in ('emerging', 'established', 'strong')),
  evidence jsonb not null check (jsonb_typeof(evidence) = 'array'),
  source_pattern_fingerprints jsonb not null default '[]'::jsonb
    check (jsonb_typeof(source_pattern_fingerprints) = 'array'),
  related_mission_id text,
  related_weekly_priority text,
  expires_at timestamptz not null,
  dedupe_fingerprint text not null check (
    dedupe_fingerprint ~ '^v1:' and char_length(dedupe_fingerprint) <= 320
  ),
  safety_class text not null check (safety_class in (
    'general', 'recoveryAware', 'safetySensitive'
  )),
  recommended_coach_action text not null check (recommended_coach_action in (
    'reviewTodayMission', 'openAdjustPlan', 'useShorterWorkoutOption',
    'reviewRecoveryGuidance', 'openNutritionPlan', 'continueCurrentRoutine',
    'reviewWeeklyMission', 'reviewBodyProgress'
  )),
  status text not null default 'active' check (status in (
    'active', 'shown', 'dismissed', 'resolved', 'expired'
  )),
  status_changed_at timestamptz,
  fallback_copy jsonb not null check (jsonb_typeof(fallback_copy) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, dedupe_fingerprint),
  constraint proactive_signal_expiration check (expires_at > detected_at)
);

create index if not exists proactive_coach_current_user_idx
  on public.proactive_coach_interventions (user_id, local_date desc, priority desc)
  where status in ('active', 'shown');

alter table public.proactive_coach_interventions enable row level security;

create policy "Users can select their own proactive coach interventions"
  on public.proactive_coach_interventions for select to authenticated
  using ((select auth.uid()) = user_id);
create policy "Users can insert their own proactive coach interventions"
  on public.proactive_coach_interventions for insert to authenticated
  with check ((select auth.uid()) = user_id);
create policy "Users can update their own proactive coach interventions"
  on public.proactive_coach_interventions for update to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy "Users can delete their own proactive coach interventions"
  on public.proactive_coach_interventions for delete to authenticated
  using ((select auth.uid()) = user_id);