-- CL-53 regression: my_context() and get_org_chart() must tolerate a chain in
-- which reporting_structure / department_members are absent.
--
-- The live defect this locks (measured 2026-10-16): production has those two
-- tables absent (partially-applied migrations) while both functions ARE
-- deployed and read them unguarded. Postgres resolves a table reference at
-- execution time, so each function raised
--
--     ERROR: relation "reporting_structure" does not exist
--
-- instead of returning data. Both consumers swallow the error
-- (src/lib/personalExperience.ts returns null; Organogram.tsx ignores it), so
-- the failure was invisible: the personal context strip and the organogram
-- simply rendered empty.
--
-- NEGATIVE CONTROL is built in (section 4): it reinstalls the pre-fix
-- definition and asserts it raises. If that section passes, this suite would
-- have caught the original defect; if it ever stops raising, the suite has
-- stopped testing anything.
--
-- Self-isolating: creates its own org/business/user and drops the two tables it
-- needs absent. Because it drops tables, run it against a disposable database
-- (the CI db:* jobs do).
--
-- Usage: psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/30_org_context_absent_table_tolerance.sql

\set ON_ERROR_STOP on

DO $$
DECLARE
  v_org   uuid := 'c1c1c1c1-c1c1-c1c1-c1c1-c1c1c1c1c1c1';
  v_biz   uuid := 'c2c2c2c2-c2c2-c2c2-c2c2-c2c2c2c2c2c2';
  v_user  uuid := 'c3c3c3c3-c3c3-c3c3-c3c3-c3c3c3c3c3c3';
  v_staff uuid := 'c4c4c4c4-c4c4-c4c4-c4c4-c4c4c4c4c4c4';
  v_ctx   jsonb;
  v_rows  int;
  v_raised boolean;
