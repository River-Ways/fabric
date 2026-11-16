-- Aggregate platform adoption metrics are operational-read scope; no user-level
-- identifiers or raw event payloads are returned by this RPC.
create or replace function public.riverways_platform_analytics()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_dau int; v_wau int; v_mau int; v_signups30 int; v_orgs int;
  v_modules jsonb := '[]'::jsonb; v_ai_30d int := 0;
begin
  if not public.has_riverways_permission('platform.operations.read') then return jsonb_build_object('authorized',false); end if;

  select count(distinct actor_id) into v_dau from public.platform_activity_events
    where created_at > now() - interval '1 day' and actor_id is not null;
  select count(distinct actor_id) into v_wau from public.platform_activity_events
    where created_at > now() - interval '7 days' and actor_id is not null;
  select count(distinct actor_id) into v_mau from public.platform_activity_events
    where created_at > now() - interval '30 days' and actor_id is not null;

  v_signups30 := (select count(*) from auth.users where created_at > now() - interval '30 days');
  v_orgs := (select count(*) from public.businesses);

  if to_regclass('public.usage_events') is not null then
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select component as module, count(*) as touches, count(distinct business_id) as businesses from public.usage_events where created_at > now() - interval ''30 days'' group by component order by touches desc limit 20) t'
      into v_modules;
  end if;

  v_ai_30d := (select count(*) from public.platform_activity_events
               where event_type like 'ai.%' and created_at > now() - interval '30 days');

  return jsonb_build_object('authorized',true,
    'dau', v_dau, 'wau', v_wau, 'mau', v_mau,
    'signups_30d', v_signups30, 'organizations', v_orgs,
    'module_adoption_30d', v_modules, 'ai_events_30d', v_ai_30d);
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_platform_analytics() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_platform_analytics() TO authenticated, service_role;
