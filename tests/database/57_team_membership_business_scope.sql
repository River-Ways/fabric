-- Browser roles may read assignments under RLS, but cannot bypass the
-- tenant validation by writing assignment rows directly.
DO $privileges$
BEGIN
  IF NOT has_table_privilege('authenticated', 'public.staff_assignments', 'SELECT') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated users lost assignment read access';
  END IF;
  IF has_table_privilege('authenticated', 'public.staff_assignments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.staff_assignments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.staff_assignments', 'DELETE')
     OR has_table_privilege('anon', 'public.staff_assignments', 'INSERT')
     OR has_table_privilege('anon', 'public.staff_assignments', 'UPDATE')
     OR has_table_privilege('anon', 'public.staff_assignments', 'DELETE') THEN
    RAISE EXCEPTION 'TEST FAIL: browser roles can directly mutate tenant assignments';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.replace_team_members(uuid,uuid[])', 'EXECUTE')
     OR has_function_privilege('anon', 'public.replace_team_members(uuid,uuid[])', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: team membership RPC execute grants are incorrect';
  END IF;

END
$privileges$;

DO $contract$
DECLARE
  v_definition text := pg_get_functiondef('public.replace_team_members(uuid,uuid[])'::regprocedure);
BEGIN
  IF position('COALESCE(t.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: team membership RPC excludes legacy nullable-active teams';
  END IF;
  IF position('ORDER BY COALESCE(sa.is_active, true) DESC, sa.created_at DESC' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: team membership RPC does not prioritize active assignment history';
  END IF;
  IF length(v_definition) - length(replace(v_definition, 'COALESCE(sa.is_active, true)', '')) < 2 * length('COALESCE(sa.is_active, true)') THEN
    RAISE EXCEPTION 'TEST FAIL: team membership RPC does not reconcile and count legacy nullable-active assignments';
  END IF;
END
$contract$;

-- Team membership is maintained through staff_assignments and is
-- strictly scoped to the team's business.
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
  VALUES ('e6000000-0000-6000-8000-000000000001', 'Team Membership Test Org')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.organizations (id, name)
  VALUES ('e6000000-0000-6000-8000-000000000016', 'Unrelated Organization')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('e6000000-0000-6000-8000-000000000002', 'Team Membership A', 'e6000000-0000-6000-8000-000000000001'),
    ('e6000000-0000-6000-8000-000000000003', 'Team Membership B', 'e6000000-0000-6000-8000-000000000001'),
    ('e6000000-0000-6000-8000-000000000017', 'Unrelated Business', 'e6000000-0000-6000-8000-000000000016')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('e6000000-0000-6000-8000-000000000004', 'team-owner@probe.test'),
    ('e6000000-0000-6000-8000-000000000005', 'team-member-one@probe.test'),
    ('e6000000-0000-6000-8000-000000000006', 'team-member-two@probe.test'),
    ('e6000000-0000-6000-8000-000000000007', 'team-foreign-member@probe.test'),
    ('e6000000-0000-6000-8000-000000000008', 'team-ordinary-member@probe.test'),
    ('e6000000-0000-6000-8000-000000000015', 'team-group-admin@probe.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organization_memberships (organization_id, user_id, role, is_active)
  VALUES ('e6000000-0000-6000-8000-000000000001', 'e6000000-0000-6000-8000-000000000015', 'group_admin', true)
  ON CONFLICT (organization_id, user_id) DO UPDATE
    SET role = EXCLUDED.role, is_active = true;

  INSERT INTO public.staff (
    id, business_id, user_id, name, full_name, email, role, member_kind, active, is_active
  ) VALUES
    ('e6000000-0000-6000-8000-000000000009', 'e6000000-0000-6000-8000-000000000002', 'e6000000-0000-6000-8000-000000000004', 'Owner', 'Owner', 'owner@probe.test', 'owner', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000010', 'e6000000-0000-6000-8000-000000000002', 'e6000000-0000-6000-8000-000000000005', 'Member One', 'Member One', 'one@probe.test', 'staff', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000011', 'e6000000-0000-6000-8000-000000000002', 'e6000000-0000-6000-8000-000000000006', 'Member Two', 'Member Two', 'two@probe.test', 'staff', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000012', 'e6000000-0000-6000-8000-000000000003', 'e6000000-0000-6000-8000-000000000007', 'Foreign Member', 'Foreign Member', 'foreign@probe.test', 'staff', 'staff', true, true),
    ('e6000000-0000-6000-8000-000000000013', 'e6000000-0000-6000-8000-000000000002', 'e6000000-0000-6000-8000-000000000008', 'Ordinary Member', 'Ordinary Member', 'ordinary@probe.test', 'staff', 'staff', true, true)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.teams (id, business_id, name, is_active)
  VALUES ('e6000000-0000-6000-8000-000000000014', 'e6000000-0000-6000-8000-000000000002', 'Scoped Team', true)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.teams (id, business_id, name, is_active)
  VALUES ('e6000000-0000-6000-8000-000000000018', 'e6000000-0000-6000-8000-000000000017', 'Unrelated Team', true)
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.departments (id, business_id, name)
  VALUES ('e6000000-0000-6000-8000-000000000019', 'e6000000-0000-6000-8000-000000000002', 'Existing Department')
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.events (
    id, business_id, title, event_type, start_time, end_time, organizer_id, attendees
  ) VALUES
    ('e6000000-0000-6000-8000-000000000023', 'e6000000-0000-6000-8000-000000000002',
     'Subsidiary Calendar Event', 'meeting', now(), now() + interval '1 hour',
     'e6000000-0000-6000-8000-000000000009', '[]'::jsonb),
    ('e6000000-0000-6000-8000-000000000024', 'e6000000-0000-6000-8000-000000000017',
     'Unrelated Calendar Event', 'event', now(), now() + interval '1 hour', NULL, '[]'::jsonb)
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.event_participants (id, event_id, staff_id, email, name)
  VALUES ('e6000000-0000-6000-8000-000000000025',
          'e6000000-0000-6000-8000-000000000023',
          'e6000000-0000-6000-8000-000000000010',
          'one@probe.test', 'Member One')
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

-- Parent-link immutability is tested as the database owner so the trigger, not
-- an unrelated UPDATE RLS denial, is the assertion under test.
DO $reparenting$
BEGIN
  BEGIN
    UPDATE public.event_participants
    SET event_id = 'e6000000-0000-6000-8000-000000000024'
    WHERE id = 'e6000000-0000-6000-8000-000000000025';
    RAISE EXCEPTION 'TEST FAIL: event participant was moved to another business event';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: event participant parent is immutable';
  END;
END
$reparenting$;

DO $behavior$
DECLARE
  v_count integer;
  v_active boolean;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  v_count := public.replace_team_members(
    'e6000000-0000-6000-8000-000000000014',
    ARRAY[
      'e6000000-0000-6000-8000-000000000010'::uuid,
      'e6000000-0000-6000-8000-000000000011'::uuid,
      'e6000000-0000-6000-8000-000000000010'::uuid,
      NULL::uuid
    ]
  );
  IF v_count <> 2 THEN
    RAISE EXCEPTION 'TEST FAIL: expected two active team members, got %', v_count;
  END IF;

  PERFORM public.replace_team_members(
    'e6000000-0000-6000-8000-000000000014',
    ARRAY['e6000000-0000-6000-8000-000000000010'::uuid, NULL::uuid]
  );

  SELECT is_active INTO v_active
  FROM public.staff_assignments
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002'
    AND team_id = 'e6000000-0000-6000-8000-000000000014'
    AND staff_id = 'e6000000-0000-6000-8000-000000000011'
  ORDER BY created_at DESC
  LIMIT 1;

  IF v_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: removed team member remains active';
  END IF;
END
$behavior$;

-- Organization-level group administrators can manage teams in subsidiaries
-- they can access, even when they have no direct staff row in that subsidiary.
DO $group_admin$
DECLARE
  v_count integer;
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000015', 'role', 'authenticated')::text,
    false
  );

  v_count := public.replace_team_members(
    'e6000000-0000-6000-8000-000000000014',
    ARRAY['e6000000-0000-6000-8000-000000000010'::uuid]
  );
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin could not manage subsidiary team membership';
  END IF;
END
$group_admin$;

-- Exercise the direct table reads and group-only management policies as an
-- authenticated group admin with no staff row in the subsidiary.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  json_build_object('sub', 'e6000000-0000-6000-8000-000000000015', 'role', 'authenticated')::text,
  true
);

DO $group_admin_rls$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count FROM public.teams
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read subsidiary teams';
  END IF;

  SELECT count(*) INTO v_count FROM public.departments
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read subsidiary departments';
  END IF;

  SELECT count(*) INTO v_count FROM public.staff
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002';
  IF v_count < 4 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read the subsidiary staff directory projection';
  END IF;

  SELECT count(*) INTO v_count FROM public.staff_assignments
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002'
    AND team_id = 'e6000000-0000-6000-8000-000000000014'
    AND COALESCE(is_active, true);
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read subsidiary team assignments';
  END IF;

  INSERT INTO public.departments (id, business_id, name)
  VALUES ('e6000000-0000-6000-8000-000000000020', 'e6000000-0000-6000-8000-000000000002', 'Group Admin Department');

  INSERT INTO public.teams (id, business_id, name, is_active)
  VALUES ('e6000000-0000-6000-8000-000000000021', 'e6000000-0000-6000-8000-000000000002', 'Group Admin Team', true);

  UPDATE public.teams SET name = 'Group Admin Team Updated'
  WHERE id = 'e6000000-0000-6000-8000-000000000021';

  SELECT count(*) INTO v_count FROM public.teams
  WHERE business_id = 'e6000000-0000-6000-8000-000000000017';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin can read an unrelated business';
  END IF;

  BEGIN
    INSERT INTO public.teams (id, business_id, name, is_active)
    VALUES ('e6000000-0000-6000-8000-000000000022', 'e6000000-0000-6000-8000-000000000017', 'Unauthorized Team', true);
    RAISE EXCEPTION 'TEST FAIL: group admin wrote to an unrelated business';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: group admin cannot write to an unrelated business';
  END;

  BEGIN
    PERFORM date_of_birth FROM public.staff
    WHERE id = 'e6000000-0000-6000-8000-000000000010';
    RAISE EXCEPTION 'TEST FAIL: group admin read a private HR field';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: group admin cannot read private HR fields';
  END;

  SELECT count(*) INTO v_count FROM public.events
  WHERE business_id = 'e6000000-0000-6000-8000-000000000002';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read subsidiary calendar events';
  END IF;

  UPDATE public.events
  SET title = 'Group Admin Updated Calendar Event'
  WHERE id = 'e6000000-0000-6000-8000-000000000023';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot update subsidiary calendar event';
  END IF;

  SELECT count(*) INTO v_count FROM public.event_participants
  WHERE event_id = 'e6000000-0000-6000-8000-000000000023';
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin cannot read subsidiary event participants';
  END IF;

  INSERT INTO public.event_participants (event_id, staff_id, email, name)
  VALUES ('e6000000-0000-6000-8000-000000000023',
          'e6000000-0000-6000-8000-000000000011',
          'two@probe.test', 'Member Two');

  SELECT count(*) INTO v_count FROM public.events
  WHERE business_id = 'e6000000-0000-6000-8000-000000000017';
  IF v_count <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: group admin can read an unrelated calendar event';
  END IF;

  BEGIN
    INSERT INTO public.event_participants (event_id, staff_id, email, name)
    VALUES ('e6000000-0000-6000-8000-000000000023',
            'e6000000-0000-6000-8000-000000000012',
            'foreign@probe.test', 'Foreign Member');
    RAISE EXCEPTION 'TEST FAIL: group admin attached foreign-business staff to a subsidiary event';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: foreign-business event participant rejected';
  END;

  BEGIN
    INSERT INTO public.events (business_id, title, event_type, start_time, organizer_id)
    VALUES ('e6000000-0000-6000-8000-000000000002',
            'Group Admin Event Without Host', 'event', now(), NULL);
    RAISE EXCEPTION 'TEST FAIL: group admin created an event without a local staff host';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: calendar event creation still requires local staff identity';
  END;

  BEGIN
    UPDATE public.teams
    SET business_id = 'e6000000-0000-6000-8000-000000000003'
    WHERE id = 'e6000000-0000-6000-8000-000000000014';
    RAISE EXCEPTION 'TEST FAIL: team was reparented to another subsidiary';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: team business ownership is immutable';
  END;

  BEGIN
    UPDATE public.events
    SET business_id = 'e6000000-0000-6000-8000-000000000003'
    WHERE id = 'e6000000-0000-6000-8000-000000000023';
    RAISE EXCEPTION 'TEST FAIL: calendar event was reparented to another subsidiary';
  EXCEPTION WHEN check_violation THEN
    RAISE NOTICE 'PASS: calendar event business ownership is immutable';
  END;

END
$group_admin_rls$;
RESET ROLE;

-- Negative control: foreign-business people and non-admin callers are denied.
DO $negative$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.replace_team_members(
      'e6000000-0000-6000-8000-000000000014',
      ARRAY['e6000000-0000-6000-8000-000000000010'::uuid,
            'e6000000-0000-6000-8000-000000000012'::uuid]
    );
    RAISE EXCEPTION 'TEST FAIL: cross-business staff was accepted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: cross-business staff selection is denied';
  END;

  -- Inactive staff cannot be re-added even by a business owner.
  UPDATE public.staff
     SET active = false, is_active = false
   WHERE id = 'e6000000-0000-6000-8000-000000000011';

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000004', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.replace_team_members(
      'e6000000-0000-6000-8000-000000000014',
      ARRAY['e6000000-0000-6000-8000-000000000010'::uuid,
            'e6000000-0000-6000-8000-000000000011'::uuid]
    );
    RAISE EXCEPTION 'TEST FAIL: inactive staff was accepted';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: inactive staff cannot be assigned';
  END;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', 'e6000000-0000-6000-8000-000000000008', 'role', 'authenticated')::text,
    false
  );

  BEGIN
    PERFORM public.replace_team_members(
      'e6000000-0000-6000-8000-000000000014',
      '{}'::uuid[]
    );
    RAISE EXCEPTION 'TEST FAIL: ordinary member changed team membership';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'PASS: ordinary member cannot manage team membership';
  END;
END
$negative$;

ROLLBACK;
