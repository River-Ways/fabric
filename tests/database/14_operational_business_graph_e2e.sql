-- ============================================================================
-- OPERATIONAL END-TO-END — the business graph, exercised with real writes
-- ============================================================================
--
-- WHY THIS SUITE EXISTS
--
-- Every other database suite here tests one boundary (tenant isolation, one
-- trigger, one RPC guard). None of them answers the question the business
-- actually asks: when a user does a thing, does the thing happen, and does
-- the consequence become visible where the product says it will?
--
-- That gap is not theoretical. Three separate P0s found in this repository
-- were all of the form "the codebase asserted a capability the running
-- system did not have" -- every products write failed on an absent column
-- (emit_inventory_low), 998's CREATE TABLE IF NOT EXISTS silently skipped
-- columns the app upserts into, and save_meeting_decisions wrote into
-- another tenant. tsc, lint and the unit suite could not see any of them,
-- because none of them writes to a database and looks at the result.
--
-- So this suite performs REAL writes as a REAL authenticated role and then
-- asserts the downstream consequence, in the shape of the product's own
-- graph:
--
--   auth -> organization -> people -> CRM -> customer -> opportunity
--        -> project -> task -> finance -> approval -> notification/activity
--
-- Each leg asserts BOTH that the write persisted AND that what the product
-- promises to derive from it actually exists. A leg that only checks "the
-- INSERT returned" would not have caught the products defect.
--
-- Run against a database with the full migration chain applied.
-- ============================================================================

DO $e2e$
DECLARE
  -- identities
  v_org      UUID := '0e2e0000-0000-4000-8000-000000000001';
  v_biz      UUID := '0e2e0000-0000-4000-8000-000000000002';
  v_user     UUID := '0e2e0000-0000-4000-8000-000000000003';
  v_staff    UUID := '0e2e0000-0000-4000-8000-000000000004';
  -- records built along the graph
  v_contact  UUID;
  v_deal     UUID;
  v_project  UUID;
  v_task     UUID;
  v_invoice  UUID;
  v_meeting  UUID;
  v_report   UUID := '0e2e0000-0000-4000-8000-0000000000fa';
  -- observations
  v_res      JSONB;
  v_n        INT;
  v_txt      TEXT;
  v_num      NUMERIC;
  v_create_meeting_definition TEXT;
  v_start_meeting_definition TEXT;
  v_end_meeting_definition TEXT;
  v_leave_meeting_definition TEXT;
  v_guest_leave_definition TEXT;
