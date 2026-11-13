-- Multi-business invite and member-kind authorization regression.
-- The actor's authority must be resolved inside the explicitly requested or
-- target business, never from an arbitrary first staff row.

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
  VALUES ('e6000000-0000-6000-8000-000000000001', 'Invite Scope Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e6000000-0000-6000-8000-000000000002', 'Invite Scope A', 'e6000000-0000-6000-8000-000000000001'),
    ('e6000000-0000-6000-8000-000000000003', 'Invite Scope B', 'e6000000-0000-6000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e6000000-0000-6000-8000-000000000004', 'invite-actor@probe.test'),
    ('e6000000-0000-6000-8000-000000000005', 'invite-target@probe.test'),
    ('e6000000-0000-6000-8000-000000000006', 'invite-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active)
  VALUES
    -- The actor is ordinary staff in A but admin in B. Insert A first to expose
    -- the old arbitrary LIMIT 1 actor lookup.
    ('e6000000-0000-6000-8000-000000000007', 'e6000000-0000-6000-8000-000000000002',
     'e6000000-0000-6000-8000-000000000004', 'Actor A', 'Actor A', 'actor.a@probe.test', 'staff', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000008', 'e6000000-0000-6000-8000-000000000003',
     'e6000000-0000-6000-8000-000000000004', 'Actor B', 'Actor B', 'actor.b@probe.test', 'admin', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000009', 'e6000000-0000-6000-8000-000000000003',
     'e6000000-0000-6000-8000-000000000005', 'Target B', 'Target B', 'target.b@probe.test', 'staff', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000010', 'e6000000-0000-6000-8000-000000000002',
     'e6000000-0000-6000-8000-000000000006', 'Foreign A', 'Foreign A', 'foreign.a@probe.test', 'staff', 'staff', true, true)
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

DO $contract$
DECLARE
  v_invite text;
  v_member_kind text;
BEGIN
  SELECT pg_get_functiondef('public.create_invite(text,text,text,uuid,integer)'::regprocedure)
    INTO v_invite;
  SELECT pg_get_functiondef('public.set_member_kind(uuid,text)'::regprocedure)
    INTO v_member_kind;

  IF position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_invite)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_invite)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invite actor lookup is not target-business scoped';
  END IF;
  IF position('S.BUSINESS_ID = V_TARGET_BUSINESS_ID' IN upper(v_member_kind)) = 0
     OR position('V_ACTOR_COUNT <> 1' IN upper(v_member_kind)) = 0
     OR position('FROM PUBLIC.BUSINESSES B' IN upper(v_member_kind)) = 0
     OR position('FOR UPDATE' IN upper(v_member_kind)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: set_member_kind actor lookup or per-business serialization is missing';
  END IF;
END
$contract$;

-- Positive: the admin membership in B governs both operations, even though
-- the same identity has only staff permissions in A.
DO $positive$
DECLARE
  v_invite record;
  v_kind text;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  SELECT * INTO v_invite
  FROM public.create_invite(
    'new-member-b@probe.test',
    'staff',
    'staff',
    'e6000000-0000-6000-8000-000000000003',
    7
  );

  IF v_invite.p_token IS NULL OR v_invite.p_business_name <> 'Invite Scope B'
     OR v_invite.p_seat_available IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: invite did not use the requested business B';
  END IF;

  IF public.set_member_kind(
    'e6000000-0000-6000-8000-000000000009',
    'consultant'
  ) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: authorized admin could not update member kind in business B';
  END IF;

  SELECT member_kind INTO v_kind FROM public.staff
  WHERE id = 'e6000000-0000-6000-8000-000000000009';
  IF v_kind IS DISTINCT FROM 'consultant' THEN
    RAISE EXCEPTION 'TEST FAIL: member kind did not persist in business B';
  END IF;
END
$positive$;

-- No implicit workspace choice when the actor belongs to multiple businesses.
DO $no_implicit_business$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.create_invite('ambiguous@probe.test', 'staff', 'staff', NULL, 7);
    RAISE EXCEPTION 'TEST FAIL: multi-business invite without business_id was accepted';
  EXCEPTION
    WHEN SQLSTATE '22023' THEN
      RAISE NOTICE 'PASS: multi-business invite requires explicit business_id';
  END;
END
$no_implicit_business$;

-- Negative: an A-only user cannot invite or change member kind in B.
DO $cross_business$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000006', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.create_invite(
      'foreign-invite@probe.test', 'staff', 'staff',
      'e6000000-0000-6000-8000-000000000003', 7
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly invited into business B';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: foreign business invite is denied';
  END;

  BEGIN
    PERFORM public.set_member_kind(
      'e6000000-0000-6000-8000-000000000009',
      'vendor'
    );
    RAISE EXCEPTION 'TEST FAIL: foreign user unexpectedly changed business B member kind';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: foreign business member-kind change is denied';
  END;
END
$cross_business$;

-- Negative: an admin cannot grant owner member-kind authority.
DO $role_escalation$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.set_member_kind(
      'e6000000-0000-6000-8000-000000000009',
      'owner'
    );
    RAISE EXCEPTION 'TEST FAIL: admin unexpectedly granted owner member kind';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      RAISE NOTICE 'PASS: admin cannot grant owner member kind';
  END;
END
$role_escalation$;

ROLLBACK;