BEGIN
  -- ---------------------------------------------------------------- section 0
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'CL53 test org')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_biz, 'CL53 test business', v_org)
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email) VALUES (v_user, 'cl53@example.test')
    ON CONFLICT (id) DO NOTHING;
  INSERT INTO public.staff (id, user_id, business_id, name, email, role, active)
    VALUES (v_staff, v_user, v_biz, 'CL53 Owner', 'cl53@example.test', 'owner', true)
    ON CONFLICT (id) DO NOTHING;

  PERFORM set_config('request.jwt.claims',
                     json_build_object('sub', v_user)::text, false);

  -- ---------------------------------------------------------------- section 1
  -- Simulate the live condition: the two tables are absent.
  DROP TABLE IF EXISTS public.reporting_structure CASCADE;
  DROP TABLE IF EXISTS public.department_members CASCADE;
  IF to_regclass('public.reporting_structure') IS NOT NULL THEN
    RAISE EXCEPTION 'FIXTURE: reporting_structure should be absent';
  END IF;
  RAISE NOTICE 'section 1: reporting_structure + department_members are absent';

  -- ---------------------------------------------------------------- section 2
  -- The fix: both functions return instead of raising.
  v_ctx := public.my_context();
  IF v_ctx IS NULL THEN
    RAISE EXCEPTION 'FAIL my_context: returned NULL with tables absent';
  END IF;
  IF v_ctx -> 'identity' ->> 'staff_id' IS DISTINCT FROM v_staff::text THEN
    RAISE EXCEPTION 'FAIL my_context: identity.staff_id wrong (%)',
      v_ctx -> 'identity' ->> 'staff_id';
  END IF;
  IF (v_ctx -> 'responsibilities' -> 'reports_to') IS NULL
     OR (v_ctx -> 'responsibilities' -> 'direct_reports') IS NULL
     OR (v_ctx -> 'responsibilities' -> 'department_memberships') IS NULL THEN
    RAISE EXCEPTION 'FAIL my_context: responsibilities keys missing when tables absent';
  END IF;
  IF jsonb_typeof(v_ctx -> 'responsibilities' -> 'reports_to') <> 'array' THEN
    RAISE EXCEPTION 'FAIL my_context: reports_to should be an empty array, got %',
      jsonb_typeof(v_ctx -> 'responsibilities' -> 'reports_to');
  END IF;
  -- Non-org blocks must still be assembled.
  IF v_ctx -> 'membership' ->> 'business_id' IS DISTINCT FROM v_biz::text THEN
    RAISE EXCEPTION 'FAIL my_context: membership.business_id wrong (%)',
      v_ctx -> 'membership' ->> 'business_id';
  END IF;
  RAISE NOTICE 'PASS section 2a: my_context returns a complete object with both tables absent';

  SELECT count(*) INTO v_rows FROM public.get_org_chart();
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL get_org_chart: expected 0 rows, got %', v_rows;
  END IF;
  RAISE NOTICE 'PASS section 2b: get_org_chart returns 0 rows with reporting_structure absent';

  -- The tenant-scoped overload has the SAME defect and is also deployed. Its
  -- generator-produced body joined a non-existent reporting_channels.staff_id
  -- column and the phantom reporting_assignments table, so it raised
  -- `column rc.staff_id does not exist` on first call by a member. No caller
  -- passes an argument today, so it is latent rather than user-visible, but it
  -- must not raise.
  SELECT count(*) INTO v_rows
    FROM public.get_org_chart((SELECT business_id FROM public.get_current_staff() LIMIT 1));
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL get_org_chart(uuid): expected 0 rows, got %', v_rows;
  END IF;
  RAISE NOTICE 'PASS section 2c: get_org_chart(uuid) returns 0 rows with reporting_structure absent';

  -- ---------------------------------------------------------------- section 3
  -- Authorization unchanged: a non-member is refused explicitly, so "not a
  -- member" stays distinguishable from "no reporting structure yet".
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', 'c9c9c9c9-c9c9-c9c9-c9c9-c9c9c9c9c9c9')::text, false);
  v_raised := false;
  BEGIN
    PERFORM count(*) FROM public.get_org_chart();
  EXCEPTION WHEN raise_exception THEN
    v_raised := true;
  END;
  IF NOT v_raised THEN
    RAISE EXCEPTION 'FAIL section 3: a non-member was not refused by get_org_chart';
  END IF;
  RAISE NOTICE 'PASS section 3: non-member still refused (authorization preserved)';

  PERFORM set_config('request.jwt.claims',
                     json_build_object('sub', v_user)::text, false);

  -- ---------------------------------------------------------------- section 4
  -- NEGATIVE CONTROL: the pre-fix get_org_chart must still raise.
  v_raised := false;
  BEGIN
    EXECUTE $ddl$
      CREATE OR REPLACE FUNCTION public.get_org_chart()
      RETURNS TABLE(staff_id uuid, full_name text, email text, avatar_url text,
                    position_title text, department text, level integer,
                    manager_id uuid, direct_report_count integer)
      LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $f$
      BEGIN
        IF (SELECT business_id FROM public.get_current_staff() LIMIT 1) IS NULL THEN
          RAISE EXCEPTION 'Unauthorized: not a member of this business';
        END IF;
        RETURN QUERY
        SELECT rs.staff_id, s.full_name, s.email, s.avatar_url, rs.position_title,
               rs.department, rs.level, rs.manager_id,
               (SELECT COUNT(*) FROM reporting_structure x
                 WHERE x.manager_id = rs.staff_id AND x.is_active = TRUE)::INTEGER
        FROM reporting_structure rs
        JOIN staff s ON s.id = rs.staff_id
        WHERE rs.business_id = (SELECT business_id FROM public.get_current_staff() LIMIT 1)
          AND rs.is_active = TRUE;
      END; $f$;
    $ddl$;
    PERFORM count(*) FROM public.get_org_chart();
  EXCEPTION
    WHEN undefined_table THEN
      v_raised := true;
  END;
  IF NOT v_raised THEN
    RAISE EXCEPTION
      'NEGATIVE CONTROL FAILED: the pre-fix get_org_chart did not raise on a '
      'missing reporting_structure -- this suite no longer tests the defect';
  END IF;
  RAISE NOTICE 'PASS section 4: negative control raises (the suite is meaningful)';

  -- ---------------------------------------------------------------- section 5
  -- NEGATIVE CONTROL for the tenant-scoped overload: reinstall the
  -- generator-produced body and confirm it raises on the phantom join. This is
  -- a *different* failure mode from section 4 -- not a missing table but a
  -- non-existent COLUMN (reporting_channels.staff_id) and a table no migration
  -- creates (reporting_assignments).
  v_raised := false;
  BEGIN
    EXECUTE $ddl2$
      CREATE OR REPLACE FUNCTION public.get_org_chart(p_business_id uuid)
      RETURNS TABLE(staff_id uuid, name text, email text, job_title text,
                    department text, role text, avatar_url text, reports_to uuid,
                    level integer)
      LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $f2$
      BEGIN
        RETURN QUERY
        SELECT s.id, s.name, s.email, s.job_title, s.department, s.role,
               s.avatar_url, ra.staff_id, COALESCE(s.level, 0)
        FROM staff s
        LEFT JOIN reporting_channels rc ON rc.staff_id = s.id
        LEFT JOIN reporting_assignments ra
               ON ra.channel_id = rc.channel_id AND ra.is_primary = TRUE
        WHERE s.business_id = p_business_id AND s.is_active = TRUE;
      END; $f2$;
    $ddl2$;
    PERFORM count(*) FROM public.get_org_chart(
      (SELECT business_id FROM public.get_current_staff() LIMIT 1));
  EXCEPTION
    WHEN undefined_column THEN
      v_raised := true;
  END;
  IF NOT v_raised THEN
    RAISE EXCEPTION
      'NEGATIVE CONTROL FAILED: the pre-fix get_org_chart(uuid) did not raise '
      'on the phantom reporting_channels.staff_id / reporting_assignments join '
      '-- this suite no longer tests the defect';
  END IF;
  RAISE NOTICE 'PASS section 5: one-arg negative control raises (the suite is meaningful)';

  RAISE NOTICE '--- CL-53 org-context tolerance: ALL CHECKS PASSED ---';
END $$;
