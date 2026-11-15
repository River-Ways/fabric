-- Invitation authorization regression: active membership, target-business scope,
-- role escalation, normalization, and bounded expiry must remain enforced.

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
  VALUES ('e6000000-0000-6000-8000-000000000001', 'Invite Security Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e6000000-0000-6000-8000-000000000002', 'Invite Business A', 'e6000000-0000-6000-8000-000000000001'),
    ('e6000000-0000-6000-8000-000000000003', 'Invite Business B', 'e6000000-0000-6000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e6000000-0000-6000-8000-000000000004', 'invite-manager@probe.test'),
    ('e6000000-0000-6000-8000-000000000005', 'invite-inactive@probe.test'),
    ('e6000000-0000-6000-8000-000000000008', 'invite-admin@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
  ) VALUES
    ('e6000000-0000-6000-8000-000000000006',
     'e6000000-0000-6000-8000-000000000002',
     'e6000000-0000-6000-8000-000000000004',
     'Invite Manager', 'Invite Manager', 'invite-manager@probe.test', 'manager', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000007',
     'e6000000-0000-6000-8000-000000000002',
     'e6000000-0000-6000-8000-000000000005',
     'Inactive Manager', 'Inactive Manager', 'invite-inactive@probe.test', 'manager', 'staff', false, false),
    ('e6000000-0000-6000-8000-000000000009',
     'e6000000-0000-6000-8000-000000000003',
     'e6000000-0000-6000-8000-000000000008',
     'Invite Admin', 'Invite Admin', 'invite-admin@probe.test', 'admin', 'staff', true, true)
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
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_invite(text,text,text,uuid,integer)'::regprocedure
  ) INTO v_definition;

  IF position('COALESCE(s.is_active, s.active, true)' IN v_definition) = 0
     OR position('lower(btrim(p_role))' IN v_definition) = 0
     OR position('lower(btrim(p_member_kind))' IN v_definition) = 0
     OR position('LEAST(GREATEST(COALESCE(p_expires_days, 7), 1), 30)' IN v_definition) = 0
     OR position('Managers cannot grant elevated administrative roles.' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: final create_invite definition lost a hardened authorization invariant';
  END IF;

  IF NOT has_function_privilege('authenticated',
      'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE')
     OR has_function_privilege('anon',
      'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: create_invite execute privileges are not authenticated-only';
  END IF;
END
$contract$;

DO $behavior$
DECLARE
  v_token text;
BEGIN
  -- Manager cannot escalate another user to admin.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    SELECT p_token INTO v_token
    FROM public.create_invite('escalation-admin@probe.test', 'admin', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7);
    RAISE EXCEPTION 'TEST FAIL: manager unexpectedly invited an admin';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: manager cannot invite admin';
  END;

  BEGIN
    SELECT p_token INTO v_token
    FROM public.create_invite('escalation-manager@probe.test', 'manager', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7);
    RAISE EXCEPTION 'TEST FAIL: manager unexpectedly invited another manager';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: manager cannot invite manager';
  END;

  BEGIN
    SELECT p_token INTO v_token
    FROM public.create_invite('cross-business@probe.test', 'staff', 'staff',
      'e6000000-0000-6000-8000-000000000003', 7);
    RAISE EXCEPTION 'TEST FAIL: manager unexpectedly invited into another business';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: cross-business invitation denied';
  END;

  -- Valid invite path normalizes inputs and clamps expiry to one day.
  SELECT p_token INTO v_token
  FROM public.create_invite(
    '  INVITE-NORMALIZED@PROBE.TEST  ', ' STAFF ', ' CONSULTANT ',
    'e6000000-0000-6000-8000-000000000002', 0
  );

  IF v_token IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.invites
    WHERE token = v_token
      AND email = 'invite-normalized@probe.test'
      AND role = 'staff'
      AND member_kind = 'consultant'
      AND expires_at BETWEEN now() + interval '23 hours' AND now() + interval '25 hours'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: invite normalization or minimum expiry clamp failed';
  END IF;

  -- NULL expiry input defaults to seven days; values above the ceiling clamp to 30.
  SELECT p_token INTO v_token
  FROM public.create_invite(
    'invite-default-expiry@probe.test', 'staff', 'staff',
    'e6000000-0000-6000-8000-000000000002', NULL
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.invites
    WHERE token = v_token
      AND expires_at BETWEEN now() + interval '6 days 23 hours' AND now() + interval '7 days 1 hour'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: NULL invite expiry did not default to seven days';
  END IF;

  SELECT p_token INTO v_token
  FROM public.create_invite(
    'invite-max-expiry@probe.test', 'staff', 'staff',
    'e6000000-0000-6000-8000-000000000002', 99
  );
  IF NOT EXISTS (
    SELECT 1 FROM public.invites
    WHERE token = v_token
      AND expires_at BETWEEN now() + interval '29 days 23 hours' AND now() + interval '30 days 1 hour'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: invite expiry did not clamp to 30 days';
  END IF;

  BEGIN
    PERFORM * FROM public.create_invite(
      'invite-duplicate@probe.test', 'staff', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7
    );
    PERFORM * FROM public.create_invite(
      'invite-duplicate@probe.test', 'staff', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7
    );
    RAISE EXCEPTION 'TEST FAIL: duplicate pending invitation unexpectedly succeeded';
  EXCEPTION WHEN SQLSTATE '23505' THEN
    RAISE NOTICE 'PASS: duplicate pending invitation denied';
  END;

  BEGIN
    PERFORM * FROM public.create_invite(
      'invite-invalid-role@probe.test', 'superadmin', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7
    );
    RAISE EXCEPTION 'TEST FAIL: invalid invite role unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    RAISE NOTICE 'PASS: invalid invite role denied';
  END;

  BEGIN
    PERFORM * FROM public.create_invite(
      'invite-invalid-kind@probe.test', 'staff', 'unknown-kind',
      'e6000000-0000-6000-8000-000000000002', 7
    );
    RAISE EXCEPTION 'TEST FAIL: invalid invite member kind unexpectedly accepted';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    RAISE NOTICE 'PASS: invalid invite member kind denied';
  END;

  -- An admin in a different business may not create an owner invitation.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000008', 'role', 'authenticated')::text,
    false
  );
  BEGIN
    PERFORM * FROM public.create_invite(
      'invite-owner@probe.test', 'owner', 'staff',
      'e6000000-0000-6000-8000-000000000003', 7
    );
    RAISE EXCEPTION 'TEST FAIL: admin unexpectedly created an owner invitation';
  EXCEPTION WHEN SQLSTATE '23514' THEN
    RAISE NOTICE 'PASS: owner role cannot be invited';
  END;

  -- Inactive members cannot invite even when their stored role is manager.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000005', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    SELECT p_token INTO v_token
    FROM public.create_invite('inactive-invite@probe.test', 'staff', 'staff',
      'e6000000-0000-6000-8000-000000000002', 7);
    RAISE EXCEPTION 'TEST FAIL: inactive member unexpectedly created an invite';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: inactive member cannot invite';
  END;
END
$behavior$;

ROLLBACK;
