-- RED TEAM REGRESSION — reporting-structure writer tenant boundary
--
-- set_reporting_manager is SECURITY DEFINER and derives the business from
-- p_staff_id rather than taking a p_business_id parameter. The existing tenant
-- closure (zz_rpc_tenant_guards_closure) only covers functions with a
-- p_business_id parameter, so this one was uncovered and any caller could
-- write a reporting line into another tenant.
--
-- This suite asserts the boundary behaviourally, not by inspecting the source:
-- it builds two tenants, becomes a member of the first, and attempts the write
-- against the second. It then asserts the legitimate path still works, so the
-- guard cannot pass by simply rejecting everything.

DO $suite$
DECLARE
  v_a_business UUID := '11111111-1111-1111-1111-111111111111';
  v_b_business UUID := '22222222-2222-2222-2222-222222222222';
  v_a_org      UUID := '33333333-3333-3333-3333-333333333333';
  v_b_org      UUID := '44444444-4444-4444-4444-444444444444';
  v_a_user     UUID := 'aaaaaaaa-0000-0000-0000-00000000000a';
  v_b_user     UUID := 'bbbbbbbb-0000-0000-0000-00000000000b';
  v_a_staff    UUID := 'aaaa0000-0000-0000-0000-0000000000a1';
  v_b_staff    UUID := 'bbbb0000-0000-0000-0000-0000000000b1';
  v_rows       INT;
  v_blocked    BOOLEAN;
BEGIN
  -- ---------------------------------------------------------------- anon
  IF has_function_privilege('anon', 'public.set_reporting_manager(uuid,uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: anon can execute set_reporting_manager';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.set_reporting_manager(uuid,uuid,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost set_reporting_manager';
  END IF;

  -- ------------------------------------------------------------- fixtures
  DELETE FROM public.reporting_structure WHERE staff_id IN (v_a_staff, v_b_staff);
  DELETE FROM public.staff WHERE id IN (v_a_staff, v_b_staff);
  DELETE FROM public.businesses WHERE id IN (v_a_business, v_b_business);
  DELETE FROM auth.users WHERE id IN (v_a_user, v_b_user);
  DELETE FROM public.organizations WHERE id IN (v_a_org, v_b_org);

  INSERT INTO public.organizations (id, name) VALUES (v_a_org, 'Guard Org A'), (v_b_org, 'Guard Org B');
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_a_business, 'Guard Tenant A', v_a_org), (v_b_business, 'Guard Tenant B', v_b_org);
  INSERT INTO auth.users (id, email)
    VALUES (v_a_user, 'guard-a@test.invalid'), (v_b_user, 'guard-b@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
    VALUES (v_a_staff, v_a_business, v_a_user, 'guard-a@test.invalid', 'Guard A Owner', 'owner', true),
           (v_b_staff, v_b_business, v_b_user, 'guard-b@test.invalid', 'Guard B Staff', 'staff', true);

  -- ------------------------------------- the exploit, as a tenant-A owner
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  PERFORM set_config('request.jwt.claim.sub', v_a_user::text, false);
  SET LOCAL ROLE authenticated;

  v_blocked := FALSE;
  BEGIN
    PERFORM public.set_reporting_manager(v_b_staff, NULL, 'pwned', NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;

  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: tenant-A owner wrote a reporting line into tenant B';
  END IF;

  SELECT count(*) INTO v_rows FROM public.reporting_structure WHERE staff_id = v_b_staff;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL: % row(s) leaked into tenant B reporting_structure', v_rows;
  END IF;

  -- ------------------------------------ cross-tenant manager must be refused
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  PERFORM set_config('request.jwt.claim.sub', v_a_user::text, false);
  SET LOCAL ROLE authenticated;
  v_blocked := FALSE;
  BEGIN
    PERFORM public.set_reporting_manager(v_a_staff, v_b_staff, 'X', NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  RESET ROLE;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: reporting line accepted a manager from another tenant';
  END IF;

  -- ------------------------------------- unknown staff must be refused
  v_blocked := FALSE;
  BEGIN
    PERFORM public.set_reporting_manager('99999999-9999-9999-9999-999999999999', NULL, 'X', NULL);
  EXCEPTION WHEN OTHERS THEN
    v_blocked := TRUE;
  END;
  IF NOT v_blocked THEN
    RAISE EXCEPTION 'FAIL: unknown staff id was accepted';
  END IF;

  -- --------------------------- legitimate write in the caller''s own tenant
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_a_user)::text, false);
  PERFORM set_config('request.jwt.claim.sub', v_a_user::text, false);
  SET LOCAL ROLE authenticated;
  PERFORM public.set_reporting_manager(v_a_staff, NULL, 'CEO', 'Exec');
  RESET ROLE;

  SELECT count(*) INTO v_rows FROM public.reporting_structure WHERE staff_id = v_a_staff;
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL: legitimate write in own tenant did not persist (% rows)', v_rows;
  END IF;

  -- Keep the fixtures alive for the separate server-side transaction below.
  PERFORM set_config('test.reporting_staff_a', v_a_staff::text, false);
  PERFORM set_config('test.reporting_staff_b', v_b_staff::text, false);
  RAISE NOTICE 'REPORTING STRUCTURE TENANT GUARD BROWSER SUITE PASS';
END
$suite$;

-- Server-side callers (triggers, cron and service role) have no JWT claims.
-- Run this in a fresh transaction after explicitly resetting session GUCs.
RESET ROLE;
RESET request.jwt.claims;
RESET request.jwt.claim.sub;
SELECT public.set_reporting_manager(
  'aaaa0000-0000-0000-0000-0000000000a1'::uuid, NULL, 'CEO (server)', 'Exec'
);

DO $verify_server$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.reporting_structure
    WHERE staff_id = 'aaaa0000-0000-0000-0000-0000000000a1'::uuid
      AND position_title = 'CEO (server)'
  ) THEN
    RAISE EXCEPTION 'FAIL: server-side caller was blocked (triggers/cron would break)';
  END IF;
END
$verify_server$;

-- ------------------------------------------------------------- teardown
DELETE FROM public.reporting_structure
WHERE staff_id IN (
  'aaaa0000-0000-0000-0000-0000000000a1'::uuid,
  'bbbb0000-0000-0000-0000-0000000000b1'::uuid
);
DELETE FROM public.staff
WHERE id IN (
  'aaaa0000-0000-0000-0000-0000000000a1'::uuid,
  'bbbb0000-0000-0000-0000-0000000000b1'::uuid
);
DELETE FROM public.businesses
WHERE id IN (
  '11111111-1111-1111-1111-111111111111'::uuid,
  '22222222-2222-2222-2222-222222222222'::uuid
);
DELETE FROM auth.users
WHERE id IN (
  'aaaaaaaa-0000-0000-0000-00000000000a'::uuid,
  'bbbbbbbb-0000-0000-0000-00000000000b'::uuid
);
DELETE FROM public.organizations
WHERE id IN (
  '33333333-3333-3333-3333-333333333333'::uuid,
  '44444444-4444-4444-4444-444444444444'::uuid
);

DO $finish$
BEGIN
  RAISE NOTICE 'REPORTING STRUCTURE TENANT GUARD SUITE PASS';
END
$finish$;
