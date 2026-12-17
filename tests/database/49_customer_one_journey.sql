-- Customer One journey — executed, not inspected.
--
-- Drives the real backend path a first customer takes, against whatever schema
-- is present: business creation, owner membership, module gating, invitation,
-- invited-user acceptance, role boundaries, tenant isolation, a first business
-- record, and the transactional-email ledger.
--
-- Every fixture uses a fresh uuid and is removed at the end, so the suite is
-- re-runnable and safe to execute inside a rolled-back transaction.

\set ON_ERROR_STOP on

DO $journey$
DECLARE
  v_owner_user  uuid := gen_random_uuid();
  v_invitee_usr uuid := gen_random_uuid();
  v_stranger    uuid := gen_random_uuid();
  v_biz         uuid;
  v_biz2        uuid := gen_random_uuid();
  v_org2        uuid := gen_random_uuid();
  v_owner_staff uuid;
  v_invitee     uuid;
  v_token       text;
  v_deal        uuid;
  v_count       int;
  v_flag        boolean;
  v_json        jsonb;
BEGIN
  -- ---------- 1. signup -> workspace creation (real RPC) ----------
  INSERT INTO auth.users (id, email) VALUES (v_owner_user, 'c1-owner@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);

  PERFORM public.create_business_and_owner(
    'Customer One Ltd', 'professional_services', 'First Owner', 'Founder');

  SELECT s.business_id, s.id INTO v_biz, v_owner_staff
    FROM public.staff s WHERE s.user_id = v_owner_user;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'FAIL: create_business_and_owner created no membership';
  END IF;
  RAISE NOTICE 'PASS: signup creates a workspace and an owner membership';

  -- ---------- 2. business profile captured ----------
  SELECT count(*) INTO v_count FROM public.businesses
   WHERE id = v_biz AND name = 'Customer One Ltd' AND industry = 'professional_services';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: business profile not stored';
  END IF;
  SELECT count(*) INTO v_count FROM public.staff
   WHERE id = v_owner_staff AND role = 'owner' AND job_title = 'Founder'
     AND member_kind = 'owner';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: owner staff row is not owner/founder/member_kind=owner';
  END IF;
  RAISE NOTICE 'PASS: profile and owner identity are stored correctly';

  -- ---------- 3. module gate honours the readiness flag ----------
  SELECT (public.can_access_module(v_biz, 'crm') ->> 'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL: crm is not accessible to a new business';
  END IF;

  -- A module deliberately marked ready=false must not be reachable. Before the
  -- fix can_access_module hardcoded ready=true, so this returned true.
  INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name)
  VALUES ('zz_journey_probe', 0, 'Journey probe') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_status (module_key, ready) VALUES ('zz_journey_probe', false)
  ON CONFLICT (module_key) DO UPDATE SET ready = false;

  SELECT (public.can_access_module(v_biz, 'zz_journey_probe') ->> 'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: a module marked ready=false is still accessible';
  END IF;
  SELECT (public.can_access_module(v_biz, 'zz_journey_probe') ->> 'configured')::boolean INTO v_flag;
  IF v_flag IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL: the gate does not report that the module is configured';
  END IF;
  DELETE FROM public.module_status WHERE module_key = 'zz_journey_probe';
  DELETE FROM public.module_plan_tiers WHERE module_key = 'zz_journey_probe';
  RAISE NOTICE 'PASS: module gate allows a ready module and denies one marked not-ready';

  -- ---------- 4. invitation created and queued ----------
  v_token := public.create_invite('c1-invitee@example.com', 'staff', 'staff', v_biz, 7);
  IF v_token IS NULL THEN
    RAISE EXCEPTION 'FAIL: create_invite returned no token';
  END IF;
  SELECT count(*) INTO v_count FROM public.invites
   WHERE business_id = v_biz AND email = 'c1-invitee@example.com' AND NOT used;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation row missing';
  END IF;
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'c1-invitee@example.com' AND status = 'queued';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation email was not queued (found %)', v_count;
  END IF;
  RAISE NOTICE 'PASS: invitation created and its email queued';

  -- ---------- 5. invited user joins the right workspace with the right role ----------
  INSERT INTO auth.users (id, email) VALUES (v_invitee_usr, 'c1-invitee@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_invitee_usr::text, 'role', 'authenticated')::text, true);
  PERFORM public.accept_invite(v_token, 'Invited Person');

  SELECT s.id INTO v_invitee FROM public.staff s WHERE s.user_id = v_invitee_usr;
  IF v_invitee IS NULL THEN
    RAISE EXCEPTION 'FAIL: accept_invite created no staff row';
  END IF;
  SELECT count(*) INTO v_count FROM public.staff
   WHERE id = v_invitee AND business_id = v_biz AND role = 'staff';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invited user is not staff in the inviting business';
  END IF;
  SELECT count(*) INTO v_count FROM public.invites
   WHERE business_id = v_biz AND email = 'c1-invitee@example.com' AND used;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: invitation was not marked used (token reuse possible)';
  END IF;
  RAISE NOTICE 'PASS: invited user joins the correct workspace, role, and the token is consumed';

  -- ---------- 6. role boundary: a plain staff member cannot reclassify members ----------
  BEGIN
    PERFORM public.set_member_kind(v_owner_staff, 'staff');
    RAISE EXCEPTION 'FAIL: a staff member reclassified the owner';
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'PASS: a plain staff member cannot reclassify members';
  END;

  -- ---------- 7. tenant isolation: another workspace is invisible ----------
  INSERT INTO public.organizations (id, name) VALUES (v_org2, 'Other Org');
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_biz2, 'Other Ltd', v_org2);
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_stranger::text, 'role', 'authenticated')::text, true);
  SELECT count(*) INTO v_count FROM public.businesses WHERE id = v_biz;
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'FAIL: an outsider can read another business row';
  END IF;
  RAISE NOTICE 'PASS: an outsider cannot read another workspace';

  -- ---------- 8. first meaningful business activity ----------
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_owner_user::text, 'role', 'authenticated')::text, true);
  INSERT INTO public.deals (business_id, title, stage, value)
  VALUES (v_biz, 'First deal', 'lead', 150000)
  RETURNING id INTO v_deal;
  IF v_deal IS NULL THEN
    RAISE EXCEPTION 'FAIL: the first deal was not created';
  END IF;
  RAISE NOTICE 'PASS: the owner can create the first business record';

  -- ---------- 9. email ledger is observable for the journey ----------
  SELECT count(*) INTO v_count FROM public.email_events
   WHERE business_id = v_biz AND recipient = 'c1-owner@example.com' AND template = 'welcome';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: no welcome email recorded for the founding owner';
  END IF;
  RAISE NOTICE 'PASS: the welcome email is recorded in the ledger';

  -- ---------- teardown ----------
  DELETE FROM public.email_events WHERE business_id = v_biz;
  DELETE FROM public.deals WHERE business_id = v_biz;
  DELETE FROM public.invites WHERE business_id = v_biz;
  DELETE FROM public.staff WHERE business_id IN (v_biz, v_biz2);
  DELETE FROM public.businesses WHERE id IN (v_biz, v_biz2);
  DELETE FROM public.organizations WHERE id = v_org2;
  DELETE FROM auth.users WHERE id IN (v_owner_user, v_invitee_usr, v_stranger);

  RAISE NOTICE 'CUSTOMER ONE JOURNEY: ALL STAGES PASSED';
END;
$journey$;
