-- Atomic per-user rate limiting for Edge Functions (analyze-meal,
-- my-why-recovery-key, todays-coach). Called only with the service role from
-- server code; never callable by anon or authenticated clients.
-- LOCAL ONLY: not applied to production (see docs/DEPLOYMENT_PLAN_2026-11-26.md).

create table if not exists public.edge_function_rate_limits (
  user_id uuid not null references auth.users(id) on delete cascade,
  bucket text not null check (bucket ~ '^[a-z0-9_]{1,64}$'),
  window_start timestamptz not null,
  request_count integer not null default 0 check (request_count >= 0),
  primary key (user_id, bucket, window_start)
);

create index if not exists edge_function_rate_limits_window_idx
  on public.edge_function_rate_limits (window_start);

alter table public.edge_function_rate_limits enable row level security;
revoke all on public.edge_function_rate_limits from anon, authenticated;

comment on table public.edge_function_rate_limits is
  'Fixed-window request counters per user and bucket. No personal content. Old windows can be pruned.';

create or replace function public.consume_edge_rate_limit(
  p_user_id uuid,
  p_bucket text,
  p_limit integer,
  p_window_seconds integer
)
returns table (allowed boolean, request_count integer, retry_after_seconds integer)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_window_start timestamptz;
  v_count integer;
begin
  if p_user_id is null
    or p_bucket is null or p_bucket !~ '^[a-z0-9_]{1,64}$'
    or p_limit is null or p_limit < 1 or p_limit > 10000
    or p_window_seconds is null or p_window_seconds < 1 or p_window_seconds > 2678400 then
    raise exception 'invalid rate limit arguments';
  end if;

  v_window_start := to_timestamp(
    floor(extract(epoch from now()) / p_window_seconds) * p_window_seconds
  );

  -- The upsert takes a row lock, so concurrent calls are serialized and every
  -- request is counted exactly once.
  insert into public.edge_function_rate_limits as limits (user_id, bucket, window_start, request_count)
  values (p_user_id, p_bucket, v_window_start, 1)
  on conflict (user_id, bucket, window_start)
  do update set request_count = limits.request_count + 1
  returning limits.request_count into v_count;

  return query select
    v_count <= p_limit,
    v_count,
    case
      when v_count <= p_limit then 0
      else greatest(
        1,
        ceil(extract(epoch from (v_window_start + make_interval(secs => p_window_seconds) - now())))::integer
      )
    end;
end;
$$;

revoke all on function public.consume_edge_rate_limit(uuid, text, integer, integer) from public, anon, authenticated;
grant execute on function public.consume_edge_rate_limit(uuid, text, integer, integer) to service_role;

-- Optional housekeeping (run on a schedule once approved):
-- delete from public.edge_function_rate_limits where window_start < now() - interval '35 days';
