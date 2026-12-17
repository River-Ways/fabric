-- Customer One journey, step 5: authentication and session boundary.
--
-- Covers the parts of the auth journey that are verifiable at the data layer:
-- absence of session, an unknown subject, session persistence, deactivated
-- staff losing access, and the impossibility of reaching another workspace by
-- manipulating ids or claims.
--
-- NOT covered here (blocked on transactional email): signup verification,
-- password recovery, logout side effects. Those are recorded as blocked.

\set ON_ERROR_STOP on

DO $suite$
DECLARE
  v_org   UUID := '0e680000-0000-4000-8000-000000000001';
  v_biz   UUID := '0e680000-0000-4000-8000-000000000002';
  v_biz2  UUID := '0e680000-0000-4000-8000-000000000003';
  v_user  UUID := '0e680000-0000-4000-8000-000000000004';
  v_staff UUID := '0e680000-0000-4000-8000-000000000005';
  v_ghost UUID := '0e680000-0000-4000-8000-000000000006';
  v_admin UUID := '0e680000-0000-4000-8000-000000000007';
  v_adm_s UUID := '0e680000-0000-4000-8000-000000000008';
  v_contact UUID;
  v_n     INT;
  v_bid   UUID;
BEGIN
  -- ---------- self-isolating teardown ----------
  DELETE FROM public.channel_members WHERE staff_id IN (SELECT id FROM public.staff WHERE business_id IN (v_biz, v_biz2));
  DELETE FROM public.contacts WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.staff    WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id IN (v_user, v_admin);

  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Step5 Org');
  INSERT INTO auth.users (id, email) VALUES
    (v_user, 'step5@example.test'), (v_admin, 'step5-admin@example.test');
  INSERT INTO public.businesses (id, name, organization_id) VALUES
    (v_biz, 'Step5 Ltd', v_org), (v_biz2, 'Step5 Other Ltd', v_org);
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, active) VALUES
    (v_staff, v_biz, v_user,  'Step5 Owner', 'step5@example.test',       'owner', true),
    (v_adm_s, v_biz, v_admin, 'Step5 Admin', 'step5-admin@example.test', 'admin', true);

  EXECUTE 'SET LOCAL ROLE authenticated';

  -- ---------- A: a valid session resolves exactly one business ----------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);
  SELECT business_id INTO v_bid FROM public.get_current_staff();
  IF v_bid IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'A FAIL: valid session resolved % not %', v_bid, v_biz;
  END IF;

  INSERT INTO public.contacts (business_id, name) VALUES (v_biz, 'Step5 Contact')
  RETURNING id INTO v_contact;

  -- ---------- B: session persistence -- same subject, second resolution ----------
  PERFORM set_config('request.jwt.claims', '', false);
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE id = v_contact;
  IF v_n <> 1 THEN
    RAISE EXCEPTION 'B FAIL: data not visible after re-establishing the session';
  END IF;

  -- ---------- C: NO session -- nothing is visible ----------
  PERFORM set_config('request.jwt.claims', '', false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE id = v_contact;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'C FAIL: % contact row(s) visible with no session', v_n;
  END IF;
  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'C FAIL: get_current_staff() resolved % row(s) with no session', v_n;
  END IF;

  -- ---------- D: unknown subject (deleted/expired account) -- nothing ----------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_ghost::text)::text, false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE id = v_contact;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'D FAIL: % row(s) visible to an unknown subject', v_n;
  END IF;
  SELECT count(*) INTO v_n FROM public.get_current_staff();
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'D FAIL: unknown subject resolved a staff row';
  END IF;

  -- ---------- E: id manipulation -- the other business is unreachable ----------
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE business_id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E FAIL: % row(s) reachable in a business the caller is not a member of', v_n;
  END IF;
  SELECT count(*) INTO v_n FROM public.businesses WHERE id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'E FAIL: the other business row is readable';
  END IF;

  -- ---------- F: forged claims cannot relocate the session ----------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user::text, 'business_id', v_biz2::text, 'role', 'owner')::text, false);
  SELECT business_id INTO v_bid FROM public.get_current_staff();
  IF v_bid IS DISTINCT FROM v_biz THEN
    RAISE EXCEPTION 'F FAIL: claims moved the session to %', v_bid;
  END IF;
  SELECT count(*) INTO v_n FROM public.contacts WHERE business_id = v_biz2;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'F FAIL: forged business_id claim exposed the other business';
  END IF;

  EXECUTE 'RESET ROLE';

  -- ---------- G: deactivated staff lose access (needs superuser to mutate) ----------
  -- The employee-exited event fires AFTER the row is deactivated and re-checks the
  -- actor's membership, so the victim cannot be their own actor. An admin acts.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_admin::text)::text, false);
  UPDATE public.staff SET active = false WHERE id = v_staff;
  EXECUTE 'SET LOCAL ROLE authenticated';
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text)::text, false);
  SELECT count(*) INTO v_n FROM public.contacts WHERE id = v_contact;
  IF v_n <> 0 THEN
    RAISE EXCEPTION 'G FAIL: deactivated staff still read % contact row(s)', v_n;
  END IF;
  PERFORM set_config('request.jwt.claims', '', false);
  EXECUTE 'RESET ROLE';

  -- Left deactivated: reactivation emits an employee event whose guard requires an
  -- ACTIVE member as the actor, and the deactivated user cannot be their own actor.
  -- The fixture is torn down at the start of the next run, so this is cleanup-free.
  PERFORM set_config('request.jwt.claims', '', false);

  RAISE NOTICE 'PASS: step5 session boundary (7 cases: valid, persist, none, unknown, id, forged, deactivated)';
END
$suite$;
