-- Narrow the first two operational readers. Existing console access remains
-- unchanged for all other RPCs until each payload has its own review.
-- Security Center contains actor email/security event metadata.
-- Error Center contains incident messages and tenant identifiers.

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

create or replace function public.riverways_security_center()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_failed_login int := 0; v_mfa_fail int := 0; v_perm_change int := 0;
  v_admin_actions int := 0; v_critical jsonb := '[]'::jsonb; v_suspicious int := 0;
begin
  if not public.has_riverways_permission('security.audit.read') then return jsonb_build_object('authorized',false); end if;

  select
    count(*) filter (where event_type in ('user.sign_in_failed','auth.failed')),
    count(*) filter (where event_type = 'auth.mfa_failed'),
    count(*) filter (where event_type like 'security.permission_%'),
    count(*) filter (where severity in ('error','critical'))
  into v_failed_login, v_mfa_fail, v_perm_change, v_suspicious
  from public.platform_activity_events
  where created_at > now() - interval '30 days';

  if to_regclass('public.security_audit_log') is not null then
    execute 'select count(*) from public.security_audit_log where created_at > now() - interval ''30 days'''
      into v_admin_actions;
    -- Pre-auth failures are logged here (emit_platform_activity needs a
    -- session, so failed logins can't reach the activity stream).
    execute 'select coalesce(count(*) filter (where success = false and (event_type ilike ''%login%'' or event_type ilike ''%sign_in%'' or event_type ilike ''%auth%'')), 0) from public.security_audit_log where created_at > now() - interval ''30 days'''
      into v_failed_login;
    v_failed_login := v_failed_login + (select count(*) from public.platform_activity_events
      where event_type in ('user.sign_in_failed','auth.failed') and created_at > now() - interval '30 days');
  end if;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_critical from (
    select event_type, actor_email, feature, result, created_at
    from public.platform_activity_events
    where severity in ('warn','error','critical')
    order by created_at desc limit 25) t;

  return jsonb_build_object('authorized',true,
    'failed_logins', v_failed_login, 'mfa_failures', v_mfa_fail,
    'permission_changes', v_perm_change, 'admin_actions', v_admin_actions,
    'rls_violations', null, 'tenant_isolation_violations', null,
    'suspicious', v_suspicious, 'critical_stream', v_critical);
end $$;

create or replace function public.riverways_error_center()
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare v_incidents jsonb := '[]'::jsonb; v_recent jsonb := '[]'::jsonb;
begin
  if not public.has_riverways_permission('platform.errors.read') then return jsonb_build_object('authorized',false); end if;
  if to_regclass('public.platform_incidents') is not null then
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select id, title, status, severity, opened_at as created_at, closed_at as resolved_at from public.platform_incidents order by opened_at desc limit 50) t'
      into v_incidents;
  end if;
  if to_regclass('public.platform_error_events') is not null then
    execute 'select coalesce(jsonb_agg(t),''[]''::jsonb) from (select id, source, source_detail, severity, message, business_id, captured_at, resolved_at from public.platform_error_events order by captured_at desc limit 50) t'
      into v_recent;
  end if;
  return jsonb_build_object('authorized',true,'incidents',v_incidents,'recent_errors',v_recent);
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_security_center() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_security_center() TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.riverways_error_center() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_error_center() TO authenticated, service_role;
