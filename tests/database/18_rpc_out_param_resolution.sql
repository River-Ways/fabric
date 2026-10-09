-- 18_rpc_out_param_resolution.sql
--
-- Runtime guard for the plpgsql OUT-parameter / column ambiguity defect class.
--
-- WHY THIS SUITE EXISTS
-- scripts/gen_rpc_tenant_guards.py rewrites a pure `LANGUAGE sql` body into
-- plpgsql so the membership guard can run first. In SQL, `RETURNS TABLE(depth
-- INTEGER)` declares an OUTPUT COLUMN and a bare `depth` in the body resolves to
-- it. In plpgsql those names become VARIABLES, and a bare identifier that is
-- ambiguous between a variable and a column raises
--   column reference "depth" is ambiguous
-- at EXECUTION time. 22 read RPCs were affected, including the relationship
-- graph (recursive_neighbors / business_relationships / connected_records) and
-- core intelligence surfaces (open_recommendations, intelligence_capacity).
--
-- WHY A RUNTIME TEST AND NOT A SCHEMA CHECK
-- These functions CREATE cleanly. Only calling them raises. A migration-apply
-- test, a schema-drift check and the contract manifest all passed while every
-- one of these endpoints was dead on arrival. The only reliable detection is to
-- invoke the function with a real session and a real business, which is what
-- this file does.

\set ON_ERROR_STOP on

do $guard$
declare
  r         record;
  v_biz     uuid := 'bb000000-0000-4000-8000-000000000001';
  v_user    uuid := 'cc000000-0000-4000-8000-000000000001';
  v_owner   uuid := 'dd000000-0000-4000-8000-000000000001';
  v_deal    uuid := 'ff000000-0000-4000-8000-000000000001';
  v_contact uuid := 'ee000000-0000-4000-8000-000000000001';
  v_args    text;
  v_n       int;
  v_fail    text := '';
  pragma_missing int;
