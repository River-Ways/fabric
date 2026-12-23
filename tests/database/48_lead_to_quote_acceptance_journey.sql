-- 48 — Lead → Request → Quote → public acceptance (the revenue journey).
--
-- Acceptance bar: a real customer can complete the chain, and every state the
-- UI claims is a state the database actually holds. Each assertion therefore
-- re-reads persisted rows after an attempt; a returned value is never treated
-- as proof on its own.
--
-- Runs on the ci_shim surface with SET LOCAL ROLE to act as staff/anon.
-- Re-runnable: fixtures carry a random suffix.

\set ON_ERROR_STOP on
\pset pager off

DO $suite$
DECLARE
  run           TEXT := substr(replace(gen_random_uuid()::text,'-',''),1,10);
  v_org         UUID; v_biz UUID; v_owner UUID; v_oowner UUID;
  v_sales_uid   UUID; v_sales UUID;
  v_col_uid     UUID; v_colleague UUID;
  v_b_org       UUID; v_b_biz UUID; v_b_uid UUID; v_b_staff UUID;
  v_lead        UUID; v_blead UUID; v_req UUID; v_quote UUID; v_token TEXT;
  v_quote_b     UUID; v_token_b TEXT;
  v_res         JSONB; v_ok BOOLEAN; v_status TEXT; v_total NUMERIC;
  v_cnt         INT; v_notes INT;
  v_act         INT; v_lead_status TEXT; v_req_status TEXT;
  v_sha         TEXT; v_chk UUID; v_raised BOOLEAN;
  v_public_lead UUID; v_again UUID; v_ts1 TIMESTAMPTZ; v_ts2 TIMESTAMPTZ;
  v_ok3 BOOLEAN; v_draft_lead UUID; v_draft_req UUID; v_draft UUID;
