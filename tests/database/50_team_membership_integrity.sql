-- Team membership uses staff_assignments as its canonical join model.
-- Verify tenant-safe relationships, business-scoped visibility and lifecycle.
BEGIN;

INSERT INTO auth.users (id, email) VALUES
  ('51000000-0000-0000-0000-000000000001', 'team-owner-a@test.invalid'),
  ('51000000-0000-0000-0000-000000000002', 'team-owner-b@test.invalid')
ON CONFLICT (id) DO NOTHING;

DO $disable_business_triggers$
DECLARE
  trigger_row RECORD;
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
END;
$disable_business_triggers$;

INSERT INTO public.organizations (id, name) VALUES
  ('52000000-0000-0000-0000-000000000001', 'Team Org A'),
  ('52000000-0000-0000-0000-000000000002', 'Team Org B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.businesses (id, name, organization_id) VALUES
  ('53000000-0000-0000-0000-000000000001', 'Team Business A', '52000000-0000-0000-0000-000000000001'),
  ('53000000-0000-0000-0000-000000000002', 'Team Business B', '52000000-0000-0000-0000-000000000002')
ON CONFLICT (id) DO NOTHING;

DO $enable_business_triggers$
DECLARE
  trigger_row RECORD;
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
    EXECUTE format('ALTER TABLE public.businesses ENABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;
END;
$enable_business_triggers$;

INSERT INTO public.staff
  (id, business_id, user_id, name, email, role, member_kind)
VALUES
  ('54000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '51000000-0000-0000-0000-000000000001', 'Team Owner A', 'team-owner-a@test.invalid', 'owner', 'owner'),
  ('54000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', '51000000-0000-0000-0000-000000000002', 'Team Owner B', 'team-owner-b@test.invalid', 'owner', 'owner')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.departments (id, business_id, name)
VALUES
  ('55000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', 'Team Dept A'),
  ('55000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', 'Team Dept B')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.teams (id, business_id, department_id, name)
VALUES
  ('56000000-0000-0000-0000-000000000001', '53000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', 'Team A'),
  ('56000000-0000-0000-0000-000000000002', '53000000-0000-0000-0000-000000000002', '55000000-0000-0000-0000-000000000002', 'Team B')
ON CONFLICT (id) DO NOTHING;

-- Seed tenant B's assignment as the database owner. Tenant A must not see it.
INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
VALUES
  ('54000000-0000-0000-0000-000000000002', '55000000-0000-0000-0000-000000000002', '56000000-0000-0000-0000-000000000002', 'member', true)
ON CONFLICT DO NOTHING;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims',
  json_build_object('sub','51000000-0000-0000-0000-000000000001','role','authenticated')::text,false);

-- Same-tenant membership is writable by the business administrator.
INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
VALUES
  ('54000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', '56000000-0000-0000-0000-000000000001', 'member', true)
ON CONFLICT DO NOTHING;

DO $assert_a$
DECLARE
  v_count INTEGER;
  v_denied BOOLEAN := FALSE;
  v_archive jsonb;
BEGIN
  SELECT count(*) INTO v_count
  FROM public.staff_assignments
  WHERE is_active = TRUE;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: tenant A should see only its own active team assignment; got %', v_count;
  END IF;

  BEGIN
    INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
    VALUES (
      '54000000-0000-0000-0000-000000000001',
      '55000000-0000-0000-0000-000000000002',
      '56000000-0000-0000-0000-000000000002',
      'member', true
    );
  EXCEPTION WHEN check_violation THEN
    v_denied := TRUE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: tenant A staff was assigned to tenant B team';
  END IF;

  UPDATE public.staff_assignments
  SET is_active = FALSE, end_date = CURRENT_DATE
  WHERE staff_id = '54000000-0000-0000-0000-000000000001'
    AND team_id = '56000000-0000-0000-0000-000000000001'
    AND is_active = TRUE;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: team membership could not be removed';
  END IF;

  -- The archive RPC must reject another tenant and preserve atomicity.
  v_denied := FALSE;
  BEGIN
    PERFORM public.archive_org_structure('team', '56000000-0000-0000-0000-000000000002');
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := TRUE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: admin archived a team in another business';
  END IF;

  INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
  VALUES ('54000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', '56000000-0000-0000-0000-000000000001', 'member', true);

  v_archive := public.archive_org_structure('team', '56000000-0000-0000-0000-000000000001');
  IF COALESCE((v_archive->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: authorized team archive did not return success';
  END IF;
  SELECT count(*) INTO v_count FROM public.staff_assignments
  WHERE team_id = '56000000-0000-0000-0000-000000000001' AND is_active = true;
  IF v_count <> 0 THEN RAISE EXCEPTION 'TEST FAIL: team archive left active assignments'; END IF;
  SELECT count(*) INTO v_count
  FROM public.staff_assignments
  WHERE team_id = '56000000-0000-0000-0000-000000000001'
    AND is_active = false
    AND end_date IS NOT NULL
    AND ended_at IS NOT NULL
    AND updated_at IS NOT NULL;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: team archive did not preserve both assignment end dates and update timestamp';
  END IF;
  IF (SELECT is_active FROM public.teams WHERE id = '56000000-0000-0000-0000-000000000001') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: team was not archived';
  END IF;

  -- Archived teams must reject new active assignments at the database boundary.
  v_denied := FALSE;
  BEGIN
    INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
    VALUES ('54000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', '56000000-0000-0000-0000-000000000001', 'member', true);
  EXCEPTION WHEN check_violation THEN
    v_denied := TRUE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: active assignment was accepted for an archived team';
  END IF;

  v_archive := public.archive_org_structure('department', '55000000-0000-0000-0000-000000000001');
  IF COALESCE((v_archive->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: authorized department archive did not return success';
  END IF;
  IF (SELECT is_active FROM public.departments WHERE id = '55000000-0000-0000-0000-000000000001') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: department was not archived';
  END IF;

  -- A direct department assignment must also fail after department archive.
  v_denied := FALSE;
  BEGIN
    INSERT INTO public.staff_assignments (staff_id, department_id, role_in_dept, is_active)
    VALUES ('54000000-0000-0000-0000-000000000001', '55000000-0000-0000-0000-000000000001', 'member', true);
  EXCEPTION WHEN check_violation THEN
    v_denied := TRUE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: active assignment was accepted for an archived department';
  END IF;
END;
$assert_a$;

RESET ROLE;
-- Trigger integrity must hold even for trusted/server-side writers that bypass RLS.
DO $cross_tenant$
DECLARE
  v_denied BOOLEAN := FALSE;
BEGIN
  BEGIN
    INSERT INTO public.staff_assignments (staff_id, department_id, team_id, role_in_dept, is_active)
    VALUES (
      '54000000-0000-0000-0000-000000000002',
      '55000000-0000-0000-0000-000000000001',
      '56000000-0000-0000-0000-000000000001',
      'member', true
    );
  EXCEPTION WHEN check_violation THEN
    v_denied := TRUE;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'TEST FAIL: cross-tenant staff/team assignment passed the integrity trigger';
  END IF;
END;
$cross_tenant$;

ROLLBACK;