begin
  ---------------------------------------------------------------------------
  -- 1. Structural: no repaired function may lack the pragma.
  --    Catches a future generator run that reverts the fix wholesale.
  ---------------------------------------------------------------------------
  select count(*) into pragma_missing
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = any(array[
      'blocked_work','business_relationships','company_tree','convenience_index',
      'data_integrity_scores','data_quality_findings','get_full_team',
      'get_time_entries_range','intelligence_capacity',
      'intelligence_process_bottlenecks','intelligence_risk_anomalies',
      'open_recommendations','persona_success_metrics_summary','record_outcome',
      'record_recommendation_outcome','recursive_neighbors','resolve_canonical',
      'resolve_payment_provider','said_vs_used','similar_decisions',
      'submit_timesheet','usage_module_adoption'
    ])
    and pg_get_functiondef(p.oid) not like '%variable_conflict%';

  if pragma_missing > 0 then
    v_fail := v_fail || format(
      E'\n  %s repaired RPC(s) lost #variable_conflict (a generator reverted the repair)', pragma_missing);
  end if;

  ---------------------------------------------------------------------------
  -- 2. Behavioural: every SECURITY DEFINER function that RETURNS TABLE and has a
  --    business_id parameter must be callable by a MEMBER without raising
  --    "ambiguous". This is deliberately generic rather than a fixed name list:
  --    a NEW generator-emitted function with the same defect is caught the first
  --    time this suite runs, without anyone remembering to add it here.
  ---------------------------------------------------------------------------
  select count(*) into v_n from public.businesses where id = v_biz;
  if v_n = 0 then
    insert into public.organizations (id, name)
    values ('aa000000-0000-4000-8000-000000000001', 'AmbiguitySuite')
    on conflict (id) do nothing;

    insert into public.businesses (id, name, organization_id)
    values (v_biz, 'AmbiguityCo', 'aa000000-0000-4000-8000-000000000001')
    on conflict (id) do nothing;
  end if;

  insert into public.staff (id, business_id, user_id, name, email, role, active)
  values (v_owner, v_biz, v_user, 'Ambiguity Owner', 'amb@suite.test', 'owner', true)
  on conflict (id) do nothing;

  -- A member session, so membership guards pass and the bodies actually execute.
  perform set_config('request.jwt.claims',
                     json_build_object('sub', v_user)::text, false);

  for r in
    select p.proname,
           pg_get_function_identity_arguments(p.oid) as ident,
           pg_get_function_result(p.oid) as result
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prolang = (select oid from pg_language where lanname = 'plpgsql')
      and p.prorettype = 'record'::regtype
      and p.prosrc like '%get_current_staff%'          -- membership-guarded
      and p.prosrc like '%RETURN QUERY%'
      and exists (
        select 1 from unnest(p.proargnames) a where a ilike '%business_id%'
      )
    order by p.proname
  loop
    -- First uuid parameter is the business id; everything else NULL, which is
    -- enough to reach the body and trip any name-resolution error.
    v_args := '';
    declare
      used boolean := false;
      part text;
    begin
      for part in
        select x from unnest(string_to_array(r.ident, ',')) x
      loop
        if v_args <> '' then v_args := v_args || ', '; end if;
        if not used and part ~* 'uuid' then
          v_args := v_args || '''' || v_biz || '''::uuid';
          used := true;
        else
          v_args := v_args || 'NULL';
        end if;
      end loop;
    end;

    begin
      execute format('select count(*) from public.%I(%s)', r.proname, v_args)
        into v_n;
    exception when others then
      if sqlerrm like '%ambiguous%' then
        v_fail := v_fail || format(
          E'\n  %s raises "%s" on a member call - the OUT parameter shadows a column',
          r.proname, sqlerrm);
      end if;
    end;
  end loop;

  ---------------------------------------------------------------------------
  -- 3. The three relationship-graph read surfaces must each return a row for a
  --    populated graph. Asserting callability alone would pass on a surface that
  --    silently returns nothing.
  ---------------------------------------------------------------------------
  insert into public.contacts (id, business_id, name)
  values (v_contact, v_biz, 'Ambiguity Customer')
  on conflict (id) do nothing;

  insert into public.deals (id, business_id, title, owner_id, stage)
  values (v_deal, v_biz, 'Ambiguity Deal', v_owner, 'won')
  on conflict (id) do nothing;

  delete from public.entity_relationships where business_id = v_biz;

  perform public.link_entities(
    v_biz, 'deal', v_deal, 'for_customer', 'customer', v_contact, 'explicit');

  begin
    select count(*) into v_n
    from public.recursive_neighbors(v_biz, 'deal', v_deal, 3) rn
    where rn.entity_type = 'customer';
    if coalesce(v_n, 0) = 0 then
      v_fail := v_fail || E'\n  recursive_neighbors returned no neighbour for a populated edge';
    end if;
  exception when others then
    v_fail := v_fail || format(E'\n  recursive_neighbors raised: %s', sqlerrm);
  end;

  begin
    select count(*) into v_n
    from public.business_relationships(v_biz, 'deal', v_deal, 3) br
    where br.entity_type = 'customer';
    if coalesce(v_n, 0) = 0 then
      v_fail := v_fail || E'\n  business_relationships returned no neighbour for a populated edge';
    end if;
  exception when others then
    v_fail := v_fail || format(E'\n  business_relationships raised: %s', sqlerrm);
  end;

  begin
    select count(*) into v_n
    from public.connected_records(v_biz, 'deal', v_deal, 2) cr
    where cr.entity_type = 'customer';
    if coalesce(v_n, 0) = 0 then
      v_fail := v_fail || E'\n  connected_records returned no neighbour for a populated edge';
    end if;
  exception when others then
    v_fail := v_fail || format(E'\n  connected_records raised: %s', sqlerrm);
  end;

  -- Fail closed: an outsider must still get nothing, so the repair cannot have
  -- been achieved by loosening a guard.
  perform set_config('request.jwt.claims',
                     json_build_object(
                       'sub', 'ee999999-0000-4000-8000-000000000999')::text, false);
  begin
    select count(*) into v_n
    from public.connected_records(v_biz, 'deal', v_deal, 2);
    if coalesce(v_n, 0) <> 0 then
      v_fail := v_fail || E'\n  non-member read the graph - the guard was weakened';
    end if;
  exception when others then
    null; -- An explicit denial is equally acceptable.
  end;
  perform set_config('request.jwt.claims', '', false);

  delete from public.entity_relationships where business_id = v_biz;

  if v_fail <> '' then
    raise exception 'RPC OUT-PARAMETER RESOLUTION GUARD FAILED:%', v_fail;
  end if;
  raise notice 'PASS: RPC OUT-parameter resolution guard satisfied';
  raise notice '  structural: no repaired RPC lacks the pragma';
  raise notice '  behavioural: every guarded RETURNS TABLE RPC callable by a member';
  raise notice '  graph surfaces: recursive_neighbors / business_relationships / connected_records readable';
  raise notice '  authorization: non-member still refused';
end
$guard$;