BEGIN
  ---------------------------------------------------------------------------
  -- LEG 0 -- a clean tenant to run in. Self-contained: no reliance on any
  -- fixture another suite happened to leave behind (suite 05 depends on
  -- pre-seeded businesses, which is exactly why it cannot run in CI).
  --
  -- Re-runnable: the suite deletes its own prior rows first, so it can be run
  -- repeatedly against the same database without a unique-key collision.
  ---------------------------------------------------------------------------
  DELETE FROM public.meeting_decisions
   WHERE meeting_id IN (SELECT id FROM public.meetings WHERE business_id IN (v_biz, '0e2e0000-0000-4000-8000-0000000000f3'));
  DELETE FROM public.meetings WHERE business_id IN (v_biz, '0e2e0000-0000-4000-8000-0000000000f3');
  DELETE FROM public.approvals WHERE business_id = v_biz;
  DELETE FROM public.payments WHERE business_id = v_biz;
  DELETE FROM public.invoice_items
   WHERE invoice_id IN (SELECT id FROM public.invoices WHERE business_id = v_biz);
  DELETE FROM public.invoices WHERE business_id = v_biz;
  DELETE FROM public.tasks WHERE business_id = v_biz;
  DELETE FROM public.projects WHERE business_id = v_biz;
  DELETE FROM public.deals WHERE business_id = v_biz;
  DELETE FROM public.contacts WHERE business_id = v_biz;
  DELETE FROM public.business_events WHERE business_id = v_biz;
  DELETE FROM public.kpi_metrics WHERE business_id = v_biz;
  DELETE FROM public.reporting_structure WHERE business_id IN (v_biz, '0e2e0000-0000-4000-8000-0000000000f3');
  DELETE FROM public.staff WHERE business_id IN (v_biz, '0e2e0000-0000-4000-8000-0000000000f3');
  DELETE FROM public.businesses WHERE id IN (v_biz, '0e2e0000-0000-4000-8000-0000000000f3');
  DELETE FROM public.organizations WHERE id IN (v_org, '0e2e0000-0000-4000-8000-0000000000f1');

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'E2E Operations Org') ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email)
  VALUES (v_user, 'e2e-operations@example.test') ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES (v_biz, 'E2E Operations Ltd', v_org) ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, email, role)
  VALUES (v_staff, v_biz, v_user, 'E2E Owner', 'e2e-operations@example.test', 'owner')
  ON CONFLICT (id) DO NOTHING;

  -- Become that user. Every write below is therefore subject to the real
  -- RLS policies and the real authorization guards -- not run as superuser,
  -- which would bypass RLS and prove nothing.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_user::text)::text,
    false
  );

  ---------------------------------------------------------------------------
  -- LEG 1 -- ORGANIZATION -> PEOPLE. The identity chain must resolve, or
  -- every RLS policy that keys off get_current_staff() silently returns
  -- nothing and the whole app looks empty.
  ---------------------------------------------------------------------------
  SELECT business_id INTO v_txt FROM public.get_current_staff();
  IF v_txt IS NULL OR v_txt::UUID IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'E2E FAIL leg1: get_current_staff() did not resolve to the seeded business (got %)', v_txt;
  END IF;

  SELECT count(*) INTO v_n FROM public.staff WHERE business_id = v_biz;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg1: expected 1 staff member, found %', v_n;
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 2 -- CRM -> CUSTOMER -> OPPORTUNITY. A contact and a deal linked to
  -- it. The link is the point: an unlinked deal cannot be traced back to a
  -- customer on any timeline or report.
  ---------------------------------------------------------------------------
  INSERT INTO public.contacts (business_id, name, email, company)
  VALUES (v_biz, 'E2E Customer', 'customer@example.test', 'E2E Customer Co')
  RETURNING id INTO v_contact;

  INSERT INTO public.deals (business_id, title, value, stage, contact_id, owner_id)
  VALUES (v_biz, 'E2E Opportunity', 250000, 'negotiation', v_contact, v_staff)
  RETURNING id INTO v_deal;

  SELECT count(*) INTO v_n FROM public.deals
  WHERE id = v_deal AND business_id = v_biz AND contact_id = v_contact;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg2: deal did not persist with its contact link';
  END IF;

  -- Cross-record navigation: the contact must be reachable FROM the deal.
  -- This is the relationship the CRM timeline renders.
  SELECT c.name INTO v_txt
  FROM public.deals d JOIN public.contacts c ON c.id = d.contact_id
  WHERE d.id = v_deal;
  IF v_txt IS DISTINCT FROM 'E2E Customer' THEN
    RAISE EXCEPTION 'E2E FAIL leg2: deal -> contact navigation broken (got %)', v_txt;
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 3 -- PROJECT -> TASK. A task inside a project, assigned to a person.
  -- tasks.project_id is one of the columns 998 declared with
  -- CREATE TABLE IF NOT EXISTS and therefore never created; this leg is the
  -- regression guard for that exact class.
  ---------------------------------------------------------------------------
  INSERT INTO public.projects (business_id, name, status, owner_id)
  VALUES (v_biz, 'E2E Project', 'active', v_staff)
  RETURNING id INTO v_project;

  INSERT INTO public.tasks (business_id, project_id, title, status, assignee_id, created_by)
  VALUES (v_biz, v_project, 'E2E Task', 'todo', v_staff, v_staff)
  RETURNING id INTO v_task;

  SELECT count(*) INTO v_n FROM public.tasks
  WHERE id = v_task AND project_id = v_project AND business_id = v_biz;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg3: task did not persist inside its project';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 4 -- FINANCE. The invoice is created through the canonical RPC, not
  -- a raw INSERT, so the server-side total calculation is what gets tested.
  -- 2 x 100000 with 7.5% VAT must total 215000, not whatever a client sent.
  ---------------------------------------------------------------------------
  v_res := public.create_invoice(
    p_client_name  => 'E2E Customer',
    p_client_email => 'customer@example.test',
    p_items        => '[{"description":"E2E line","quantity":2,"unit_price":100000}]'::jsonb,
    p_vat_rate     => 0.075
  );

  IF COALESCE((v_res->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'E2E FAIL leg4: create_invoice refused a valid invoice (%)', v_res;
  END IF;

  v_invoice := (v_res->>'invoice_id')::UUID;
  v_num := (v_res->>'total')::NUMERIC;
  IF v_num IS DISTINCT FROM 215000::NUMERIC THEN
    RAISE EXCEPTION 'E2E FAIL leg4: server-side total wrong (expected 215000, got %)', v_num;
  END IF;

  SELECT count(*) INTO v_n FROM public.invoice_items WHERE invoice_id = v_invoice;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg4: invoice persisted without its line items';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 5 -- FINANCE consequence. Paying PART of the invoice must move the
  -- balance and the status, and must be idempotent on the reference. The
  -- product shows this balance on the invoice, the customer record and the
  -- cashflow view, so a silent failure here is a wrong number on three
  -- screens.
  ---------------------------------------------------------------------------
  v_res := public.record_invoice_payment(
    p_invoice_id => v_invoice, p_amount => 100000,
    p_payment_method => 'manual', p_reference => 'E2E-REF-1'
  );
  IF COALESCE((v_res->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'E2E FAIL leg5: partial payment refused (%)', v_res;
  END IF;

  SELECT balance INTO v_num FROM public.invoices WHERE id = v_invoice;
  IF v_num IS DISTINCT FROM 115000::NUMERIC THEN
    RAISE EXCEPTION 'E2E FAIL leg5: balance after partial payment wrong (expected 115000, got %)', v_num;
  END IF;

  SELECT count(*) INTO v_n FROM public.payments WHERE invoice_id = v_invoice;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg5: payment row not persisted';
  END IF;

  -- Same reference again: must NOT create a second payment (the double-charge
  -- guard) and must report idempotency.
  v_res := public.record_invoice_payment(
    p_invoice_id => v_invoice, p_amount => 100000,
    p_payment_method => 'manual', p_reference => 'E2E-REF-1'
  );
  IF COALESCE((v_res->>'idempotent')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'E2E FAIL leg5: duplicate reference was not reported idempotent (%)', v_res;
  END IF;
  SELECT count(*) INTO v_n FROM public.payments WHERE invoice_id = v_invoice;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg5: duplicate reference created a second payment (% rows)', v_n;
  END IF;

  -- Overpayment must be refused, not silently accepted.
  v_res := public.record_invoice_payment(
    p_invoice_id => v_invoice, p_amount => 999999,
    p_payment_method => 'manual', p_reference => 'E2E-REF-2'
  );
  IF COALESCE((v_res->>'ok')::boolean, false) IS TRUE THEN
    RAISE EXCEPTION 'E2E FAIL leg5: overpayment was accepted (%)', v_res;
  END IF;

  -- Settle it. Status must reach 'paid' and balance zero -- the state the
  -- entitlement and reporting logic reads.
  v_res := public.record_invoice_payment(
    p_invoice_id => v_invoice, p_amount => 115000,
    p_payment_method => 'manual', p_reference => 'E2E-REF-3'
  );
  SELECT status, balance INTO v_txt, v_num FROM public.invoices WHERE id = v_invoice;
  IF v_txt IS DISTINCT FROM 'paid' OR v_num IS DISTINCT FROM 0::NUMERIC THEN
    RAISE EXCEPTION 'E2E FAIL leg5: settled invoice is % / balance % (expected paid / 0)', v_txt, v_num;
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 6 -- FINANCE -> KPI consequence. A settled invoice must move the
  -- governed metric the dashboard actually reads. This leg is the regression
  -- guard for the P0 found while writing it: refresh_business_metrics wrote
  -- nothing at all, because its dedup index was partial (unusable as an
  -- ON CONFLICT arbiter) AND its OUT parameter `status` shadowed every
  -- invoices.status / tasks.status / projects.status reference (42702). Both
  -- failures were swallowed by the per-metric EXCEPTION block and surfaced as
  -- the string 'error', so kpi_metrics stayed empty and the Executive Cockpit
  -- health card had nothing to score.
  --
  -- Asserting the METRIC (not just "a row exists") is the point: a row with
  -- status='error' and a NULL value is exactly the silent failure this
  -- repository keeps producing.
  ---------------------------------------------------------------------------
  PERFORM public.refresh_business_metrics(v_biz);

  SELECT count(*) INTO v_n FROM public.kpi_metrics
  WHERE business_id = v_biz AND current_value IS NOT NULL;
  IF v_n < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg6: refresh_business_metrics wrote no usable metric values on a tenant with a settled invoice';
  END IF;

  SELECT count(*) INTO v_n FROM public.kpi_metrics
  WHERE business_id = v_biz AND confidence = 'error';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg6: % governed metric(s) failed to calculate (status=error)', v_n;
  END IF;

  -- revenue_collected sums invoices that are PAID. The invoice was settled
  -- above for 215000, so the metric must reflect real money, not zero.
  SELECT current_value INTO v_num FROM public.kpi_metrics
  WHERE business_id = v_biz AND metric_key = 'revenue_collected'
  ORDER BY period_end DESC NULLS LAST LIMIT 1;
  IF v_num IS NULL OR v_num < 215000 THEN
    RAISE EXCEPTION 'E2E FAIL leg6: revenue_collected is % after a settled 215000 invoice', v_num;
  END IF;

  -- customer_count derives from the same invoices, so it must see the payer.
  SELECT current_value INTO v_num FROM public.kpi_metrics
  WHERE business_id = v_biz AND metric_key = 'customer_count'
  ORDER BY period_end DESC NULLS LAST LIMIT 1;
  IF v_num IS NULL OR v_num < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg6: customer_count is % despite a real customer', v_num;
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 7 -- APPROVAL. An approval request must persist with its business
  -- scope, and its lifecycle must be readable back -- the Approvals page and
  -- the "what needs you" card both depend on this.
  ---------------------------------------------------------------------------
  INSERT INTO public.approvals (business_id, entity_type, entity_id, requester_id, status, amount, description)
  VALUES (v_biz, 'invoice', v_invoice, v_staff, 'pending', 215000, 'E2E approval')
  RETURNING id INTO v_task;

  SELECT count(*) INTO v_n FROM public.approvals
  WHERE id = v_task AND business_id = v_biz AND status = 'pending';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg7: approval request did not persist as pending';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 8 -- NOTIFICATION / ACTIVITY. The graph must produce an observable
  -- trace. business_events is the platform's nervous system (058) and
  -- useBusinessPulse renders it live; a write that leaves no event is
  -- invisible in the Activity feed.
  ---------------------------------------------------------------------------
  SELECT count(*) INTO v_n FROM public.business_events WHERE business_id = v_biz;
  IF v_n < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg8: the business graph produced no business_events (Activity feed would be empty)';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 9 -- MEETING + DECISION. A meeting with a recorded decision, which
  -- must persist AND remain scoped to its own tenant. save_meeting_decisions
  -- was the anon-reachable writer fixed alongside this suite; this leg is
  -- the positive half of that guard.
  ---------------------------------------------------------------------------
  INSERT INTO public.meetings (id, business_id, staff_id, title, date, start_time, created_by)
  VALUES ('0e2e0000-0000-4000-8000-000000000009', v_biz, v_staff, 'E2E Meeting',
          CURRENT_DATE, '10:00', v_staff)
  RETURNING id INTO v_meeting;

  -- Meeting creator fields must be derived from the authenticated staff row.
  SELECT pg_get_functiondef('public.create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)'::regprocedure)
    INTO v_create_meeting_definition;
  IF position('P_BUSINESS_ID, V_STAFF_ID, V_STAFF_ID' IN upper(v_create_meeting_definition)) = 0
     OR position('COALESCE(P_CREATED_BY' IN upper(v_create_meeting_definition)) > 0
     OR position('MEETING CREATOR MUST MATCH' IN upper(v_create_meeting_definition)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg9: meeting creator identity is caller-spoofable';
  END IF;

  -- Host lifecycle controls and participant self-leave must be identity-bound.
  SELECT pg_get_functiondef('public.start_meeting(uuid)'::regprocedure) INTO v_start_meeting_definition;
  SELECT pg_get_functiondef('public.end_meeting(uuid)'::regprocedure) INTO v_end_meeting_definition;
  SELECT pg_get_functiondef('public.leave_meeting(uuid,uuid)'::regprocedure) INTO v_leave_meeting_definition;
  SELECT pg_get_functiondef('public.leave_meeting_guest(uuid,uuid,text)'::regprocedure) INTO v_guest_leave_definition;
  IF position('V_ACTOR_STAFF_ID <> V_HOST_STAFF_ID' IN upper(v_start_meeting_definition)) = 0
     OR position('V_ACTOR_STAFF_ID <> V_HOST_STAFF_ID' IN upper(v_end_meeting_definition)) = 0
     OR position('V_PARTICIPANT_USER_ID = AUTH.UID()' IN upper(v_leave_meeting_definition)) = 0
     OR position('MP.GUEST_TOKEN = P_GUEST_TOKEN' IN upper(v_guest_leave_definition)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg9: meeting lifecycle authorization is not identity-bound';
  END IF;

  IF has_table_privilege('authenticated', 'public.meetings', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meetings', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meetings', 'DELETE')
     OR has_table_privilege('anon', 'public.meetings', 'INSERT')
     OR has_table_privilege('anon', 'public.meetings', 'UPDATE')
     OR has_table_privilege('anon', 'public.meetings', 'DELETE') THEN
    RAISE EXCEPTION 'E2E FAIL leg9: browser roles can bypass meeting lifecycle RPCs';
  END IF;

  IF has_table_privilege('authenticated', 'public.meeting_participants', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'DELETE')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'DELETE') THEN
    RAISE EXCEPTION 'E2E FAIL leg9: browser roles can forge or rewrite meeting attendance';
  END IF;

  SELECT pg_get_functiondef('public.record_meeting_participant_event(uuid,uuid,text,jsonb)'::regprocedure)
    INTO v_start_meeting_definition;
  IF position('V_PARTICIPANT_USER_ID = AUTH.UID()' IN upper(v_start_meeting_definition)) = 0
     OR position('V_PARTICIPANT_STAFF_ID = V_STAFF_ID' IN upper(v_start_meeting_definition)) = 0
     OR position('V_STAFF.ROLE NOT IN' IN upper(v_start_meeting_definition)) > 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg9: participant connection events can be impersonated';
  END IF;

  v_res := public.save_meeting_decisions(
    p_meeting_id => v_meeting,
    p_decisions  => '[{"text":"E2E decision recorded"}]'::jsonb
  );
  IF COALESCE((v_res->>'decisions_saved')::int, 0) < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg9: legitimate decision was not saved (%)', v_res;
  END IF;

  SELECT count(*) INTO v_n FROM public.meeting_decisions WHERE meeting_id = v_meeting;
  IF v_n < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg9: decision row not persisted';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 10 -- PERSPECTIVE. The intelligence layer must answer for a business
  -- that now has real data. business_brain composes state + diagnosis + next
  -- best action; if it degrades to nothing on a populated tenant, the
  -- homepage has nothing to show regardless of how much data exists.
  ---------------------------------------------------------------------------
  v_res := public.business_brain(v_biz);
  IF v_res IS NULL THEN
    RAISE EXCEPTION 'E2E FAIL leg10: business_brain returned NULL on a populated tenant';
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 11 -- TENANT SCOPE held across the whole run. Everything above was
  -- written as tenant A. A second tenant must see none of it. This is the
  -- assertion that turns "it works" into "it works and it is contained".
  --
  -- Order matters: tenant B's rows are created while the session is still
  -- tenant A's (a server-side / bootstrap insert, which is_business_member
  -- authorizes by design when no JWT claims are present). Only once B exists
  -- do we switch the session to B. Switching first would make B's own staff
  -- INSERT fail its membership check -- which is correct behaviour, but it
  -- would test the wrong thing.
  ---------------------------------------------------------------------------
  PERFORM set_config('request.jwt.claims', '', false);

  INSERT INTO public.organizations (id, name)
  VALUES ('0e2e0000-0000-4000-8000-0000000000f1', 'E2E Other Org') ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email)
  VALUES ('0e2e0000-0000-4000-8000-0000000000f2', 'e2e-other@example.test') ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id)
  VALUES ('0e2e0000-0000-4000-8000-0000000000f3', 'E2E Other Ltd', '0e2e0000-0000-4000-8000-0000000000f1')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, business_id, user_id, name, email, role)
  VALUES ('0e2e0000-0000-4000-8000-0000000000f4', '0e2e0000-0000-4000-8000-0000000000f3',
          '0e2e0000-0000-4000-8000-0000000000f2', 'E2E Other', 'e2e-other@example.test', 'owner')
  ON CONFLICT (id) DO NOTHING;

  -- Now become tenant B.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', '0e2e0000-0000-4000-8000-0000000000f2'::text)::text,
    false
  );

  -- As tenant B, the canonical read paths must not see tenant A's records.
  --
  -- A DO block runs as the connecting role, and postgres SUPERUSER bypasses
  -- RLS entirely -- so querying here would prove nothing about tenant
  -- isolation (this repository has been bitten by exactly that: a superuser
  -- cross-tenant check that always returned 0). Switch to the real
  -- `authenticated` role so the RLS policies are what is actually under test.
  BEGIN
    v_res := public.business_brain(v_biz);
    IF v_res IS NOT NULL AND v_res ? 'state' THEN
      RAISE EXCEPTION 'E2E FAIL leg11: non-member received another tenant''s business_brain payload';
    END IF;
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;  -- expected: refused
    WHEN OTHERS THEN
      IF SQLERRM ILIKE '%Unauthorized%' OR SQLERRM ILIKE '%not a member%' THEN
        NULL;  -- expected: refused
      ELSE
        RAISE;
      END IF;
  END;

  -- Real RLS check, as the authenticated role.
  SET LOCAL ROLE authenticated;

  SELECT count(*) INTO v_n FROM public.deals WHERE id = v_deal;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg11: tenant B can read tenant A''s deal (RLS leak)';
  END IF;

  SELECT count(*) INTO v_n FROM public.invoices WHERE id = v_invoice;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg11: tenant B can read tenant A''s invoice (RLS leak)';
  END IF;

  SELECT count(*) INTO v_n FROM public.tasks WHERE id = v_task;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg11: tenant B can read tenant A''s task (RLS leak)';
  END IF;

  -- And tenant B must still see its OWN data -- otherwise "isolation" could be
  -- achieved by simply denying everything, which is a different bug.
  SELECT count(*) INTO v_n FROM public.staff WHERE business_id = '0e2e0000-0000-4000-8000-0000000000f3';
  IF v_n < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg11: tenant B cannot see its own staff row (over-restrictive RLS)';
  END IF;

  RESET ROLE;

  -- LEG 12 -- ZERO-ARGUMENT RPCs THE APP ACTUALLY CALLS.
  --
  -- The generated membership guards in zz_rpc_role_authorization_closure.sql
  -- were inserted mechanically, including into functions that take no
  -- p_business_id. plpgsql resolves an unknown identifier only at execution,
  -- so those functions were created successfully, the chain applied cleanly,
  -- and every earlier leg of this suite passed -- while the page that calls
  -- them was broken for every user. get_org_chart() failed with
  --   column "p_business_id" does not exist
  -- and Organogram.tsx calls exactly that zero-argument overload.
  --
  -- A function that cannot be executed at all is indistinguishable from a
  -- feature that does not work, so assert each one RUNS as a real member.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', '0e2e0000-0000-4000-8000-0000000000f2'::text)::text,
    false
  );
  SET LOCAL ROLE authenticated;

  BEGIN
    PERFORM * FROM public.get_org_chart();
  EXCEPTION
    WHEN OTHERS THEN
      RAISE EXCEPTION 'E2E FAIL leg12: get_org_chart() is not executable as a member (%)', SQLERRM;
  END;

  RESET ROLE;

  ---------------------------------------------------------------------------
  -- LEG 13 -- ORGANIZATION STRUCTURE. A reporting line written through
  -- set_reporting_manager must actually appear on the org chart.
  --
  -- Leg 12 proved get_org_chart() runs. That is not the same as it working:
  -- reporting_structure is the ONLY table the chart reads, and until now
  -- nothing in the product ever wrote to it, so the chart was guaranteed
  -- empty for every real business. A function that runs and always returns
  -- nothing is still a dead feature, so assert the consequence.
  ---------------------------------------------------------------------------
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_user::text)::text,
    false
  );
  SET LOCAL ROLE authenticated;

  -- Root: the owner sits at the top with no manager.
  PERFORM public.set_reporting_manager(v_staff, NULL, 'E2E Chief Executive');

  -- A second person reporting to the owner.
  INSERT INTO public.staff (id, business_id, user_id, name, email, role)
  VALUES (v_report, v_biz, '0e2e0000-0000-4000-8000-0000000000f9', 'E2E Report',
          'e2e-report@example.test', 'staff')
  ON CONFLICT (id) DO NOTHING;

  PERFORM public.set_reporting_manager(v_report, v_staff, 'E2E Analyst');

  RESET ROLE;

  SELECT count(*) INTO v_n
  FROM public.get_org_chart() oc
  WHERE oc.staff_id = v_report
    AND oc.manager_id = v_staff
    AND oc.position_title = 'E2E Analyst';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg13: reporting line did not reach the org chart';
  END IF;

  -- The chart must attribute the direct report to the manager, which is the
  -- count the Organogram renders on each node.
  SELECT oc.direct_report_count INTO v_n
  FROM public.get_org_chart() oc
  WHERE oc.staff_id = v_staff;
  IF v_n < 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg13: manager shows no direct reports (got %)', v_n;
  END IF;

  ---------------------------------------------------------------------------
  -- LEG 14 -- SCHEDULED JOBS. The hourly pg_cron intelligence jobs must
  -- actually do work, and browser callers must still be refused.
  --
  -- compute_business_health, run_recommendation_rules, scan_data_quality and
  -- scan_exceptions all open with the get_current_staff() membership guard.
  -- get_current_staff() resolves the caller through auth.uid(), which is NULL
  -- under pg_cron, so every scheduled run returned before doing anything --
  -- and the fan-out wrappers still counted the business as scanned. The
  -- intelligence tables were never refreshed in production.
  --
  -- Leg 12/13 proved a function can run yet always return nothing. This leg
  -- asserts the consequence instead: an overdue invoice must surface as an
  -- exception once the scheduler identity is recognised, and must NOT surface
  -- for a caller who is not a member.
  ---------------------------------------------------------------------------
  INSERT INTO public.invoices (id, business_id, client_name, total, status, due_date, issue_date, invoice_number)
  VALUES ('0e2e0000-0000-4000-8000-0000000000fa', v_biz, 'E2E Overdue Co', 250000,
          'overdue', CURRENT_DATE - 40, CURRENT_DATE - 70, 'E2E-INV-OVD')
  ON CONFLICT (id) DO NOTHING;

  -- A browser caller who is not a member must be refused: no exception row.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'aa000000-0000-4000-8000-000000000099')::text,
    false
  );
  PERFORM public.scan_exceptions(v_biz);
  SELECT count(*) INTO v_n
  FROM public.attention_exceptions
  WHERE business_id = v_biz AND entity_id = '0e2e0000-0000-4000-8000-0000000000fa';
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg14: a non-member wrote an attention exception';
  END IF;

  -- The scheduler identity (no JWT, no anon/authenticated role) must do work.
  PERFORM set_config('request.jwt.claims', '', false);
  SELECT count(*) INTO v_n
  FROM public.attention_exceptions
  WHERE business_id = v_biz AND entity_id = '0e2e0000-0000-4000-8000-0000000000fa';
  IF public.is_scheduler_context() IS NOT TRUE THEN
    RAISE EXCEPTION 'E2E FAIL leg14: scheduler context not recognised';
  END IF;
  PERFORM public.scan_exceptions(v_biz);
  SELECT count(*) INTO v_n
  FROM public.attention_exceptions
  WHERE business_id = v_biz AND entity_id = '0e2e0000-0000-4000-8000-0000000000fa';
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg14: scheduled scan produced no exception (got %)', v_n;
  END IF;

  -- A member reading the same table must still see the row: the fix admits the
  -- scheduler, it does not bypass RLS.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', v_user::text)::text,
    false
  );
  SET LOCAL ROLE authenticated;
  SELECT count(*) INTO v_n
  FROM public.attention_exceptions
  WHERE business_id = v_biz AND entity_id = '0e2e0000-0000-4000-8000-0000000000fa';
  RESET ROLE;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'E2E FAIL leg14: member cannot see the exception the scheduler wrote (got %)', v_n;
  END IF;

  -- The scheduler-context repair must survive the zz_* guard closures, which
  -- re-declare every business_id RPC from a generator that re-inserts the bare
  -- membership guard. Applied before them, the repair is silently overwritten
  -- and every cron job goes back to no-oping. Assert it on all seven workers.
  PERFORM set_config('request.jwt.claims', '', false);
  SELECT count(*) INTO v_n
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN (
      'compute_business_health', 'run_recommendation_rules', 'scan_data_quality',
      'scan_exceptions', 'refresh_business_metrics', 'sync_kr_from_metric',
      'run_behavior_recommendation_rules'
    )
    AND p.pronargs = 1
    AND p.prosrc LIKE '%is_scheduler_context%';
  IF v_n <> 7 THEN
    RAISE EXCEPTION
      'E2E FAIL leg14: only % of 7 scheduled workers kept the scheduler guard — the zz_* closures overwrote the repair', v_n;
  END IF;

  -- And they must actually do work under the scheduler, not merely hold the guard.
  SELECT count(*) INTO v_n FROM public.refresh_business_metrics(v_biz);
  IF v_n = 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg14: scheduled refresh_business_metrics did no work';
  END IF;
  IF public.sync_kr_from_metric(v_biz) IS NULL THEN
    RAISE EXCEPTION 'E2E FAIL leg14: scheduled sync_kr_from_metric did no work';
  END IF;
  SELECT count(*) INTO v_n FROM public.run_behavior_recommendation_rules(v_biz);
  IF v_n = 0 THEN
    RAISE EXCEPTION 'E2E FAIL leg14: scheduled run_behavior_recommendation_rules did no work';
  END IF;

  -- Meeting participant privacy: only host/self can read participant rows,
  -- and browser roles cannot read guest bearer tokens.
  IF has_column_privilege('authenticated', 'public.meeting_participants', 'guest_token', 'SELECT')
     OR has_column_privilege('anon', 'public.meeting_participants', 'guest_token', 'SELECT') THEN
    RAISE EXCEPTION 'E2E FAIL meetings: guest bearer token is readable by browser roles';
  END IF;

  SELECT qual INTO v_txt
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'meeting_participants'
    AND policyname = 'meeting_participants_host_or_self_read';
  IF v_txt IS NULL
     OR position('STAFF_ID' IN upper(v_txt)) = 0
     OR position('USER_ID' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: participant visibility is not host-or-self scoped';
  END IF;

  SELECT pg_get_functiondef('public.invite_meeting_participant(uuid,uuid)'::regprocedure)
    INTO v_txt;
  IF position('M.STAFF_ID = V_HOST_STAFF_ID' IN upper(v_txt)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_txt)) = 0
     OR position('S.IS_ACTIVE = TRUE' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: invitation RPC lacks host and tenant guards';
  END IF;

  -- Recording and transcript material is visible only to meeting
  -- participants; browser roles cannot write media/transcript metadata.
  IF has_table_privilege('authenticated', 'public.meeting_media', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_media', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_media', 'DELETE')
     OR has_table_privilege('authenticated', 'public.meeting_transcripts', 'INSERT')
     OR has_table_privilege('authenticated', 'public.transcript_segments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_summaries', 'INSERT') THEN
    RAISE EXCEPTION 'E2E FAIL meetings: browser roles can rewrite meeting media or transcripts';
  END IF;

  SELECT pg_get_functiondef('public.generate_recording_signed_url(text,integer)'::regprocedure)
    INTO v_txt;
  IF position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0
     OR position('V_STAFF.ROLE NOT IN' IN upper(v_txt)) > 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: recording signed URL is not participant scoped';
  END IF;

  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='storage' AND tablename='objects'
    AND policyname='meeting_recordings_participant_read';
  IF v_txt IS NULL OR position('MEETING_MEDIA' IN upper(v_txt)) = 0
     OR position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: storage read policy is not exact-path participant scoped';
  END IF;

  -- A tenant member cannot self-enroll by calling the join-attempt or
  -- join RPC. Only the host or a pre-existing invitee can join.
  SELECT pg_get_functiondef('public.join_meeting(uuid,text)'::regprocedure)
    INTO v_txt;
  IF position('A HOST INVITATION IS REQUIRED TO JOIN THIS MEETING' IN upper(v_txt)) = 0
     OR position('IF NOT V_IS_GUEST AND V_STAFF_ID = V_HOST_STAFF_ID' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: non-host can self-enroll or start meeting';
  END IF;

  SELECT pg_get_functiondef('public.record_meeting_join_attempt(uuid,text)'::regprocedure)
    INTO v_txt;
  IF position('V_STAFF_ID = V_HOST_STAFF_ID' IN upper(v_txt)) = 0
     OR position('RETURN QUERY SELECT NULL::UUID, FALSE' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: join-attempt does not require a host or invitation';
  END IF;

  -- Meeting reports contain transcript-derived content. Only the host or
  -- a listed participant can generate or retrieve them.
  IF has_table_privilege('authenticated','public.meeting_reports','SELECT')
     OR has_table_privilege('authenticated','public.meeting_reports','INSERT')
     OR has_table_privilege('authenticated','public.meeting_reports','UPDATE')
     OR has_table_privilege('authenticated','public.meeting_reports','DELETE') THEN
    RAISE EXCEPTION 'E2E FAIL meetings: browser roles can access meeting reports directly';
  END IF;

  SELECT pg_get_functiondef('public.get_meeting_reports(uuid)'::regprocedure)
    INTO v_txt;
  IF position('ONLY THE MEETING HOST OR A LISTED PARTICIPANT' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: report retrieval is not participant scoped';
  END IF;
  SELECT pg_get_functiondef('public.generate_meeting_report(uuid,boolean)'::regprocedure)
    INTO v_txt;
  IF position('ONLY THE MEETING HOST OR A LISTED PARTICIPANT' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: report generation is not participant scoped';
  END IF;

  SELECT pg_get_functiondef('public.can_access_meeting_material(uuid)'::regprocedure) INTO v_txt;
  IF position('V_MEETING.VISIBILITY' IN upper(v_txt)) = 0
     OR position('MEETING_PARTICIPANTS' IN upper(v_txt)) = 0
     OR position('V_MEETING.VISIBILITY = ''PRIVATE''' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: sensitive material helper does not enforce host/participant/private rules';
  END IF;

  -- Meeting visibility modes must be enforced by the canonical helper and all sensitive read paths.
  SELECT pg_get_functiondef('public.can_access_meeting(uuid)'::regprocedure) INTO v_txt;
  IF position('V_MEETING.VISIBILITY' IN upper(v_txt)) = 0
     OR position('MEETING_PARTICIPANTS' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: visibility helper does not enforce all visibility modes';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='public' AND tablename='meetings'
    AND policyname='Business members can view meetings';
  IF v_txt IS NULL OR position('CAN_ACCESS_MEETING' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: metadata RLS bypasses visibility';
  END IF;
  SELECT pg_get_functiondef('public.join_meeting(uuid,text)'::regprocedure) INTO v_txt;
  IF position('CAN_ACCESS_MEETING' IN upper(v_txt)) = 0
     OR position('VISIBILITY' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: join RPC ignores visibility';
  END IF;
  SELECT pg_get_functiondef('public.get_meeting_reports(uuid)'::regprocedure) INTO v_txt;
  IF position('CAN_ACCESS_MEETING' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: report RPC ignores visibility';
  END IF;

  SELECT pg_get_functiondef('public.generate_meeting_token(uuid,text,text)'::regprocedure) INTO v_txt;
  IF position('VISIBILITY = ''PRIVATE''' IN upper(v_txt)) = 0
     OR position('V_STAFF_ID <> V_MEETING.STAFF_ID' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: private guest token issuance is not blocked or host is not enforced';
  END IF;
  SELECT pg_get_functiondef('public.invite_meeting_participant(uuid,uuid)'::regprocedure) INTO v_txt;
  IF position('VISIBILITY = ''PRIVATE''' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: private internal participant invitations are not blocked';
  END IF;
  SELECT pg_get_functiondef('public.send_meeting_chat_guest(uuid,text,text)'::regprocedure) INTO v_txt;
  IF position('VISIBILITY' IN upper(v_txt)) = 0
     OR position('PRIVATE' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: guest chat ignores private visibility';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='public' AND tablename='meeting_decisions'
    AND policyname='meeting_decisions_select';
  IF v_txt IS NULL OR position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: decisions are not participant scoped';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='public' AND tablename='meeting_actions'
    AND policyname='meeting_actions_select';
  IF v_txt IS NULL OR position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: actions are not participant scoped';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='public' AND tablename='meeting_chat_messages'
    AND policyname='meeting_chat_select_participant';
  IF v_txt IS NULL OR position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: chat is not participant scoped';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meetings'
      AND policyname='meetings_select_member'
  ) THEN
    RAISE EXCEPTION 'E2E FAIL meetings: legacy tenant-wide metadata policy remains';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='storage' AND tablename='objects'
    AND policyname='meeting_capture_objects_select';
  IF v_txt IS NULL OR position('CAN_ACCESS_MEETING_MATERIAL' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: native capture objects are not visibility scoped';
  END IF;
  SELECT qual INTO v_txt FROM pg_policies
  WHERE schemaname='realtime' AND tablename='messages'
    AND policyname='native_meeting_realtime_select';
  IF v_txt IS NOT NULL AND position('CAN_ACCESS_MEETING' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: realtime read policy ignores visibility';
  END IF;

  SELECT pg_get_functiondef('public.is_meeting_guest_token_valid(uuid,text)'::regprocedure) INTO v_txt;
  IF position('MEETING_PARTICIPANTS' IN upper(v_txt)) = 0
     OR position('PRIVATE' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: guest token validator is not visibility scoped';
  END IF;

  SELECT pg_get_functiondef('public.set_meeting_visibility(uuid,text)'::regprocedure) INTO v_txt;
  IF position('V_HOST_STAFF_ID' IN upper(v_txt)) = 0
     OR position('ONLY THE MEETING HOST CAN CHANGE VISIBILITY' IN upper(v_txt)) = 0
     OR position('BUSINESS' IN upper(v_txt)) = 0
     OR position('PARTICIPANTS' IN upper(v_txt)) = 0
     OR position('PRIVATE' IN upper(v_txt)) = 0 THEN
    RAISE EXCEPTION 'E2E FAIL meetings: visibility update RPC is not host-only or mode constrained';
  END IF;

  RAISE NOTICE 'OPERATIONAL E2E SUITE PASS: 14 legs — organization, people, CRM, customer, opportunity, project, task, finance (server totals, partial payment, idempotency, overpay refusal, settlement), governed KPIs, approval, activity, meeting decision, perspective, tenant containment (real RLS as authenticated), zero-arg RPC executability, organization structure, scheduled-job context';
END
$e2e$;
