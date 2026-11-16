-- AI activity contains actor email identifiers. Limit it to platform owner/admin
-- and harden the event-duration aggregate and caller-controlled row limit.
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
          when 'platform.ai_activity.read' then g.role_key in ('platform_owner','platform_admin')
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

create or replace function public.riverways_ai_activity(p_limit int default 100)
returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_requests int; v_completed int; v_failed int;
  v_avg_ms numeric; v_features jsonb; v_recent jsonb;
begin
  if not public.has_riverways_permission('platform.ai_activity.read') then return jsonb_build_object('authorized',false); end if;
  select
    count(*) filter (where event_type like 'ai.%'),
    count(*) filter (where result = 'completed'),
    count(*) filter (where result = 'failed'),
    avg(case when payload->>'duration_ms' ~ '^[0-9]+(\.[0-9]+)?$' then (payload->>'duration_ms')::numeric end)
  into v_requests, v_completed, v_failed, v_avg_ms
  from public.platform_activity_events
  where event_type like 'ai.%';

  select coalesce(jsonb_object_agg(feature, n),'{}'::jsonb) into v_features from (
    select feature, count(*) n from public.platform_activity_events
    where event_type like 'ai.%' and feature is not null group by feature) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, actor_email, feature, result, severity,
           payload->>'duration_ms' as duration_ms, created_at
    from public.platform_activity_events
    where event_type like 'ai.%'
    order by created_at desc limit least(greatest(coalesce(p_limit,100),1),200)) t;

  return jsonb_build_object('authorized',true,
    'requests',v_requests,'completed',v_completed,'failed',v_failed,
    'avg_duration_ms', v_avg_ms,
    'success_rate', case when v_requests = 0 then null
                         else round(100.0*v_completed/nullif(v_requests,0),1) end,
    'by_feature', v_features, 'recent', v_recent);
end $$; then (payload->>'duration_ms')::numeric end)
  into v_requests, v_completed, v_failed, v_avg_ms
  from public.platform_activity_events
  where event_type like 'ai.%';

  select coalesce(jsonb_object_agg(feature, n),'{}'::jsonb) into v_features from (
    select feature, count(*) n from public.platform_activity_events
    where event_type like 'ai.%' and feature is not null group by feature) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, actor_email, feature, result, severity,
           payload->>'duration_ms' as duration_ms, created_at
    from public.platform_activity_events
    where event_type like 'ai.%'
    order by created_at desc limit least(coalesce(p_limit,100),500)) t;

  return jsonb_build_object('authorized',true,
    'requests',v_requests,'completed',v_completed,'failed',v_failed,
    'avg_duration_ms', v_avg_ms,
    'success_rate', case when v_requests = 0 then null
                         else round(100.0*v_completed/nullif(v_requests,0),1) end,
    'by_feature', v_features, 'recent', v_recent);
end $$;
 then (payload->>'duration_ms')::numeric end)
  into v_requests, v_completed, v_failed, v_avg_ms
  from public.platform_activity_events
  where event_type like 'ai.%';

  select coalesce(jsonb_object_agg(feature, n),'{}'::jsonb) into v_features from (
    select feature, count(*) n from public.platform_activity_events
    where event_type like 'ai.%' and feature is not null group by feature) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, actor_email, feature, result, severity,
           payload->>'duration_ms' as duration_ms, created_at
    from public.platform_activity_events
    where event_type like 'ai.%'
    order by created_at desc limit least(greatest(coalesce(p_limit,100),1),200)) t;

  return jsonb_build_object('authorized',true,
    'requests',v_requests,'completed',v_completed,'failed',v_failed,
    'avg_duration_ms', v_avg_ms,
    'success_rate', case when v_requests = 0 then null
                         else round(100.0*v_completed/nullif(v_requests,0),1) end,
    'by_feature', v_features, 'recent', v_recent);
end $$; then (payload->>'duration_ms')::numeric end)
  into v_requests, v_completed, v_failed, v_avg_ms
  from public.platform_activity_events
  where event_type like 'ai.%';

  select coalesce(jsonb_object_agg(feature, n),'{}'::jsonb) into v_features from (
    select feature, count(*) n from public.platform_activity_events
    where event_type like 'ai.%' and feature is not null group by feature) t;

  select coalesce(jsonb_agg(t),'[]'::jsonb) into v_recent from (
    select event_type, actor_email, feature, result, severity,
           payload->>'duration_ms' as duration_ms, created_at
    from public.platform_activity_events
    where event_type like 'ai.%'
    order by created_at desc limit least(coalesce(p_limit,100),500)) t;

  return jsonb_build_object('authorized',true,
    'requests',v_requests,'completed',v_completed,'failed',v_failed,
    'avg_duration_ms', v_avg_ms,
    'success_rate', case when v_requests = 0 then null
                         else round(100.0*v_completed/nullif(v_requests,0),1) end,
    'by_feature', v_features, 'recent', v_recent);
end $$;
