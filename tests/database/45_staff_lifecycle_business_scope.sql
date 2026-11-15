-- Multi-business staff lifecycle authorization regression.
-- A user may hold different roles in different businesses. The role used for
-- deactivation/reactivation must come from the target's business membership.

BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('e5000000-0000-5000-8000-000000000001', 'Lifecycle Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e5000000-0000-5000-8000-000000000002', 'Lifecycle Scope A', 'e5000000-0000-5000-8000-000000000001'),
    ('e5000000-0000-5000-8000-000000000003', 'Lifecycle Scope B', 'e5000000-0000-5000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e5000000-0000-5000-8000-000000000004', 'lifecycle-actor@probe.test'),
    ('e5000000-0000-5000-8000-000000000005', 'lifecycle-target@probe.test'),
    ('e5000000-0000-5000-8000-000000000006', 'lifecycle-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    -- Insert the lower-privilege membership first to expose the old unscoped LIMIT 1.
    ('e5000000-0000-5000-8000-000000000007', 'e5000000-0000-5000-8000-000000000002',
     'e5000000-0000-5000-8000-000000000004', 'Actor A', 'Actor A', 'actor.a@probe.test', 'staff', 'staff', true, true),
    ('e5000000-0000-5000-8000-000000000008', 'e5000000-0000-5000-8000-000000000003',
     'e5000000-0000-5000-8000-000000000004', 'Actor B', 'Actor B', 'actor.b@probe.test', 'manager', 'staff', true, true),
    ('e5000000-0000-5000-8000-000000000009', 'e5000000-0000-5000-8000-000000000003',
     'e5000000-0000-5000-8000-000000000005', 'Target B', 'Target B', 'target.b@probe.test', 'staff', 'staff', true, true),
    ('e5000000-0000-5000-8000-000000000010', 'e5000000-0000-5000-8000-000000000003',
     'e5000000-0000-5000-8000-000000000006', 'Foreign Target B', 'Foreign Target B', 'foreign.b@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END
$fixture$;

-- Legacy NULL/NULL activity flags are active by the canonical membership
-- contract. Explicit false remains inactive. The accessible-business resolver
-- must agree with get_current_membership() rather than hiding the workspace.
DO $nullable_flags$
DECLARE
  v_membership_active boolean;
  v_accessible_count integer;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5000000-0000-5000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  UPDATE public.staff
     SET active = NULL, is_active = NULL
   WHERE id = 'e5000000-0000-5000-8000-000000000007';

  SELECT is_active INTO v_membership_active
  FROM public.get_current_membership()
  WHERE business_id = 'e5000000-0000-5000-8000-000000000002';
  IF v_membership_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: legacy NULL/NULL staff flags were not treated as active by get_current_membership';
  END IF;

  SELECT count(*) INTO v_accessible_count
  FROM public.get_current_accessible_businesses()
  WHERE business_id = 'e5000000-0000-5000-8000-000000000002'
    AND access_reason = 'direct_membership';
  IF v_accessible_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: accessible-business resolver hid a legacy NULL/NULL direct membership';
  END IF;

  UPDATE public.staff
     SET active = false, is_active = false
   WHERE id = 'e5000000-0000-5000-8000-000000000007';

  SELECT count(*) INTO v_accessible_count
  FROM public.get_current_accessible_businesses()
  WHERE business_id = 'e5000000-0000-5000-8000-000000000002'
    AND access_reason = 'direct_membership';
  IF v_accessible_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: explicitly deactivated staff remained in accessible-business results';
  END IF;

  UPDATE public.staff
     SET active = true, is_active = true
   WHERE id = 'e5000000-0000-5000-8000-000000000007';
END
$nullable_flags$;

-- Structural assertions: neither RPC may authorize from an arbitrary staff row.
DO $contract$
DECLARE
  v_deactivate text;
  v_reactivate text;
BEGIN
  SELECT pg_get_functiondef('public.deactivate_staff(uuid,text)'::regprocedure) INTO v_deactivate;
  SELECT pg_get_functiondef('public.reactivate_staff(uuid)'::regprocedure) INTO v_reactivate;

  IF position('BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_deactivate)) = 0
     OR position('BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_reactivate)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: staff lifecycle actor lookup is not target-business scoped';
  END IF;
  IF position('V_ACTOR_COUNT <> 1' IN upper(v_deactivate)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_reactivate)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: duplicate active actor memberships are not rejected';
  END IF;
END
$contract$;

-- Behavior: manager in B can deactivate/reactivate B's staff despite being
-- ordinary staff in A; the A role must not determine B's authority.
DO $behavior$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5000000-0000-5000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  PERFORM public.deactivate_staff('e5000000-0000-5000-8000-000000000009', 'multi-business scope test');
  SELECT active, is_active INTO v_active, v_is_active
  FROM public.staff WHERE id = 'e5000000-0000-5000-8000-000000000009';
  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: target business staff was not deactivated consistently';
  END IF;

  PERFORM public.reactivate_staff('e5000000-0000-5000-8000-000000000009');
  SELECT active, is_active INTO v_active, v_is_active
  FROM public.staff WHERE id = 'e5000000-0000-5000-8000-000000000009';
  IF v_active IS DISTINCT FROM true OR v_is_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: target business staff was not reactivated consistently';
  END IF;
END
$behavior$;

-- Negative control: a member of A cannot deactivate a staff row in B.
DO $negative$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e5000000-0000-5000-8000-000000000006', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.deactivate_staff('e5000000-0000-5000-8000-000000000009', 'cross-business negative control');
    RAISE EXCEPTION 'TEST FAIL: non-member unexpectedly deactivated a foreign business staff row';
  EXCEPTION
    WHEN SQLSTATE 'P0002' THEN
      RAISE NOTICE 'PASS: cross-business staff lifecycle action is concealed and denied';
  END;
END
$negative$;

ROLLBACK;
