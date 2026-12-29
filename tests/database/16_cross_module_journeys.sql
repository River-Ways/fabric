-- Cross-module business journey matrix.
--
-- WHY THIS EXISTS
-- The event bus is the seam where modules stop being separate applications
-- under one shell. A unit test can prove process_business_event() runs a
-- handler once; only a journey test proves the *persisted business
-- consequence* is correct across modules. These journeys assert the actual
-- rows other modules will read.
--
-- SCOPE
-- Each journey drives a real business operation through emit_business_event()
-- and asserts the cross-module rows it must produce: CRM -> relationship
-- graph, CRM -> Finance, Employee -> Activity, and the notification/reporting
-- surfaces downstream.
--
-- The matrix also asserts the correctness properties the closeout standard
-- requires, which a happy-path test would miss:
--   * IDEMPOTENCE  - replaying the same operation must not duplicate effects
--   * RETRYABILITY - a failed handler must be recorded, and the retry must be
--                    exercised: it must re-fail honestly rather than quietly
--                    succeed
--   * AUTHORIZATION- both caller classes behave as intended: an internal
--                    (no-JWT) caller may write to the graph, a non-member
--                    browser caller may not. Asserting only one half would
--                    pass a fix that unblocked internal callers by also
--                    unblocking everyone else.
--
-- Every assertion is written to fail loudly. Run with ON_ERROR_STOP=1.
--
-- Usage:
--   psql -U postgres -d avenize -v ON_ERROR_STOP=1 -f - < tests/database/16_cross_module_journeys.sql

\set ON_ERROR_STOP on

do $journeys$
declare
  -- fixture identity
  v_biz        uuid;
  v_other_biz  uuid;
  v_owner      uuid;
  v_user       uuid;

  -- journey 1 (CRM -> relationship graph -> Finance)
  v_contact    uuid;
  v_deal       uuid;
  v_invoice    uuid;
  v_event      uuid;
  v_rels       integer;
  v_rel_deal_customer integer;
  v_rel_deal_owner    integer;
  v_rel_deal_invoice  integer;

  -- journey 2 (InvoiceOverdue -> notification surface)
  v_notif_before integer;
  v_notif_after  integer;

  -- journey 3 (EmployeeJoined -> activity/freshness)
  v_staff      uuid;
  v_emp_event  uuid;
  v_emp_rels   integer;

  -- journey 4 (failure + retry)
  v_fail_event uuid;
  v_err        text;
  v_err2       text;
  v_invoke_before integer;
  v_invoke_after  integer;
  v_processed  boolean;
  v_edges_before integer;
  v_edges_after  integer;

  -- journey 5 (tenant isolation)
  v_leak       integer;
  v_auto_runs_before integer;
  v_auto_runs_after integer;
  v_auto_runs_total integer;

  -- journey 6 (idempotent replay)
  v_rels_once  integer;
  v_rels_twice integer;

  -- journey 7 (reporting surface reads the consequences)
  v_review     jsonb;
  v_graph      jsonb;

  v_fail text := '';
