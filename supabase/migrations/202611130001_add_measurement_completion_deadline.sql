alter table public.user_foundations
  add column if not exists measurements_skipped_at timestamptz,
  add column if not exists measurements_due_at timestamptz,
  add column if not exists measurements_completed_at timestamptz;

comment on column public.user_foundations.measurements_due_at is
  'Seven-day completion deadline created when measurements are first skipped.';

create or replace function public.start_measurement_completion_deadline(
  p_user_id uuid,
  p_due_at timestamptz
)
returns table (
  measurements_skipped_at timestamptz,
  measurements_due_at timestamptz,
  measurements_completed_at timestamptz
)
language plpgsql
security invoker
set search_path = public
as $$
begin
  if p_user_id <> auth.uid() then
    raise exception 'Cannot update another user';
  end if;

  insert into public.user_foundations (
    user_id,
    measurements_skipped_at,
    measurements_due_at
  ) values (
    p_user_id,
    now(),
    p_due_at
  )
  on conflict (user_id) do update set
    measurements_skipped_at = coalesce(
      user_foundations.measurements_skipped_at,
      excluded.measurements_skipped_at
    ),
    measurements_due_at = coalesce(
      user_foundations.measurements_due_at,
      excluded.measurements_due_at
    );

  return query
  select
    f.measurements_skipped_at,
    f.measurements_due_at,
    f.measurements_completed_at
  from public.user_foundations f
  where f.user_id = p_user_id;
end;
$$;

grant execute on function public.start_measurement_completion_deadline(uuid, timestamptz)
  to authenticated;

