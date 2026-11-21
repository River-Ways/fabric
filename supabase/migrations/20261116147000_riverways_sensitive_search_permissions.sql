-- Highly identifying cross-user search is reserved to the platform owner.
-- This does not grant support/auditor access to auth.users or event payload search.
create or replace function public.has_riverways_permission(p_permission text)
returns boolean
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  select
    coalesce(public.is_riverways_admin(), false)
    and exists (
      select 1
      from public.riverways_platform_role_grants g
      where g.user_id = auth.uid()
        and g.revoked_at is null
        and case p_permission
          when 'platform.governance' then g.role_key = 'platform_owner'
          when 'platform.accounts.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.errors.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.operations.read' then g.role_key in ('platform_owner','platform_admin','auditor')
          when 'platform.accounts.manage' then g.role_key in ('platform_owner','platform_admin')
          when 'security.reports.read' then g.role_key in ('platform_owner','security_admin')
          when 'security.reports.manage' then g.role_key in ('platform_owner','security_admin')
          when 'security.audit.read' then g.role_key in ('platform_owner','security_admin','auditor')
          when 'support.cases.read' then g.role_key in ('platform_owner','platform_admin','support_operator')
          when 'finance.operations' then g.role_key in ('platform_owner','finance_admin')
          when 'platform.audit.read' then g.role_key in ('platform_owner','auditor')
          else false
        end
    );
$$;

create or replace function public.riverways_user_activity(p_email text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_counts jsonb; v_recent jsonb;
begin
  if not public.has_riverways_permission('platform.user_activity.read') then return jsonb_build_object('authorized',false); end if;
  if length(coalesce(p_email,'')) > 320 then return jsonb_build_object('authorized',true,'error','Email lookup is too long.'); end if;
  select coalesce(jsonb_object_agg(event_type, n),'{}'::jsonb) into v_counts from (
    select event_type, count(*) n from public.platform_activity_events
    where actor_email = p_email group by event_type) t;
  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, feature, result, severity, created_at
    from public.platform_activity_events where actor_email = p_email
    order by created_at desc limit 50) t;
  return jsonb_build_object('authorized',true,'counts',v_counts,'recent',v_recent);
end $$;

create or replace function public.riverways_global_search(p_q text)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_q text := coalesce(trim(p_q),'');
  v_users jsonb; v_orgs jsonb; v_events jsonb; v_incidents jsonb; v_rpcs jsonb;
begin
  if not public.has_riverways_permission('platform.global_search.read') then return jsonb_build_object('authorized',false); end if;
  if length(v_q) > 120 then return jsonb_build_object('authorized',true,'error','Search query is too long.'); end if;
  if v_q = '' then return jsonb_build_object('authorized',true,'users','[]'::jsonb,'organizations','[]'::jsonb,'events','[]'::jsonb,'incidents','[]'::jsonb,'rpcs','[]'::jsonb); end if;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_users from (
    select email, created_at from auth.users
    where email ilike '%'||v_q||'%' order by created_at desc limit 10) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_orgs from (
    select id, name, industry from public.businesses
    where name ilike '%'||v_q||'%' order by name limit 10) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_events from (
    select event_type, feature, severity, created_at from public.platform_activity_events
    where event_type ilike '%'||v_q||'%' or feature ilike '%'||v_q||'%' or payload::text ilike '%'||v_q||'%'
    order by created_at desc limit 20) t;

  v_incidents := '[]'::jsonb;
  if to_regclass('public.platform_incidents') is not null then
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select id, title, status, opened_at as created_at from public.platform_incidents where title ilike ''%''||$1||''%'' order by opened_at desc limit 10) t'
      into v_incidents using v_q;
  end if;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_rpcs from (
    select proname from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname ilike '%'||v_q||'%' order by proname limit 20) t;

  return jsonb_build_object('authorized',true,'users',v_users,'organizations',v_orgs,
                            'events',v_events,'incidents',v_incidents,'rpcs',v_rpcs);
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_user_activity(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_user_activity(text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.riverways_global_search(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_global_search(text) TO authenticated, service_role;