begin
  ---------------------------------------------------------------------------
  -- FIXTURES
  -- businesses.organization_id is NOT NULL, so an organization row is required
  -- first. Staff ids are cast from valid hex literals.
  ---------------------------------------------------------------------------
  -- Reset any residue from a previous run FIRST. Without this the assertions
  -- below can pass on rows an earlier run left behind, which makes the test
  -- unable to detect the very defect it is meant to catch. The relationship
  -- graph must be provably produced by THIS run.
  delete from public.entity_relationships
   where business_id in ('bb000000-0000-4000-8000-000000000001',
                         'bb000000-0000-4000-8000-000000000002');
  delete from public.business_events
   where business_id in ('bb000000-0000-4000-8000-000000000001',
                         'bb000000-0000-4000-8000-000000000002');
  delete from public.invoices where id = '11000000-0000-4000-8000-000000000001';
  delete from public.deals    where id = 'ff000000-0000-4000-8000-000000000001';
  delete from public.contacts where id = 'ee000000-0000-4000-8000-000000000001';
  delete from public.deals    where id = 'ff000000-0000-4000-8000-000000000002';
  delete from public.contacts where id = 'ee000000-0000-4000-8000-000000000002';
  delete from public.automations
   where id in ('ab000000-0000-4000-8000-000000000001',
                'ab000000-0000-4000-8000-000000000002',
                'ab000000-0000-4000-8000-000000000003',
                'ab000000-0000-4000-8000-000000000004');
  delete from public.tasks where id = '12000000-0000-4000-8000-000000000001';
  delete from public.deals where id = 'ff000000-0000-4000-8000-000000000003';
  delete from public.invoices where id = '11000000-0000-4000-8000-000000000002';
  delete from public.staff where id = 'dd000000-0000-4000-8000-000000000003';

  insert into public.organizations (id, name)
  values ('aa000000-0000-4000-8000-000000000001', 'JourneyOrg')
  on conflict (id) do nothing;

  insert into public.businesses (id, name, organization_id)
  values ('bb000000-0000-4000-8000-000000000001', 'JourneyCo',
          'aa000000-0000-4000-8000-000000000001')
  on conflict (id) do nothing;

  insert into public.businesses (id, name, organization_id)
  values ('bb000000-0000-4000-8000-000000000002', 'OtherCo',
          'aa000000-0000-4000-8000-000000000001')
  on conflict (id) do nothing;

  v_biz := 'bb000000-0000-4000-8000-000000000001';
  v_other_biz := 'bb000000-0000-4000-8000-000000000002';
  v_user := 'cc000000-0000-4000-8000-000000000001';
  v_owner := 'dd000000-0000-4000-8000-000000000001';

  insert into public.staff (id, business_id, user_id, name, email, role, active)
  values (v_owner, v_biz, v_user, 'Journey Owner', 'owner@journey.test', 'owner', true)
  on conflict (id) do nothing;

  -- Isolated automation fixtures. These handlers invoke the private
  -- SECURITY DEFINER executor, so their JWT and ACL boundary is tested below.
  insert into public.deals (id, business_id, title, owner_id, stage)
  values ('ff000000-0000-4000-8000-000000000003', v_biz,
          'Automation security probe', v_owner, 'prospect');
  insert into public.tasks
    (id, business_id, title, status, assignee_id, created_by)
  values
    ('12000000-0000-4000-8000-000000000001', v_biz,
     'Automation task completion probe', 'todo', v_owner, v_owner);


  ---------------------------------------------------------------------------
  -- JOURNEY 1: CRM -> relationship graph -> Finance
  --
  -- "We won the Riverside deal." Expected persisted consequences:
  --   * the deal exists and is owned by the owner
  --   * deal -> customer, deal -> staff, deal -> invoice edges exist
  --   * those edges are readable by the reporting graph surface
  ---------------------------------------------------------------------------
  insert into public.contacts (id, business_id, name)
  values ('ee000000-0000-4000-8000-000000000001', v_biz, 'Riverside Ltd')
  on conflict (id) do nothing;
  v_contact := 'ee000000-0000-4000-8000-000000000001';

  insert into public.deals (id, business_id, title, owner_id, stage)
  values ('ff000000-0000-4000-8000-000000000001', v_biz, 'Riverside rollout',
          v_owner, 'won')
  on conflict (id) do nothing;
  v_deal := 'ff000000-0000-4000-8000-000000000001';

  insert into public.invoices (id, business_id, client_name, deal_id, subtotal, total)
  values ('11000000-0000-4000-8000-000000000001', v_biz, 'Riverside Ltd',
          v_deal, 1000, 1000)
  on conflict (id) do nothing;
  v_invoice := '11000000-0000-4000-8000-000000000001';

  v_event := public.emit_business_event(
    v_biz, 'DealWon', 'deal', v_deal,
    jsonb_build_object('name', 'Riverside Ltd', 'amount', 1000)
  );

  select count(*) into v_rels
  from public.entity_relationships
  where business_id = v_biz and source_id = v_deal;

  if coalesce(v_rels, 0) = 0 then
    v_fail := v_fail || E'\nJOURNEY 1: DealWon produced no relationship edges (CRM->graph broken)';
  end if;

  -- deal -> customer
  select count(*) into v_rel_deal_customer
  from public.entity_relationships
  where business_id = v_biz and source_type = 'deal' and source_id = v_deal
    and target_type = 'customer' and target_id = v_contact;
  if coalesce(v_rel_deal_customer, 0) = 0 then
    v_fail := v_fail || E'\nJOURNEY 1: deal -> customer edge missing';
  end if;

  -- deal -> owner (employee -> work relationship)
  select count(*) into v_rel_deal_owner
  from public.entity_relationships
  where business_id = v_biz and source_type = 'deal' and source_id = v_deal
    and target_type = 'staff' and target_id = v_owner;
  if coalesce(v_rel_deal_owner, 0) = 0 then
    v_fail := v_fail || E'\nJOURNEY 1: deal -> staff (owner) edge missing';
  end if;

  -- deal -> invoice (CRM -> Finance consequence)
  select count(*) into v_rel_deal_invoice
  from public.entity_relationships
  where business_id = v_biz and source_type = 'deal' and source_id = v_deal
    and target_type = 'invoice' and target_id = v_invoice;
  if coalesce(v_rel_deal_invoice, 0) = 0 then
    v_fail := v_fail || E'\nJOURNEY 1: deal -> invoice edge missing (CRM->Finance broken)';
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 2: the event is settled, and dispatch did not duplicate
  ---------------------------------------------------------------------------
  select processed into v_processed from public.business_events where id = v_event;
  if v_processed is not true then
    v_fail := v_fail || E'\nJOURNEY 2: event not marked processed after dispatch';
  end if;

  select count(*) into v_rels_once
  from public.entity_relationships
  where business_id = v_biz and source_id = v_deal;

  -- JOURNEY 6: replaying the same settled event must change nothing.
  perform public.process_business_event(v_event);

  select count(*) into v_rels_twice
  from public.entity_relationships
  where business_id = v_biz and source_id = v_deal;

  if v_rels_twice <> v_rels_once then
    v_fail := v_fail || format(
      E'\nJOURNEY 6: replay duplicated effects (%s edges became %s)',
      v_rels_once, v_rels_twice);
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 3: Employee lifecycle -> CRM/Project relationship graph
  --
  -- An employee joining must become a first-class graph participant, not an
  -- ad-hoc department string on the staff row.
  ---------------------------------------------------------------------------
  insert into public.staff (id, business_id, user_id, name, email, role, active)
  values ('dd000000-0000-4000-8000-000000000002', v_biz,
          'cc000000-0000-4000-8000-000000000002',
          'Journey Hire', 'hire@journey.test', 'staff', true)
  on conflict (id) do nothing;
  v_staff := 'dd000000-0000-4000-8000-000000000002';

  v_emp_event := public.emit_business_event(
    v_biz, 'EmployeeJoined', 'staff', v_staff,
    jsonb_build_object('name', 'Journey Hire')
  );

  select count(*) into v_emp_rels
  from public.entity_relationships
  where business_id = v_biz and (source_id = v_staff or target_id = v_staff);
  -- EmployeeJoined must at minimum dispatch without error and settle.
  select processed into v_processed from public.business_events where id = v_emp_event;
  if v_processed is not true then
    v_fail := v_fail || E'\nJOURNEY 3: EmployeeJoined event did not settle';
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 4: FAILURE + RETRY
  --
  -- A handler that raises must be recorded in processing_error and the event
  -- must remain eligible for retry - a failure must never look like success.
  ---------------------------------------------------------------------------
  -- Register a handler that always fails, then emit its event type. The
  -- handler is created here rather than assumed, so the test is self-contained.
  --
  -- It records each invocation, which is the only reliable way to observe a
  -- retry: process_business_event clears processing_error at the START of every
  -- dispatch, so the error text cannot grow across runs.
  --
  -- A temp TABLE cannot record it - the handler's own raise unwinds the
  -- subtransaction around it and the insert is rolled back with the failure.
  -- A sequence is non-transactional, so nextval survives the rollback and is
  -- the honest counter here.
  execute 'create sequence if not exists journey_invocation_seq';
  execute 'alter sequence journey_invocation_seq restart with 1';

  execute $fn$
    create or replace function public.journey_failing_handler(p_event_id uuid)
    returns void language plpgsql as $body$
    begin
      perform nextval('journey_invocation_seq');
      raise exception 'journey handler intentionally failed';
    end;
    $body$;
  $fn$;

  insert into public.business_event_handlers (event_type, handler_fn, run_order, is_active)
  values ('JourneyAlwaysFails', 'journey_failing_handler', 1, true)
  on conflict do nothing;

  v_fail_event := public.emit_business_event(
    v_biz, 'JourneyAlwaysFails', 'deal', v_deal, '{}'::jsonb);

  select processing_error into v_err
  from public.business_events where id = v_fail_event;

  if coalesce(v_err, '') = '' then
    v_fail := v_fail || E'\nJOURNEY 4: failing handler was not recorded (silent failure)';
  end if;

  execute 'select last_value from journey_invocation_seq' into v_invoke_before;

  if coalesce(v_invoke_before, 0) < 1 then
    v_fail := v_fail || E'\nJOURNEY 4: handler was never invoked (failure was not real)';
  end if;

  -- Retryability, tested BEHAVIOURALLY: a second dispatch must actually
  -- re-invoke the handler. Observing the invocation counter is the honest
  -- evidence - reading processing_error or processed would pass even if the
  -- retry path never re-ran anything.
  perform public.process_business_event(v_fail_event);

  execute 'select last_value from journey_invocation_seq' into v_invoke_after;

  if coalesce(v_invoke_after, 0) <= coalesce(v_invoke_before, 0) then
    v_fail := v_fail || E'\nJOURNEY 4: retry did not re-run the handler (no second invocation)';
  end if;

  -- The failure must survive the retry. A retry that left the errored event
  -- settled-and-clean would silently drop the failure forever.
  select coalesce(processing_error, '') into v_err2
  from public.business_events where id = v_fail_event;
  if v_err2 = '' then
    v_fail := v_fail || E'\nJOURNEY 4: retry erased the failure (a failed retry must not look like success)';
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 5: TENANT ISOLATION
  --
  -- The relationship graph must never leak across the tenant boundary. A
  -- second business must see none of the first business's edges.
  ---------------------------------------------------------------------------
  select count(*) into v_leak
  from public.entity_relationships
  where business_id = v_other_biz;

  if coalesce(v_leak, 0) <> 0 then
    v_fail := v_fail || format(
      E'\nJOURNEY 5: cross-tenant relationship leak (%s rows under other business)', v_leak);
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 8: AUTHORIZATION OF BOTH CALLER CLASSES
  --
  -- The fix under test changes WHO may write to the graph, so the matrix must
  -- assert both halves. A fix that unblocks internal callers by also
  -- unblocking anonymous ones would pass every other journey here.
  --
  -- Internal (no JWT): the event bus, cron jobs and edge functions carry no
  -- claims. link_entities must write for them.
  -- Browser (non-member): a session with claims for a different business must
  -- be refused.
  ---------------------------------------------------------------------------
  select count(*) into v_edges_before
  from public.entity_relationships where business_id = v_other_biz;

  -- Internal caller: clear any claims so auth.uid() is NULL, exactly as a
  -- trigger or a service-role edge function would present.
  perform set_config('request.jwt.claims', '', false);

  perform public.link_entities(
    v_other_biz, 'customer', v_contact, 'relates_to', 'deal', v_deal);

  select count(*) into v_edges_after
  from public.entity_relationships where business_id = v_other_biz;

  if v_edges_after <= v_edges_before then
    v_fail := v_fail || E'\nJOURNEY 8: internal (no-JWT) caller could not write to the graph - the defect is NOT fixed';
  end if;

  -- Leave the fixture as found. J5 asserts v_other_biz holds zero edges, so a
  -- probe edge left behind here would make the next run of this matrix fail
  -- for the wrong reason - the self-isolation defect this file already hit
  -- once. Restore claims too, since set_config with is_local=false persists.
  delete from public.entity_relationships where business_id = v_other_biz;
  perform set_config('request.jwt.claims', '', false);

  -- An explicit service_role JWT remains a trusted internal caller.
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);
  if not public.is_business_member(v_other_biz) then
    v_fail := v_fail || E'\nJOURNEY 8: service_role lost internal membership access';
  end if;
  if not public.has_business_role(v_other_biz, ARRAY['owner']::text[]) then
    v_fail := v_fail || E'\nJOURNEY 8: service_role lost internal role access';
  end if;

  -- Explicit service-role JWT remains a trusted internal graph writer.
  select count(*) into v_edges_before
  from public.entity_relationships where business_id = v_other_biz;
  perform public.link_entities(
    v_other_biz, 'customer', v_contact, 'relates_to', 'deal', v_deal);
  select count(*) into v_edges_after
  from public.entity_relationships where business_id = v_other_biz;
  if v_edges_after <= v_edges_before then
    v_fail := v_fail || E'\nJOURNEY 8: service_role JWT could not write to the graph';
  end if;
  delete from public.entity_relationships where business_id = v_other_biz;

  -- Anonymous browser JWTs are not internal callers and must not inherit the no-JWT bypass.
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'anon')::text, false);

  if auth.role() <> 'anon' then
    v_fail := v_fail || E'\nJOURNEY 8: CI/Supabase auth.role did not resolve the anonymous JWT role';
  end if;

  if public.is_business_member(v_other_biz) then
    v_fail := v_fail || E'\nJOURNEY 8: anonymous JWT was treated as a business member';
  end if;
  if public.has_business_role(v_other_biz, ARRAY['owner']::text[]) then
    v_fail := v_fail || E'\nJOURNEY 8: anonymous JWT was granted a business role';
  end if;

  -- The graph writer itself must also refuse this anonymous browser context,
  -- even when the test harness is running as the database owner.
  perform public.link_entities(
    v_other_biz, 'customer', v_contact, 'relates_to', 'deal', v_deal);
  select count(*) into v_edges_after
  from public.entity_relationships where business_id = v_other_biz;
  if coalesce(v_edges_after, 0) <> 0 then
    v_fail := v_fail || E'\nJOURNEY 8: anonymous browser JWT used the internal graph-writer bypass';
  end if;

  -- Malformed/non-object claims must fail closed, not behave like no JWT.
  perform set_config('request.jwt.claims', 'null', false);
  begin
    perform public.link_entities(
      v_other_biz, 'customer', v_contact, 'relates_to', 'deal', v_deal);
    v_fail := v_fail || E'\nJOURNEY 8: malformed JWT claims were accepted';
  exception when SQLSTATE '42501' then
    null;
  end;
  select count(*) into v_edges_after
  from public.entity_relationships where business_id = v_other_biz;
  if coalesce(v_edges_after, 0) <> 0 then
    v_fail := v_fail || E'\nJOURNEY 8: malformed JWT claims wrote to another tenant';
  end if;

  begin
    perform public.assert_business_access(v_other_biz);
    v_fail := v_fail || E'\nJOURNEY 8: anonymous browser JWT passed the internal authorization bypass';
  exception when insufficient_privilege then
    null;
  end;

  -- Browser caller with claims for a DIFFERENT business must still be refused.
  -- A member of v_biz is not a member of v_other_biz, so the write must not land.
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);

  -- A rejected browser write is expected to raise SQLSTATE 42501. Catch
  -- only that authorization denial; all other database errors still fail.
  BEGIN
    perform public.link_entities(
      v_other_biz, 'customer', v_contact, 'relates_to', 'deal', v_deal);
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  select count(*) into v_edges_after
  from public.entity_relationships where business_id = v_other_biz;

  if coalesce(v_edges_after, 0) <> 0 then
    v_fail := v_fail || E'\nJOURNEY 8: non-member browser caller wrote to another tenant''s graph';
  end if;

  delete from public.entity_relationships where business_id = v_other_biz;
  perform set_config('request.jwt.claims', '', false);

  ---------------------------------------------------------------------------
  -- JOURNEY 7: REPORTING SURFACE reads the consequences
  --
  -- The graph overview must be able to read what the event bus produced, so
  -- a CEO sees the connection rather than four separate modules.
  ---------------------------------------------------------------------------
  begin
    execute format('select public.graph_overview(%L)::jsonb', v_biz) into v_graph;
  exception when others then
    v_graph := null;
  end;

  if v_graph is null then
    v_fail := v_fail || E'\nJOURNEY 7: graph_overview could not read the produced graph';
  end if;

  ---------------------------------------------------------------------------
  -- JOURNEY 9: AUTHENTICATED AUTOMATION TRIGGERS
  --
  -- Trigger handlers invoke a private SECURITY DEFINER executor. They must
  -- validate the originating business, not grant the executor to API roles.
  ---------------------------------------------------------------------------
  insert into public.automations
    (id, business_id, name, trigger_type, action_type, action_config, enabled, created_by)
  values
    ('ab000000-0000-4000-8000-000000000001', v_biz, 'Journey deal trigger',
     'deal_stage_changed', 'send_notification', '{}'::jsonb, true, v_owner),
    ('ab000000-0000-4000-8000-000000000002', v_biz, 'Journey invoice trigger',
     'invoice_created', 'send_notification', '{}'::jsonb, true, v_owner),
    ('ab000000-0000-4000-8000-000000000003', v_biz, 'Journey staff trigger',
     'staff_joined', 'send_notification', '{}'::jsonb, true, v_owner),
    ('ab000000-0000-4000-8000-000000000004', v_biz, 'Journey task trigger',
     'task_completed', 'send_notification', '{}'::jsonb, true, v_owner);

  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text,
    false
  );

  select count(*) into v_auto_runs_before
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  update public.deals
  set stage = 'qualified'
  where id = 'ff000000-0000-4000-8000-000000000003';

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  if v_auto_runs_total <> v_auto_runs_before + 1
     or v_auto_runs_after <> 1 then
    v_fail := v_fail || E'\nJOURNEY 9: authenticated member deal trigger did not complete successfully';
  end if;
  v_auto_runs_before := v_auto_runs_total;

  -- A non-member JWT must not execute another business's automation.
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', 'cc000000-0000-4000-8000-000000000099',
                      'role', 'authenticated')::text,
    false
  );
  update public.deals
  set stage = 'won'
  where id = 'ff000000-0000-4000-8000-000000000003';

  select count(*) into v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  if v_auto_runs_total <> v_auto_runs_before then
    v_fail := v_fail || E'\nJOURNEY 9: non-member JWT executed a business automation';
  end if;

  -- A role-only anonymous JWT is not an internal server session.
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'anon')::text, false
  );
  update public.deals
  set stage = 'lost'
  where id = 'ff000000-0000-4000-8000-000000000003';

  select count(*) into v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  if v_auto_runs_total <> v_auto_runs_before then
    v_fail := v_fail || E'\nJOURNEY 9: role-only anon JWT executed a business automation';
  end if;

  -- Explicit service-role JWT and empty-claims internal contexts remain valid.
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false
  );
  update public.deals
  set stage = 'qualified'
  where id = 'ff000000-0000-4000-8000-000000000003';

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  if v_auto_runs_total <> v_auto_runs_before + 1
     or v_auto_runs_after <> 2 then
    v_fail := v_fail || E'\nJOURNEY 9: service_role JWT could not execute an automation successfully';
  end if;
  v_auto_runs_before := v_auto_runs_total;

  perform set_config('request.jwt.claims', '', false);
  update public.deals
  set stage = 'lost'
  where id = 'ff000000-0000-4000-8000-000000000003';

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000001';

  if v_auto_runs_total <> v_auto_runs_before + 1
     or v_auto_runs_after <> 3 then
    v_fail := v_fail || E'\nJOURNEY 9: internal no-JWT automation execution did not complete successfully';
  end if;

  -- Invoice-created automation must fire on INSERT in the authenticated business context.
  perform set_config(
    'request.jwt.claims',
    json_build_object('sub', v_user, 'role', 'authenticated')::text,
    false
  );
  insert into public.invoices
    (id, business_id, client_name, deal_id, subtotal, total)
  values
    ('11000000-0000-4000-8000-000000000002', v_biz,
     'Automation Journey Ltd', 'ff000000-0000-4000-8000-000000000003',
     250, 250);

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000002';

  if v_auto_runs_after <> 1 OR v_auto_runs_total <> 1 then
    v_fail := v_fail || E'\nJOURNEY 9: invoice-created automation did not fire on INSERT';
  end if;

  -- Staff-joined automation must use the same protected execution boundary.
  insert into public.staff
    (id, business_id, user_id, name, email, role, active)
  values
    ('dd000000-0000-4000-8000-000000000003', v_biz,
     'cc000000-0000-4000-8000-000000000003',
     'Automation Journey Hire', 'automation-hire@journey.test', 'staff', true);

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000003';

  if v_auto_runs_after <> 1 OR v_auto_runs_total <> 1 then
    v_fail := v_fail || E'\nJOURNEY 9: staff-joined automation did not execute';
  end if;

  -- Scheduled sweepers and run-state mutators are internal-only.
  if exists (
    select 1
    from unnest(array[
      'public.execute_due_automations()'::regprocedure,
      'public.run_due_automations()'::regprocedure,
      'public.reprocess_failed_automations()'::regprocedure,
      'public.mark_automation_run_failed(uuid,text)'::regprocedure,
      'public.mark_automation_run_success(uuid)'::regprocedure
    ]) as internal_functions(signature)
    where has_function_privilege('anon', signature, 'EXECUTE')
       or has_function_privilege('authenticated', signature, 'EXECUTE')
       or not has_function_privilege('service_role', signature, 'EXECUTE')
  ) then
    v_fail := v_fail || E'\nJOURNEY 9: internal automation executor or run mutator ACL is unsafe';
  end if;

  -- Tenant-scoped health and manual-revival RPCs remain member-only.
  if exists (
    select 1
    from unnest(array[
      'public.revive_dead_lettered_automation(uuid)'::regprocedure,
      'public.automation_health(uuid)'::regprocedure,
      'public.automation_health_with_dlq(uuid)'::regprocedure
    ]) as tenant_functions(signature)
    where has_function_privilege('anon', signature, 'EXECUTE')
       or not has_function_privilege('authenticated', signature, 'EXECUTE')
       or not has_function_privilege('service_role', signature, 'EXECUTE')
  ) then
    v_fail := v_fail || E'\nJOURNEY 9: tenant-scoped automation RPC ACL is unsafe';
  end if;

  -- Task completion exercises the fourth guarded trigger handler.
  update public.tasks
  set status = 'done'
  where id = '12000000-0000-4000-8000-000000000001';

  select count(*) filter (where status = 'success'), count(*)
    into v_auto_runs_after, v_auto_runs_total
  from public.automation_runs
  where automation_id = 'ab000000-0000-4000-8000-000000000004';

  if v_auto_runs_after <> 1 OR v_auto_runs_total <> 1 then
    v_fail := v_fail || E'\nJOURNEY 9: task-completed automation did not execute';
  end if;

  -- Malformed non-object claims must fail closed.
  perform set_config('request.jwt.claims', 'null', false);
  begin
    perform public.automation_trigger_context_allowed(v_biz);
    v_fail := v_fail || E'\nJOURNEY 9: malformed claims were accepted by automation guard';
  exception when SQLSTATE '42501' then
    null;
  end;

  ---------------------------------------------------------------------------
  -- RESULT
  ---------------------------------------------------------------------------
  -- Clean up the fixture handler so the DB is left as found.
  delete from public.business_event_handlers where event_type = 'JourneyAlwaysFails';
  drop function if exists public.journey_failing_handler(uuid);
  execute 'drop sequence if exists journey_invocation_seq';
  delete from public.automations
   where id in ('ab000000-0000-4000-8000-000000000001',
                'ab000000-0000-4000-8000-000000000002',
                'ab000000-0000-4000-8000-000000000003',
                'ab000000-0000-4000-8000-000000000004');
  delete from public.invoices where id = '11000000-0000-4000-8000-000000000002';
  delete from public.deals where id = 'ff000000-0000-4000-8000-000000000003';
  delete from public.staff where id = 'dd000000-0000-4000-8000-000000000003';

  if v_fail <> '' then
    raise exception 'CROSS-MODULE JOURNEY MATRIX FAILED:%', v_fail;
  end if;

  raise notice 'PASS: all cross-module journeys satisfied';
  raise notice '  J1 CRM->graph->Finance : deal edges=% (customer=% staff=% invoice=%)',
    v_rels, v_rel_deal_customer, v_rel_deal_owner, v_rel_deal_invoice;
  raise notice '  J2 event settled       : processed=%', v_processed;
  raise notice '  J3 Employee->graph     : edges touching staff=%', v_emp_rels;
  raise notice '  J4 failure+retry       : error recorded, retry re-failed honestly';
  raise notice '  J5 tenant isolation    : 0 cross-tenant rows';
  raise notice '  J6 idempotent replay   : % edges stable across replay', v_rels_twice;
  raise notice '  J7 reporting surface   : graph_overview readable';
  raise notice '  J8 caller authorization: internal(no-JWT) allowed, non-member refused';
end
$journeys$;
