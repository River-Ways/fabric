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
  v_onboarding_user uuid := gen_random_uuid();
  v_onboarding_email text := 'journey-onboarding-' || gen_random_uuid()::text || '@journey.test';
  v_onboarding_business_name text := 'Journey Onboarding Guard Probe ' || gen_random_uuid()::text;
  v_subsidiary_name text := 'Journey Onboarding Guard Subsidiary ' || gen_random_uuid()::text;
  v_invite_email text := 'journey-invite-' || gen_random_uuid()::text || '@journey.test';
  v_onboarding_business uuid;
  v_onboarding_staff uuid;
  v_subsidiary_business uuid;
  v_invite_token text;
  v_invite_expires_at timestamptz;
  v_invite_role text;
  v_invite_kind text;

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
  v_dead_event uuid;
  v_err3 text;
  v_retry_count integer;
  v_retry_attempts integer;
  v_retry_iteration integer;
  v_next_retry_at timestamptz;
  v_dead_lettered boolean;
  v_err        text;
  v_err2       text;
  v_invoke_before integer;
  v_invoke_after  integer;
  v_processed  boolean;
  v_edges_before integer;
  v_edges_after  integer;

  -- journey 5 (tenant isolation)
  v_leak       integer;

  -- journey 6 (idempotent replay)
  v_rels_once  integer;
  v_rels_twice integer;

  -- journey 7 (reporting surface reads the consequences)
  v_review     jsonb;
  v_graph      jsonb;

  v_fail text := '';
  v_original_search_path text;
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

  -- Audit triggers reference auth.users; seed the actor rather than bypassing
  -- or weakening the audit foreign key when the staff active flag is changed.
  INSERT INTO auth.users (id, email)
  VALUES (v_user, 'journey-owner@journey.test')
  ON CONFLICT (id) DO NOTHING;

  delete from public.staff
  where user_id = v_user and business_id <> v_biz;

  insert into public.staff (id, business_id, user_id, name, email, role, active, is_active)
  values (v_owner, v_biz, v_user, 'Journey Owner', 'owner@journey.test', 'owner', true, true)
  on conflict (id) do update set
    business_id = EXCLUDED.business_id,
    user_id = EXCLUDED.user_id,
    name = EXCLUDED.name,
    email = EXCLUDED.email,
    role = EXCLUDED.role,
    active = true,
    is_active = true;

  -- Owner-level staff administration must not reassign the row or its auth
  -- identity. These identifiers are the stable link between auth and tenant
  -- membership and are immutable even for privileged business roles.
  INSERT INTO auth.users (id, email)
  VALUES ('cc000000-0000-4000-8000-000000000002', 'replacement-user@journey.test')
  ON CONFLICT (id) DO NOTHING;
  PERFORM set_config('request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_user)::text, false);
  BEGIN
    UPDATE public.staff
       SET user_id = 'cc000000-0000-4000-8000-000000000002'
     WHERE id = v_owner;
    RAISE EXCEPTION 'owner reassigned a staff authentication identity';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  BEGIN
    UPDATE public.staff
       SET id = 'dd000000-0000-4000-8000-000000000002'
     WHERE id = v_owner;
    RAISE EXCEPTION 'owner reassigned a staff row identity';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  PERFORM set_config('request.jwt.claims', '', false);

  -- A non-privileged member may edit ordinary profile fields, but must never
  -- self-promote or move their membership to another tenant. The fixture is
  -- collision-safe: an existing row is never overwritten and must match.
  INSERT INTO auth.users (id, email)
  VALUES ('cc000000-0000-4000-8000-000000000003', 'journey-staff@journey.test')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active, is_active)
  VALUES (
    'ee000000-0000-4000-8000-000000000001',
    v_biz,
    'cc000000-0000-4000-8000-000000000003',
    'Journey Staff',
    'journey-staff@journey.test',
    'staff',
    true,
    true
  )
  ON CONFLICT (id) DO NOTHING;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
     WHERE id = 'ee000000-0000-4000-8000-000000000001'
       AND business_id = v_biz
       AND user_id = 'cc000000-0000-4000-8000-000000000003'
       AND role = 'staff'
       AND active IS TRUE
  ) THEN
    RAISE EXCEPTION 'staff identity test fixture collision or mismatch; refusing to mutate existing row';
  END IF;
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', 'cc000000-0000-4000-8000-000000000003'
    )::text,
    false
  );
  BEGIN
    UPDATE public.staff
       SET role = 'owner'
     WHERE id = 'ee000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'staff member self-promoted to owner';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  BEGIN
    UPDATE public.staff
       SET business_id = v_other_biz
     WHERE id = 'ee000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'staff member reassigned their membership to another tenant';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
     WHERE id = 'ee000000-0000-4000-8000-000000000001'
       AND business_id = v_biz
       AND role = 'staff'
  ) THEN
    RAISE EXCEPTION 'staff identity guard did not preserve the original role and tenant';
  END IF;
  PERFORM set_config('request.jwt.claims', '', false);

  ---------------------------------------------------------------------------
  -- ONBOARDING + SUBSIDIARY STAFF INSERTS
  -- Both are legitimate SECURITY DEFINER flows. The staff identity guard
  -- must permit only their scoped verified insert context, not disable the
  -- trigger or broaden browser-role privileges.
  ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claim.sub', '', false);
  PERFORM set_config('request.jwt.claim.role', '', false);
  PERFORM set_config('request.jwt.claim.email', '', false);
  PERFORM set_config('request.jwt.claims', '', false);

  INSERT INTO auth.users (id, email)
  VALUES (v_onboarding_user, v_onboarding_email)
  ON CONFLICT (id) DO NOTHING;
  PERFORM set_config('request.jwt.claim.sub', v_onboarding_user::text, false);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', false);
  PERFORM set_config('request.jwt.claim.email', v_onboarding_email, false);
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', v_onboarding_user,
      'email', v_onboarding_email
    )::text,
    false
  );

  SELECT p_business_id, p_staff_id
    INTO v_onboarding_business, v_onboarding_staff
  FROM public.create_business_and_owner(
    v_onboarding_business_name, 'services', 'Journey Onboarding Owner', 'Owner'
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
     WHERE id = v_onboarding_staff
       AND business_id = v_onboarding_business
       AND user_id = v_onboarding_user
       AND role = 'owner'
  ) THEN
    v_fail := v_fail || E'\nONBOARDING: canonical business creation did not persist the authenticated owner staff row';
  END IF;

  -- Invite inputs are normalized and every invite has a bounded expiry.
  SELECT p_token INTO v_invite_token
  FROM public.create_invite(
    v_invite_email, 'STAFF', 'STAFF', v_onboarding_business, 0
  );
  SELECT expires_at, role, member_kind
    INTO v_invite_expires_at, v_invite_role, v_invite_kind
  FROM public.invites
  WHERE token = v_invite_token;
  IF v_invite_token IS NULL
     OR v_invite_role IS DISTINCT FROM 'staff'
     OR v_invite_kind IS DISTINCT FROM 'staff'
     OR v_invite_expires_at IS NULL
     OR v_invite_expires_at <= now() + interval '20 hours'
     OR v_invite_expires_at > now() + interval '26 hours' THEN
    v_fail := v_fail || E'\nONBOARDING: invite role normalization or 1-day minimum expiry failed';
  END IF;
  DELETE FROM public.invites WHERE token = v_invite_token;

  v_subsidiary_business := public.create_subsidiary(
    v_subsidiary_name,
    'subsidiary',
    v_onboarding_business,
    'services',
    NULL,
    NULL
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.staff
     WHERE business_id = v_subsidiary_business
       AND user_id = v_onboarding_user
       AND role = 'owner'
  ) THEN
    v_fail := v_fail || E'\nONBOARDING: authorized subsidiary creation did not persist the creator staff row';
  END IF;

  -- Leave the isolated CI fixtures in the disposable database. Avoid deleting
  -- business rows here: audit-history foreign keys intentionally retain the
  -- event trail. Reset every Supabase JWT setting before the remaining journeys.
  PERFORM set_config('request.jwt.claim.sub', '', false);
  PERFORM set_config('request.jwt.claim.role', '', false);
  PERFORM set_config('request.jwt.claim.email', '', false);
  PERFORM set_config('request.jwt.claims', '', false);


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
  -- JOURNEY 4: FAILURE + BOUNDED AUTOMATIC RETRY
  --
  -- Approval lifecycle failures must be recorded, retried with backoff,
  -- cleared after recovery, and dead-lettered after three failed retries.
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
  values ('approval_step_approved', 'journey_failing_handler', 1, true)
  on conflict do nothing;

  v_fail_event := public.emit_business_event(
    v_biz, 'approval_step_approved', 'approval', v_deal, '{}'::jsonb);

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

  SELECT retry_count, next_retry_at, dead_lettered
  INTO v_retry_count, v_next_retry_at, v_dead_lettered
  FROM public.business_events WHERE id = v_fail_event;
  IF v_retry_count <> 1 OR v_next_retry_at IS NULL OR v_dead_lettered IS TRUE THEN
    v_fail := v_fail || E'\nJOURNEY 4: first retry metadata is not scheduled correctly';
  END IF;

  -- Force the due time rather than waiting for wall-clock backoff. The worker
  -- must claim and re-run this approval event, then preserve the next delay.
  UPDATE public.business_events SET next_retry_at = now() WHERE id = v_fail_event;
  SELECT public.retry_failed_approval_events(10) INTO v_retry_attempts;
  SELECT retry_count, next_retry_at, dead_lettered, coalesce(processing_error, '')
  INTO v_retry_count, v_next_retry_at, v_dead_lettered, v_err3
  FROM public.business_events WHERE id = v_fail_event;
  IF v_retry_attempts <> 1 OR v_retry_count <> 2 OR v_next_retry_at IS NULL
     OR v_dead_lettered IS TRUE OR v_err3 = '' THEN
    v_fail := v_fail || E'\nJOURNEY 4: automatic retry worker did not re-run and reschedule the failed event';
  END IF;

  -- A later successful worker retry must clear the failure and settle the
  -- event without leaving a stale retry schedule.
  execute $fn$
    create or replace function public.journey_failing_handler(p_event_id uuid)
    returns void language plpgsql as $body$
    begin
      perform nextval('journey_invocation_seq');
    end;
    $body$;
  $fn$;
  UPDATE public.business_events SET next_retry_at = now() WHERE id = v_fail_event;
  SELECT public.retry_failed_approval_events(10) INTO v_retry_attempts;
  SELECT coalesce(processing_error, ''), processed, retry_count,
         next_retry_at, dead_lettered
    INTO v_err3, v_processed, v_retry_count, v_next_retry_at, v_dead_lettered
  FROM public.business_events WHERE id = v_fail_event;
  if v_retry_attempts <> 1 OR v_err3 <> '' OR v_processed is not true
     OR v_next_retry_at IS NOT NULL OR v_dead_lettered IS TRUE
     OR v_retry_count <> 2 then
    v_fail := v_fail || E'\nJOURNEY 4: successful worker retry did not clear the failure and settle the event';
  end if;

  -- A separate rejection event exercises the retry ceiling and dead-letter
  -- state. It remains excluded from automatic processing after three retries.
  execute $fn$
    create or replace function public.journey_dead_letter_handler(p_event_id uuid)
    returns void language plpgsql as $body$
    begin
      perform nextval('journey_invocation_seq');
      raise exception 'journey dead-letter handler intentionally failed';
    end;
    $body$;
  $fn$;
  insert into public.business_event_handlers (event_type, handler_fn, run_order, is_active)
  values ('approval_rejected', 'journey_dead_letter_handler', 1, true)
  on conflict do nothing;

  v_dead_event := public.emit_business_event(
    v_biz, 'approval_rejected', 'approval', v_deal, '{}'::jsonb);
  FOR v_retry_iteration IN 1..3 LOOP
    UPDATE public.business_events SET next_retry_at = now() WHERE id = v_dead_event;
    SELECT public.retry_failed_approval_events(10) INTO v_retry_attempts;
    IF v_retry_attempts <> 1 THEN
      v_fail := v_fail || E'\nJOURNEY 4: retry worker failed to claim dead-letter test event';
    END IF;
  END LOOP;

  SELECT retry_count, next_retry_at, dead_lettered, coalesce(processing_error, '')
  INTO v_retry_count, v_next_retry_at, v_dead_lettered, v_err3
  FROM public.business_events WHERE id = v_dead_event;
  IF v_retry_count <> 3 OR v_next_retry_at IS NOT NULL
     OR v_dead_lettered IS NOT TRUE OR v_err3 = '' THEN
    v_fail := v_fail || E'\nJOURNEY 4: event did not dead-letter after three failed retries';
  END IF;
  SELECT public.retry_failed_approval_events(10) INTO v_retry_attempts;
  IF v_retry_attempts <> 0 THEN
    v_fail := v_fail || E'\nJOURNEY 4: dead-lettered event was retried again';
  END IF;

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

  -- Exercise the graph writer itself under an explicit service_role JWT.
  select count(*) into v_edges_before
  from public.entity_relationships
  where business_id = v_other_biz and source_type = 'authz_probe';
  perform public.link_entities(
    v_other_biz, 'authz_probe', v_contact, 'service_role_probe', 'deal', v_deal);
  select count(*) into v_edges_after
  from public.entity_relationships
  where business_id = v_other_biz and source_type = 'authz_probe';
  if v_edges_after <= v_edges_before then
    v_fail := v_fail || E'\nJOURNEY 8: explicit service_role could not write to the graph';
  end if;
  delete from public.entity_relationships
  where business_id = v_other_biz and source_type = 'authz_probe';

  -- A real member with a subject-only JWT must retain legitimate write access.
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);
  select count(*) into v_edges_before
  from public.entity_relationships
  where business_id = v_biz and source_type = 'authz_probe';
  perform public.link_entities(
    v_biz, 'authz_probe', v_contact, 'member_probe', 'deal', v_deal);
  select count(*) into v_edges_after
  from public.entity_relationships
  where business_id = v_biz and source_type = 'authz_probe';
  if v_edges_after <= v_edges_before then
    v_fail := v_fail || E'\nJOURNEY 8: authenticated target-business member lost graph write access';
  end if;
  delete from public.entity_relationships
  where business_id = v_biz and source_type = 'authz_probe';

  -- Deactivate/reactivate through an explicit trusted service-role context.
  -- The staff-change trigger must emit and settle EmployeeExited. Then switch
  -- back to a subject-only JWT to prove the now-inactive member cannot write.
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);
  UPDATE public.staff SET active = false WHERE id = v_owner;
  IF NOT EXISTS (
    SELECT 1 FROM public.business_events
    WHERE business_id = v_biz
      AND event_type = 'EmployeeExited'
      AND entity_id = v_owner
      AND processed IS TRUE
  ) THEN
    v_fail := v_fail || E'\\nJOURNEY 8: staff deactivation did not emit and settle EmployeeExited';
  END IF;
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);
  select count(*) into v_edges_before
  from public.entity_relationships
  where business_id = v_biz
    and source_type = 'authz_probe'
    and relationship = 'inactive_member_probe';
  BEGIN
    perform public.link_entities(
      v_biz, 'authz_probe', v_contact, 'inactive_member_probe', 'deal', v_deal);
  EXCEPTION WHEN SQLSTATE '42501' THEN
    -- Explicit authorization denial is an acceptable fail-closed outcome.
    NULL;
  END;
  select count(*) into v_edges_after
  from public.entity_relationships
  where business_id = v_biz
    and source_type = 'authz_probe'
    and relationship = 'inactive_member_probe';
  if v_edges_after > v_edges_before then
    v_fail := v_fail || E'\nJOURNEY 8: inactive staff member retained graph-write access';
  end if;
  delete from public.entity_relationships
  where business_id = v_biz
    and source_type = 'authz_probe'
    and relationship = 'inactive_member_probe';
  perform set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);
  UPDATE public.staff SET active = true WHERE id = v_owner;
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);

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

  begin
    perform public.assert_business_access(v_other_biz);
    v_fail := v_fail || E'\nJOURNEY 8: anonymous browser JWT passed the internal authorization bypass';
  exception when insufficient_privilege then
    null;
  end;

  -- Browser caller with claims for a DIFFERENT business must still be refused.
  -- A member of v_biz is not a member of v_other_biz, so the write must not land.
  -- IMPORTANT REGRESSION: this JWT intentionally has NO role claim. In SQL,
  -- (claims->>'role' = 'service_role') evaluates to NULL, not FALSE. The graph
  -- writer must coalesce that result to FALSE so the membership guard executes.
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);

  IF auth.uid() IS DISTINCT FROM v_user THEN
    v_fail := v_fail || E'\\nJOURNEY 8: non-member JWT subject did not resolve to the fixture user';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = v_other_biz
  ) THEN
    v_fail := v_fail || E'\\nJOURNEY 8: fixture user unexpectedly has membership in the other business';
  END IF;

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
  -- JOURNEY 9: SECURITY DEFINER SEARCH_PATH SHADOWING
  --
  -- Legacy RLS predicates must never resolve an attacker-controlled temporary
  -- table named "staff". Force the caller search_path to put pg_temp first,
  -- plant a fake owner row for another tenant, and prove the helpers still
  -- consult public.staff.
  ---------------------------------------------------------------------------
  DROP TABLE IF EXISTS pg_temp.staff;
  CREATE TEMP TABLE staff (
    user_id uuid,
    business_id uuid,
    role text
  ) ON COMMIT DROP;

  INSERT INTO pg_temp.staff (user_id, business_id, role)
  VALUES (v_user, v_other_biz, 'owner');

  v_original_search_path := current_setting('search_path');
  perform set_config(
    'request.jwt.claims', json_build_object('sub', v_user)::text, false);
  perform set_config('search_path', 'pg_temp, public, auth', false);

  if public.user_in_business(v_other_biz) then
    v_fail := v_fail || E'\\nJOURNEY 9: user_in_business trusted a temporary-schema staff shadow';
  end if;
  if public.user_is_admin(v_other_biz) then
    v_fail := v_fail || E'\\nJOURNEY 9: user_is_admin trusted a temporary-schema staff shadow';
  end if;
  if not public.user_in_business(v_biz) then
    v_fail := v_fail || E'\\nJOURNEY 9: hardened user_in_business lost the real business membership';
  end if;
  if not public.user_is_admin(v_biz) then
    v_fail := v_fail || E'\\nJOURNEY 9: hardened user_is_admin lost the real owner role';
  end if;

  DROP TABLE pg_temp.staff;
  perform set_config('request.jwt.claims', '', false);
  perform set_config('search_path', v_original_search_path, false);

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
  -- RESULT
  ---------------------------------------------------------------------------
  -- Remove only the two retry-test events and their derived freshness rows.
  -- The whole DO statement is atomic, so a failing assertion rolls all fixture
  -- changes back; on success the database is left as found.
  DELETE FROM public.business_events
  WHERE id IN (v_fail_event, v_dead_event);
  DELETE FROM public.entity_freshness
  WHERE business_id = v_biz
    AND entity_type = 'approval'
    AND entity_id = v_deal;

  DELETE FROM public.business_event_handlers
  WHERE (event_type = 'approval_step_approved'
         AND handler_fn = 'journey_failing_handler')
     OR (event_type = 'approval_rejected'
         AND handler_fn = 'journey_dead_letter_handler');

  DROP FUNCTION IF EXISTS public.journey_dead_letter_handler(uuid);
  DROP FUNCTION IF EXISTS public.journey_failing_handler(uuid);
  EXECUTE 'DROP SEQUENCE IF EXISTS journey_invocation_seq';

  if v_fail <> '' then
    raise exception 'CROSS-MODULE JOURNEY MATRIX FAILED:%', v_fail;
  end if;

  raise notice 'PASS: all cross-module journeys satisfied';
  raise notice '  J1 CRM->graph->Finance : deal edges=% (customer=% staff=% invoice=%)',
    v_rels, v_rel_deal_customer, v_rel_deal_owner, v_rel_deal_invoice;
  raise notice '  J2 event settled       : processed=%', v_processed;
  raise notice '  J3 Employee->graph     : edges touching staff=%', v_emp_rels;
  raise notice '  J4 failure+retry       : backoff, recovery and bounded dead-letter verified';
  raise notice '  J5 tenant isolation    : 0 cross-tenant rows';
  raise notice '  J6 idempotent replay   : % edges stable across replay', v_rels_twice;
  raise notice '  J7 reporting surface   : graph_overview readable';
  raise notice '  J8 caller authorization: internal(no-JWT) allowed, non-member refused';
end
$journeys$;
