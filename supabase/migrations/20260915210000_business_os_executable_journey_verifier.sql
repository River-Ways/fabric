create or replace function public.verify_business_os_journeys(p_business_id uuid default null)
returns uuid
language plpgsql
security definer
set search_path = public, extensions, pg_temp
as $$
declare
  v_run uuid := gen_random_uuid();
  j record;
  target text;
  ok boolean;
  observed text;
  event_ok boolean;
  handler_ok boolean;
  workflow_ok boolean;
  graph_ok boolean;
  audit_ok boolean;
begin
  -- This verifier is deliberately non-mutating against business data. It records evidence only.
  for j in select * from public.business_os_journey_contracts where enabled order by journey_key loop
    foreach target in array coalesce(j.required_tables, '{}') loop
      ok := to_regclass('public.' || target) is not null;
      insert into public.business_os_journey_verifications
        (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
      values
        (j.journey_key,p_business_id,v_run,'structural',case when ok then 'pass' else 'fail' end,
         'table:'||target,'table exists',case when ok then 'present' else 'missing' end,
         jsonb_build_object('target',target));
    end loop;

    foreach target in array coalesce(j.required_functions, '{}') loop
      ok := exists (
        select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
        where n.nspname='public' and p.proname=split_part(target,'(',1)
      );
      insert into public.business_os_journey_verifications
        (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
      values
        (j.journey_key,p_business_id,v_run,'structural',case when ok then 'pass' else 'fail' end,
         'function:'||target,'function exists',case when ok then 'present' else 'missing' end,
         jsonb_build_object('target',target));
    end loop;

    foreach target in array coalesce(j.required_events, '{}') loop
      event_ok := exists (select 1 from business_os_event_contracts where event_type=target and enabled);
      handler_ok := exists (select 1 from business_event_handlers where event_type=target and is_active);
      insert into public.business_os_journey_verifications
        (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
      values
        (j.journey_key,p_business_id,v_run,'event',case when event_ok then 'pass' else 'fail' end,
         'event-contract:'||target,'enabled canonical event contract',case when event_ok then 'registered' else 'missing' end,
         jsonb_build_object('event_type',target,'active_handler',handler_ok));

      insert into public.business_os_journey_verifications
        (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
      values
        (j.journey_key,p_business_id,v_run,'event',case when handler_ok then 'pass' else 'blocked' end,
         'event-handler:'||target,'active handler registered','active='||handler_ok::text,
         jsonb_build_object('event_type',target,'contract_registered',event_ok));
    end loop;

    workflow_ok := to_regclass('public.workflows') is not null
      and to_regclass('public.automation_runs') is not null
      and exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='emit_business_event');
    insert into public.business_os_journey_verifications
      (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
    values
      (j.journey_key,p_business_id,v_run,'intelligence',case when workflow_ok then 'pass' else 'blocked' end,
       'workflow-runtime','workflow runtime primitives available',case when workflow_ok then 'available' else 'missing' end,
       jsonb_build_object('workflows',to_regclass('public.workflows') is not null,'automation_runs',to_regclass('public.automation_runs') is not null));

    graph_ok := to_regclass('public.entity_relationships') is not null
      and exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='business_relationships');
    insert into public.business_os_journey_verifications
      (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
    values
      (j.journey_key,p_business_id,v_run,'graph',case when graph_ok then 'pass' else 'blocked' end,
       'business-graph','canonical relationship graph available',case when graph_ok then 'available' else 'missing' end,
       jsonb_build_object('entity_relationships',to_regclass('public.entity_relationships') is not null));

    audit_ok := exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname in ('record_audit','log_audit_event','avenize_create_audit_event'));
    insert into public.business_os_journey_verifications
      (journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
    values
      (j.journey_key,p_business_id,v_run,'audit',case when audit_ok then 'pass' else 'blocked' end,
       'audit-runtime','canonical audit writer available',case when audit_ok then 'available' else 'missing' end,
       jsonb_build_object('audit_writer',audit_ok));
  end loop;

  return v_run;
end;
$$;

grant execute on function public.verify_business_os_journeys(uuid) to authenticated;

grant execute on function public.verify_business_os_journeys(uuid) to service_role;

comment on function public.verify_business_os_journeys(uuid) is
  'Non-mutating executable verification pass for the canonical Business OS journeys. Writes assertion evidence only; it does not create business transactions.';