BEGIN
  ------------------------------------------------------------------ fixtures
  INSERT INTO public.organizations(name) VALUES ('j48-a-'||run) RETURNING id INTO v_org;
  INSERT INTO public.businesses(name, organization_id) VALUES ('J48 Co '||run, v_org) RETURNING id INTO v_biz;
  INSERT INTO public.organizations(name) VALUES ('j48-b-'||run) RETURNING id INTO v_b_org;
  INSERT INTO public.businesses(name, organization_id) VALUES ('J48 Other '||run, v_b_org) RETURNING id INTO v_b_biz;

  INSERT INTO auth.users(id,email) VALUES (gen_random_uuid(),'j48-owner-'||run||'@example.test') RETURNING id INTO v_owner;
  INSERT INTO public.staff(business_id,user_id,name,email,role) VALUES (v_biz,v_owner,'J48 Owner','j48-owner-'||run||'@example.test','owner');
  INSERT INTO auth.users(id,email) VALUES (gen_random_uuid(),'j48-sales-'||run||'@example.test') RETURNING id INTO v_sales_uid;
  INSERT INTO public.staff(business_id,user_id,name,email,role) VALUES (v_biz,v_sales_uid,'J48 Sales','j48-sales-'||run||'@example.test','staff') RETURNING id INTO v_sales;

  INSERT INTO auth.users(id,email) VALUES (gen_random_uuid(),'j48-col-'||run||'@example.test') RETURNING id INTO v_col_uid;
  INSERT INTO public.staff(business_id,user_id,name,email,role) VALUES (v_biz,v_col_uid,'J48 Colleague','j48-col-'||run||'@example.test','staff') RETURNING id INTO v_colleague;
  INSERT INTO auth.users(id,email) VALUES (gen_random_uuid(),'j48-b-'||run||'@example.test') RETURNING id INTO v_b_uid;
  INSERT INTO public.staff(business_id,user_id,name,email,role) VALUES (v_b_biz,v_b_uid,'J48 B Owner','j48-b-'||run||'@example.test','owner') RETURNING id INTO v_b_staff;

  -- cross-tenant fixtures
  INSERT INTO public.leads(business_id,full_name,email,status) VALUES (v_b_biz,'Other Tenant Lead',run||'@example.test','new') RETURNING id INTO v_blead;

  ---------------------------------------------------- J1 lead (own business)
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_sales_uid)::text, true);
  SET LOCAL ROLE authenticated;

  INSERT INTO public.leads(business_id,full_name,email,status,source)
  VALUES (v_biz,'Ada Buyer', run||'@example.test','new','referral')
  RETURNING id INTO v_lead;

  SELECT business_id INTO STRICT v_chk FROM public.leads WHERE id = v_lead;
  IF v_chk <> v_biz THEN RAISE EXCEPTION 'J1 FAILED: lead not in own business'; END IF;
  RAISE NOTICE 'OK  J1  lead created in the caller''s business';

  ------------------------------------------------------ J2 assignment rules
  UPDATE public.leads SET assigned_to = v_sales WHERE id = v_lead;
  IF NOT FOUND THEN RAISE EXCEPTION 'J2 FAILED: self-assignment refused'; END IF;
  RAISE NOTICE 'OK  J2a self-assignment persists (positive control)';

  -- 2d298be's guard, exercised in the revenue path: a cross-tenant assignee.
  v_raised := false;
  BEGIN
    UPDATE public.leads SET assigned_to = v_b_staff WHERE id = v_lead;
  EXCEPTION WHEN OTHERS THEN
    v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J2b FAILED: cross-tenant assignee accepted'; END IF;
  SELECT assigned_to INTO STRICT v_chk FROM public.leads WHERE id = v_lead;
  IF v_chk <> v_sales THEN RAISE EXCEPTION 'J2c FAILED: assignee changed by a refused write'; END IF;
  RAISE NOTICE 'OK  J2b cross-tenant assignee refused and the row is unchanged';

  ------------------------------------------- J2d transfer needs authority
  v_raised := false;
  BEGIN
    UPDATE public.leads SET assigned_to = v_colleague WHERE id = v_lead;
  EXCEPTION WHEN OTHERS THEN
    v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J2d FAILED: staff transferred a lead to another person'; END IF;
  RAISE NOTICE 'OK  J2d staff cannot hand the lead to someone else';

  ------------------------------------------- J2e the assignee is told
  -- An assignment the assignee never learns about is not an assignment. The
  -- re-save proves the notification is keyed to the change, not to the write.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner)::text, true);
  SET LOCAL ROLE authenticated;
  UPDATE public.leads SET assigned_to = v_colleague WHERE id = v_lead;
  UPDATE public.leads SET assigned_to = v_colleague WHERE id = v_lead;
  RESET ROLE;

  SELECT count(*) INTO v_cnt FROM public.notifications
   WHERE user_id = v_col_uid AND entity_type = 'leads' AND entity_id = v_lead;
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'J2e FAILED: the assignee received % notifications (expected exactly 1)', v_cnt;
  END IF;
  RAISE NOTICE 'OK  J2e the assignee is notified once, and a re-save does not notify again';

  RESET ROLE;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner)::text, true);
  SET LOCAL ROLE authenticated;

  ---------------------------------------- J3 request (customer need)
  v_req := public.create_lead_request(v_lead, 'service', 'Roof repair for 3 units', 'Leaking sections', NULL, 3, 'Lagos', 450000, 'high', '[]'::jsonb);
  IF v_req IS NULL THEN RAISE EXCEPTION 'J3 FAILED: no request id returned'; END IF;
  SELECT status INTO STRICT v_req_status FROM public.lead_requests WHERE id = v_req AND business_id = v_biz;
  SELECT status INTO STRICT v_lead_status FROM public.leads WHERE id = v_lead;
  IF v_lead_status <> 'contacted' THEN RAISE EXCEPTION 'J3 FAILED: lead did not advance (got %)', v_lead_status; END IF;
  RAISE NOTICE 'OK  J3  request persisted (#%) and the lead advanced to contacted', (SELECT request_number FROM public.lead_requests WHERE id = v_req);

  ---------------------------------------- J4 quote (priced by the server)
  v_quote := public.create_quote(
    p_lead_id   => v_lead,
    p_title     => 'Roof repair quotation',
    p_items     => '[{"name":"Roof panel","quantity":3,"unit_price":120000},{"name":"Labour","quantity":1,"unit_price":80000}]'::jsonb,
    p_request_id=> v_req,
    p_subtotal  => NULL,
    p_vat       => 0,
    p_valid_until => NOW() + interval '14 days'
  );
  SELECT total, access_token, status INTO STRICT v_total, v_token, v_status
    FROM public.quotes WHERE id = v_quote AND business_id = v_biz;
  IF v_total <> 440000 THEN RAISE EXCEPTION 'J4 FAILED: total not server-computed (got %)', v_total; END IF;
  IF v_status <> 'draft' THEN RAISE EXCEPTION 'J4 FAILED: quote should start draft (got %)', v_status; END IF;
  IF v_token IS NULL OR length(v_token) < 32 THEN RAISE EXCEPTION 'J4 FAILED: no usable share token'; END IF;
  SELECT status INTO STRICT v_req_status FROM public.lead_requests WHERE id = v_req;
  IF v_req_status <> 'quoted' THEN RAISE EXCEPTION 'J4 FAILED: request not marked quoted (got %)', v_req_status; END IF;
  RAISE NOTICE 'OK  J4  quote persisted, total %, request advanced to quoted', v_total;

  ------------------------------------- J4b the chain links are persisted
  SELECT count(*) INTO v_cnt FROM public.quotes
   WHERE id = v_quote AND lead_id = v_lead AND request_id = v_req;
  IF v_cnt <> 1 THEN RAISE EXCEPTION 'J4b FAILED: quote lost its lead/request links'; END IF;
  RAISE NOTICE 'OK  J4b quote keeps lead_id + request_id (the chain is persisted, not implied)';

  ------------------------------- J5 a draft must not be visible to a customer
  RESET ROLE;
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);

  v_res := public.get_quote_by_token(v_token);
  IF v_res IS NOT NULL THEN RAISE EXCEPTION 'J5 FAILED: a draft quote was visible through the portal'; END IF;
  RAISE NOTICE 'OK  J5  draft quote is not visible to an anonymous visitor';

  ------------------------------- J5b anon cannot read the table at all
  BEGIN
    SELECT count(*) INTO v_cnt FROM public.quotes WHERE id = v_quote;
    IF v_cnt <> 0 THEN RAISE EXCEPTION 'J5b FAILED: anon read % quote rows directly', v_cnt; END IF;
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RESET ROLE;

  ------------------------------------------------ J6 operator sends the quote
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner)::text, true);
  SET LOCAL ROLE authenticated;
  v_ok := public.transition_demand('quote', v_quote, 'sent', NULL);
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'J6 FAILED: transition_demand refused to send the quote'; END IF;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF v_status <> 'sent' THEN RAISE EXCEPTION 'J6 FAILED: quote not sent (got %)', v_status; END IF;
  RAISE NOTICE 'OK  J6  operator sent the quote (draft -> sent)';
  RESET ROLE;

  ------------------------------------------- J7 the customer opens the link (anon)
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_res := public.get_quote_by_token(v_token);
  IF v_res IS NULL THEN RAISE EXCEPTION 'J7 FAILED: customer could not open a sent quote'; END IF;
  IF (v_res->>'business_name') <> ('J48 Co '||run) THEN RAISE EXCEPTION 'J7 FAILED: wrong business name in the portal'; END IF;
  IF (v_res->>'total')::numeric <> 440000 THEN RAISE EXCEPTION 'J7 FAILED: portal total % <> 440000', (v_res->>'total'); END IF;
  IF jsonb_array_length(v_res->'items') <> 2 THEN RAISE EXCEPTION 'J7 FAILED: portal items not shown'; END IF;
  -- the closure contract: internals are not exposed to a public visitor
  IF v_res ? 'access_token' THEN RAISE EXCEPTION 'J7 FAILED: portal leaks access_token'; END IF;
  IF v_res ? 'client_email' THEN RAISE EXCEPTION 'J7 FAILED: portal leaks client_email'; END IF;
  IF v_res ? 'lead_name'    THEN RAISE EXCEPTION 'J7 FAILED: portal leaks lead_name'; END IF;
  IF v_res ? 'contact_id'   THEN RAISE EXCEPTION 'J7 FAILED: portal leaks contact_id'; END IF;
  RAISE NOTICE 'OK  J7  customer sees the quote (total + items) with no internal fields';

  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF v_status <> 'viewed' THEN RAISE EXCEPTION 'J7b FAILED: opening the link did not mark it viewed (got %)', v_status; END IF;
  RAISE NOTICE 'OK  J7b opening the link recorded "viewed"';

  ---------------------------------------------- J8 the customer accepts (anon)
  v_ok := public.respond_to_quote(v_token, true);
  IF NOT COALESCE(v_ok,false) THEN RAISE EXCEPTION 'J8 FAILED: acceptance returned false'; END IF;
  RESET ROLE;

  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF v_status <> 'accepted' THEN RAISE EXCEPTION 'J8 FAILED: quote not accepted in the database (got %)', v_status; END IF;
  SELECT status INTO STRICT v_req_status FROM public.lead_requests WHERE id = v_req;
  IF v_req_status <> 'accepted' THEN RAISE EXCEPTION 'J8 FAILED: request not advanced to accepted (got %)', v_req_status; END IF;
  RAISE NOTICE 'OK  J8  acceptance persisted: quote accepted AND request accepted';

  ------------------------------- J8b the business is actually told (portal copy)
  SELECT count(*) INTO v_notes FROM public.notifications
   WHERE business_id = v_biz AND entity_id = v_quote;
  IF v_notes < 1 THEN
    RAISE EXCEPTION 'J8b FAILED: acceptance created no notification, but the portal tells the customer the business "has been notified"';
  END IF;
  RAISE NOTICE 'OK  J8b acceptance notified the business (% row(s))', v_notes;

  ------------------------------- J8c the audit trail records the whole chain
  SELECT count(*) INTO v_act FROM public.demand_activity WHERE lead_id = v_lead;
  IF v_act < 3 THEN RAISE EXCEPTION 'J8c FAILED: demand_activity trail too short (%)', v_act; END IF;
  RAISE NOTICE 'OK  J8c demand_activity records % events across the journey', v_act;

  ------------------------------- J8d the decision itself is in the trail
  -- J8c counts events from earlier hops, so it would still pass if the
  -- acceptance itself were never recorded. This asserts the specific row.
  SELECT count(*) INTO v_cnt FROM public.demand_activity
   WHERE entity_id = v_quote AND action = 'quote.accepted' AND actor_staff_id IS NULL;
  IF v_cnt <> 1 THEN
    RAISE EXCEPTION 'J8d FAILED: the customer decision is not in the append-only trail (% rows)', v_cnt;
  END IF;
  RAISE NOTICE 'OK  J8d the acceptance is in demand_activity with a NULL actor (customer, not staff)';

  ------------------------------- J9 a quote can only be answered once
  SET LOCAL ROLE anon;
  v_ok := public.respond_to_quote(v_token, false);
  IF COALESCE(v_ok,true) THEN RAISE EXCEPTION 'J9 FAILED: a second response was accepted'; END IF;
  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF v_status <> 'accepted' THEN RAISE EXCEPTION 'J9 FAILED: a refused second response changed the status to %', v_status; END IF;
  RAISE NOTICE 'OK  J9  a quote cannot be re-answered (status stays accepted)';

  ------------------------------- J10 another tenant cannot reach this quote
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_uid)::text, true);
  SET LOCAL ROLE authenticated;
  BEGIN
    SELECT count(*) INTO v_cnt FROM public.quotes WHERE id = v_quote;
    IF v_cnt <> 0 THEN RAISE EXCEPTION 'J10 FAILED: another tenant read this quote'; END IF;
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  v_raised := false;
  BEGIN
    PERFORM public.transition_demand('quote', v_quote, 'rejected', NULL);
  EXCEPTION WHEN OTHERS THEN
    v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J10b FAILED: another tenant transitioned this quote'; END IF;
  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF v_status <> 'accepted' THEN RAISE EXCEPTION 'J10b FAILED: status changed by another tenant'; END IF;
  RAISE NOTICE 'OK  J10 another tenant can neither read nor transition the quote';

  ------------------------------- J11 a definer path respects the tenant too
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_uid)::text, true);
  SET LOCAL ROLE authenticated;
  v_raised := false;
  BEGIN
    PERFORM public.create_quote(v_lead, 'Hostile quote', '[{"name":"x","quantity":1,"unit_price":1}]'::jsonb);
  EXCEPTION WHEN OTHERS THEN
    v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J11 FAILED: another tenant created a quote on this lead'; END IF;
  RESET ROLE;
  SELECT count(*) INTO v_cnt FROM public.quotes WHERE lead_id = v_lead AND title = 'Hostile quote';
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'J11 FAILED: hostile quote persisted'; END IF;
  RAISE NOTICE 'OK  J11 create_quote refuses another tenant''s lead (persisted-row check)';

  ------------------------------- J12 an expired quote cannot be accepted
  RESET ROLE;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_owner)::text, true);
  SET LOCAL ROLE authenticated;
  v_quote_b := public.create_quote(
    p_lead_id => v_lead, p_title => 'Expired quote',
    p_items => '[{"name":"Old","quantity":1,"unit_price":1000}]'::jsonb,
    p_valid_until => NOW() - interval '1 day');
  PERFORM public.transition_demand('quote', v_quote_b, 'sent', NULL);
  SELECT access_token INTO STRICT v_token_b FROM public.quotes WHERE id = v_quote_b;
  RESET ROLE;

  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_ok := public.respond_to_quote(v_token_b, true);
  IF COALESCE(v_ok,true) THEN RAISE EXCEPTION 'J12 FAILED: an expired quote was accepted'; END IF;
  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote_b;
  IF v_status = 'accepted' THEN RAISE EXCEPTION 'J12 FAILED: expired quote persisted as accepted'; END IF;
  RAISE NOTICE 'OK  J12 an expired quote cannot be accepted (status %)', v_status;

  ------------------------------- J13 the token is the only key: a wrong one fails
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_res := public.get_quote_by_token(repeat('0', 48));
  IF v_res IS NOT NULL THEN RAISE EXCEPTION 'J13 FAILED: a bogus token returned a quote'; END IF;
  v_res := public.get_quote_by_token('short');
  IF v_res IS NOT NULL THEN RAISE EXCEPTION 'J13 FAILED: a short token returned a quote'; END IF;
  RAISE NOTICE 'OK  J13 bogus/short tokens reveal nothing';

  ------------------------------- J14 the public form can actually record a lead
  -- An anonymous visitor is the first caller in this journey. anon holds no
  -- INSERT on leads, so this must go through submit_public_lead.
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);

  v_public_lead := public.submit_public_lead(
    v_biz, 'Walk-in Wendy', run || '-walkin@example.test', '08000000000',
    'Wendy Ltd', 'Please quote for 2 units', 'service', 'website');
  IF v_public_lead IS NULL THEN RAISE EXCEPTION 'J14 FAILED: public intake returned no lead'; END IF;
  RESET ROLE;

  SELECT status, assigned_to, contacted_at, converted_at INTO STRICT v_status, v_chk, v_ts1, v_ts2
    FROM public.leads WHERE id = v_public_lead AND business_id = v_biz;
  IF v_status <> 'new' THEN RAISE EXCEPTION 'J14 FAILED: public lead status is %', v_status; END IF;
  IF v_chk IS NOT NULL THEN RAISE EXCEPTION 'J14 FAILED: public lead arrived pre-assigned'; END IF;
  IF v_ts1 IS NOT NULL OR v_ts2 IS NOT NULL THEN
    RAISE EXCEPTION 'J14 FAILED: public lead arrived with lifecycle timestamps set';
  END IF;
  RAISE NOTICE 'OK  J14 an anonymous visitor''s submission is recorded as a fresh, unassigned lead';

  ------------------------------- J14b repeat submits do not stack duplicates
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_again := public.submit_public_lead(
    v_biz, 'Walk-in Wendy', run || '-walkin@example.test', NULL, NULL, NULL, NULL, 'website');
  RESET ROLE;
  IF v_again IS DISTINCT FROM v_public_lead THEN
    RAISE EXCEPTION 'J14b FAILED: a repeat submit created a second lead';
  END IF;
  SELECT count(*) INTO v_cnt FROM public.leads
   WHERE business_id = v_biz AND lower(email) = lower(run || '-walkin@example.test');
  IF v_cnt <> 1 THEN RAISE EXCEPTION 'J14b FAILED: % duplicate leads', v_cnt; END IF;
  RAISE NOTICE 'OK  J14b a repeat submit returns the same lead (no duplicate in the pipeline)';

  ------------------------------- J14c identity does not gate a public form
  -- A visitor who happens to be signed in to ANOTHER business is still a
  -- visitor. The tenant-guard injector used to refuse them (42501), which made
  -- the form work only for people with no account.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_b_uid)::text, true);
  SET LOCAL ROLE authenticated;
  v_public_lead := NULL;
  BEGIN
    v_public_lead := public.submit_public_lead(
      v_biz, 'Signed-in Sam', run || '-signedin@example.test', NULL, NULL, NULL, NULL, 'website');
  EXCEPTION WHEN OTHERS THEN
    RAISE EXCEPTION 'J14c FAILED: a signed-in visitor from another business was refused (% %)', SQLSTATE, SQLERRM;
  END;
  RESET ROLE;
  IF v_public_lead IS NULL THEN
    RAISE EXCEPTION 'J14c FAILED: a signed-in visitor from another business could not submit';
  END IF;
  SELECT business_id, status INTO STRICT v_chk, v_status FROM public.leads WHERE id = v_public_lead;
  IF v_chk <> v_biz THEN RAISE EXCEPTION 'J14c FAILED: the lead landed in the wrong business'; END IF;
  IF v_status <> 'new' THEN RAISE EXCEPTION 'J14c FAILED: the lead arrived as %', v_status; END IF;
  RAISE NOTICE 'OK  J14c a signed-in visitor from another business can submit';

  ------------------------------- J15 the intake path refuses bad input
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_raised := false;
  BEGIN
    PERFORM public.submit_public_lead(v_biz, 'No Email', 'not-an-email');
  EXCEPTION WHEN OTHERS THEN v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J15 FAILED: an invalid email was accepted'; END IF;

  v_raised := false;
  BEGIN
    PERFORM public.submit_public_lead('00000000-0000-0000-0000-000000000000', 'Ghost', 'g@example.test');
  EXCEPTION WHEN OTHERS THEN v_raised := true;
  END;
  IF NOT v_raised THEN RAISE EXCEPTION 'J15b FAILED: intake accepted an unknown business'; END IF;
  RESET ROLE;
  SELECT count(*) INTO v_cnt FROM public.leads WHERE lower(email) IN ('not-an-email', 'g@example.test');
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'J15 FAILED: invalid submissions persisted'; END IF;
  RAISE NOTICE 'OK  J15 intake refuses a malformed email and an unknown business';

  ------------------------------- J16 the public path still cannot set lifecycle
  SET LOCAL ROLE anon;
  PERFORM set_config('request.jwt.claims', '', true);
  v_raised := false;
  BEGIN
    INSERT INTO public.leads(business_id, full_name, email, status, converted_at)
    VALUES (v_biz, 'Direct Writer', 'direct@example.test', 'converted', NOW());
  EXCEPTION WHEN OTHERS THEN v_raised := true;
  END;
  RESET ROLE;
  IF NOT v_raised THEN RAISE EXCEPTION 'J16 FAILED: anon wrote directly to leads'; END IF;
  SELECT count(*) INTO v_cnt FROM public.leads WHERE email = 'direct@example.test';
  IF v_cnt <> 0 THEN RAISE EXCEPTION 'J16 FAILED: direct anon write persisted'; END IF;
  RAISE NOTICE 'OK  J16 a visitor still cannot set status/timestamps by writing the table';

  ------------------------- J17 a member cannot invent a customer decision
  -- The operator may record a decision taken by phone, but a DRAFT quote has
  -- not been sent, so "accepted" would be a record of something that never
  -- happened. Measured on the pre-fix chain: this returned true.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_sales_uid)::text, true);
  SET LOCAL ROLE authenticated;
  INSERT INTO public.leads(business_id,full_name,email,status,source)
    VALUES (v_biz,'Draft Dana', run||'-draft@example.test','new','referral')
    RETURNING id INTO v_draft_lead;
  v_draft_req := public.create_lead_request(v_draft_lead,'product','Draft request','d',NULL,1,NULL,NULL,'normal','[]'::jsonb);
  v_draft := public.create_quote(v_draft_lead,'Draft quote','[{"name":"W","quantity":1,"unit_price":1000}]'::jsonb,v_draft_req,NULL,0,NULL,NULL);

  v_ok  := public.transition_demand('quote', v_draft, 'accepted', NULL);   -- validated signature
  v_ok3 := public.transition_demand(v_draft, 'quote', 'accepted');         -- legacy signature
  RESET ROLE;

  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_draft;
  IF COALESCE(v_ok,true) THEN
    RAISE EXCEPTION 'J17 FAILED: a draft quote was marked accepted by a member';
  END IF;
  IF COALESCE(v_ok3,true) THEN
    RAISE EXCEPTION 'J17b FAILED: the legacy overload bypassed the state machine';
  END IF;
  IF v_status <> 'draft' THEN
    RAISE EXCEPTION 'J17c FAILED: a refused transition still changed the row (status %)', v_status;
  END IF;
  RAISE NOTICE 'OK  J17 a member cannot mark an unsent quote accepted, through either overload';

  ---------------------- J17d an acceptance cannot be walked backwards
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_sales_uid)::text, true);
  SET LOCAL ROLE authenticated;
  v_ok := public.transition_demand('quote', v_quote, 'sent', NULL);
  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_quote;
  IF COALESCE(v_ok,true) THEN
    RAISE EXCEPTION 'J17d FAILED: an accepted quote was moved back to sent';
  END IF;
  IF v_status <> 'accepted' THEN
    RAISE EXCEPTION 'J17d FAILED: the accepted quote is now %', v_status;
  END IF;
  RAISE NOTICE 'OK  J17d an accepted quote cannot be walked back to sent';

  ---------------------- J17e the map is not a blanket refusal
  -- A state machine that refuses everything would pass J17 and fail the
  -- product. The legitimate operator move must still work.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_sales_uid)::text, true);
  SET LOCAL ROLE authenticated;
  v_ok := public.transition_demand('quote', v_draft, 'sent', NULL);
  RESET ROLE;
  SELECT status INTO STRICT v_status FROM public.quotes WHERE id = v_draft;
  IF NOT COALESCE(v_ok,false) THEN
    RAISE EXCEPTION 'J17e FAILED: the legitimate draft -> sent was refused';
  END IF;
  IF v_status <> 'sent' THEN
    RAISE EXCEPTION 'J17e FAILED: draft -> sent returned true but the row is %', v_status;
  END IF;
  RAISE NOTICE 'OK  J17e the legitimate draft -> sent still works';

  RAISE NOTICE '';
  RAISE NOTICE 'Lead -> Request -> Quote -> public acceptance: ALL JOURNEY ASSERTIONS PASSED';
END
$suite$;

RESET ROLE;
\q
