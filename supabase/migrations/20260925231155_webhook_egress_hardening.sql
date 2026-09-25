-- Webhook egress hardening: atomic rate limit for outbound dispatch.
-- The edge function uses the service_role client; direct client roles cannot execute this control.

create or replace function public.check_edge_rate_limit(
  p_identifier text,
  p_action text,
  p_max_attempts integer,
  p_window_seconds integer
)
returns boolean
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_now timestamptz := now();
  v_attempts integer;
  v_last_attempted_at timestamptz;
begin
  if nullif(trim(p_identifier), '') is null
     or nullif(trim(p_action), '') is null
     or p_max_attempts < 1
     or p_window_seconds < 1 then
    return false;
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended(trim(p_identifier) || ':' || trim(p_action), 0)
  );

  select attempts, last_attempted_at
    into v_attempts, v_last_attempted_at
  from public.auth_rate_limits
  where identifier = trim(p_identifier)
    and action = trim(p_action)
  for update;

  if not found then
    insert into public.auth_rate_limits(identifier, action, attempts, last_attempted_at)
    values (trim(p_identifier), trim(p_action), 1, v_now);
    return true;
  end if;

  if v_last_attempted_at <= v_now - make_interval(secs => p_window_seconds) then
    update public.auth_rate_limits
       set attempts = 1, last_attempted_at = v_now, locked_until = null
     where identifier = trim(p_identifier) and action = trim(p_action);
    return true;
  end if;

  if v_attempts >= p_max_attempts then
    return false;
  end if;

  update public.auth_rate_limits
     set attempts = attempts + 1, last_attempted_at = v_now
   where identifier = trim(p_identifier) and action = trim(p_action);

  return true;
end;
$$;

revoke all on function public.check_edge_rate_limit(text, text, integer, integer) from public, anon, authenticated;
grant execute on function public.check_edge_rate_limit(text, text, integer, integer) to service_role;
