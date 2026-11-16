-- Narrow operational feeds: they contain actor identifiers, raw activity
-- payloads, organization membership counts, or repair error details.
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

create or replace function public.riverways_activity_feed(
  p_limit int default 100,
  p_event_type text default null,
  p_severity text default null,
  p_business_id uuid default null,
  p_actor_email text default null
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare r jsonb;
begin
  if not public.has_riverways_permission('platform.activity.read') then return jsonb_build_object('authorized',false); end if;
  if length(coalesce(p_actor_email,'')) > 320 then return jsonb_build_object('authorized',true,'error','Actor filter is too long.'); end if;
  select jsonb_agg(t) into r from (
    select id, event_type, actor_email, business_name, feature, result,
           severity, service, correlation_id, payload, created_at
    from public.platform_activity_events
    where (p_event_type is null or event_type = p_event_type)
      and (p_severity is null or severity = p_severity)
      and (p_business_id is null or business_id = p_business_id)
      and (p_actor_email is null or actor_email ilike p_actor_email)
    order by created_at desc
    limit least(greatest(coalesce(p_limit,100),1),200)
  ) t;
  return jsonb_build_object('authorized', true, 'events', coalesce(r,'[]'::jsonb));
end $$;

create or replace function public.riverways_org_activity(p_business_id uuid)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_counts jsonb; v_recent jsonb; v_members int; v_name text;
begin
  if not public.has_riverways_permission('platform.org_activity.read') then return jsonb_build_object('authorized',false); end if;
  v_name := (select name from public.businesses where id = p_business_id);
  v_members := (select count(*) from public.staff where business_id = p_business_id);
  select coalesce(jsonb_object_agg(feature, n),'{}'::jsonb) into v_counts from (
    select feature, count(*) n from public.platform_activity_events
    where business_id = p_business_id and feature is not null group by feature) t;
  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, actor_email, feature, severity, created_at
    from public.platform_activity_events where business_id = p_business_id
    order by created_at desc limit 25) t;
  return jsonb_build_object('authorized',true,'business',v_name,'members',v_members,
                            'feature_counts',v_counts,'recent',v_recent);
end $$;

create or replace function public.riverways_self_healing()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_detected int := 0; v_repaired int := 0; v_failed int := 0;
  v_awaiting int := 0; v_rolled_back int := 0; v_recent jsonb := '[]'::jsonb;
begin
  if not public.has_riverways_permission('platform.integrity.read') then return jsonb_build_object('authorized',false); end if;
  if to_regclass('public.integrity_findings') is not null then
    execute 'select count(*) from public.integrity_findings' into v_detected;
  end if;
  if to_regclass('public.integrity_repairs') is not null then
    execute 'select count(*) filter (where status=''succeeded''), count(*) filter (where status=''failed''), count(*) filter (where status=''approval_required''), count(*) filter (where status=''rolled_back'') from public.integrity_repairs'
      into v_repaired, v_failed, v_awaiting, v_rolled_back;
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select rule_key, repair_action, status, dry_run, started_at, completed_at, error_message from public.integrity_repairs order by created_at desc limit 25) t'
      into v_recent;
  end if;
  return jsonb_build_object('authorized',true,
    'detected', v_detected, 'repaired', v_repaired, 'failed', v_failed,
    'awaiting_approval', v_awaiting, 'rolled_back', v_rolled_back,
    'recent_repairs', v_recent);
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_activity_feed(integer,text,text,uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_activity_feed(integer,text,text,uuid,text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.riverways_org_activity(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_org_activity(uuid) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.riverways_self_healing() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_self_healing() TO authenticated, service_role;
