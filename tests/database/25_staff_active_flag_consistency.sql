-- ============================================
-- Staff active-flag consistency (P0-4 identity lifecycle)
-- ============================================
-- The staff table carries two columns for the same fact: `active` (002) and
-- `is_active` (backfilled by 20261008202000). Authorization helpers and several
-- RLS policies read these flags to decide whether a member still has access.
-- If the two columns disagree, a deactivated member can be read as active.
--
-- This suite proves the invariant holds on every write path and that the
-- membership helpers fail closed. It is non-vacuous: each group is written so
-- that it fails if the closure migration is reverted.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/25_staff_active_flag_consistency.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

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

  INSERT INTO auth.users (id, email) VALUES
    ('66666666-6666-6666-6666-666666666666', 'flags-owner@biz-flags.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ccc00000-0000-0000-0000-000000000001', 'Flags Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('cccccccc-cccc-cccc-cccc-cccccccccccc', 'Flags Business', 'ccc00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  -- INSERT path: `active=false` supplied, `is_active` left at its true default.
  -- The BEFORE INSERT trigger must reconcile them to both false.
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, active)
  VALUES ('cf000000-0000-0000-0000-000000000001', 'cccccccc-cccc-cccc-cccc-cccccccccccc',
          '66666666-6666-6666-6666-666666666666', 'Flags Owner', 'flags-owner@biz-flags.test',
          'owner', 'owner', false)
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
END $fixture$;

-- TEST GROUP 1: an INSERT cannot create a divergent pair.
DO $$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: INSERT left active=% is_active=% (must both be false)',
      v_active, v_is_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 1 PASS: INSERT reconciles a single-flag deactivation';
END $$;

-- TEST GROUP 2: an UPDATE that touches one flag propagates to the other.
DO $$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  UPDATE public.staff SET active = true WHERE id = 'cf000000-0000-0000-0000-000000000001';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM true OR v_is_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: reactivation left active=% is_active=%', v_active, v_is_active;
  END IF;

  UPDATE public.staff SET is_active = false WHERE id = 'cf000000-0000-0000-0000-000000000001';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: deactivation left active=% is_active=%', v_active, v_is_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 2 PASS: UPDATE keeps both flags equal in either direction';
END $$;

-- TEST GROUP 3: a raw write cannot leave the pair divergent, and a deliberate
-- deactivation through either single column is honoured (the security-relevant
-- direction: deactivation must never be silently reverted to active).
DO $$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  -- Incoherent write from an already-deactivated row: the trigger must still
  -- end with the two flags equal, whatever it resolves to.
  UPDATE public.staff SET active = true, is_active = false
    WHERE id = 'cf000000-0000-0000-0000-000000000001';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM v_is_active THEN
    RAISE EXCEPTION 'TEST FAIL: conflicting write left active=% is_active=%', v_active, v_is_active;
  END IF;

  -- Deliberate deactivation via each single column must reach both flags.
  UPDATE public.staff SET active = true, is_active = true
    WHERE id = 'cf000000-0000-0000-0000-000000000001';
  UPDATE public.staff SET active = false WHERE id = 'cf000000-0000-0000-0000-000000000001';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: deactivate-via-active left active=% is_active=%', v_active, v_is_active;
  END IF;

  UPDATE public.staff SET active = true, is_active = true
    WHERE id = 'cf000000-0000-0000-0000-000000000001';
  UPDATE public.staff SET is_active = false WHERE id = 'cf000000-0000-0000-0000-000000000001';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'cf000000-0000-0000-0000-000000000001';
  IF v_active IS DISTINCT FROM false OR v_is_active IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'TEST FAIL: deactivate-via-is_active left active=% is_active=%', v_active, v_is_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 3 PASS: writes stay consistent and deactivation is honoured';
END $$;

-- TEST GROUP 4: both membership helpers fail closed for the deactivated member.
-- get_current_staff() must return no row; get_current_membership() must report
-- is_active=false rather than the fail-open TRUE.
DO $$
DECLARE
  v_staff_rows integer;
  v_member_active boolean;
BEGIN
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','66666666-6666-6666-6666-666666666666','role','authenticated')::text, false);

  SELECT count(*) INTO v_staff_rows FROM public.get_current_staff();
  IF v_staff_rows <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: get_current_staff returned % rows for a deactivated member', v_staff_rows;
  END IF;

  SELECT is_active INTO v_member_active FROM public.get_current_membership();
  IF v_member_active IS NOT false THEN
    RAISE EXCEPTION 'TEST FAIL: get_current_membership reported is_active=% for a deactivated member', v_member_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 4 PASS: both membership helpers fail closed';
END $$;

-- TEST GROUP 4B: metric target writers must also reject a deactivated owner.
-- These RPCs are SECURITY DEFINER, so their own membership check must use the
-- canonical active resolver rather than finding the stale staff row directly.
DO $metric_target_auth$
DECLARE
  v_metric_key text;
BEGIN
  SELECT d.key INTO v_metric_key
  FROM public.metric_definitions d
  ORDER BY d.key
  LIMIT 1;
  IF v_metric_key IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: metric_definitions has no seeded metric';
  END IF;

  BEGIN
    PERFORM public.set_metric_target(
      v_metric_key, 123, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
    );
    RAISE EXCEPTION 'TEST FAIL: deactivated owner changed a metric target';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'TEST GROUP 4B PASS: deactivated owner cannot set a metric target';
  END;

  BEGIN
    PERFORM public.clear_metric_target(
      v_metric_key, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
    );
    RAISE EXCEPTION 'TEST FAIL: deactivated owner cleared a metric target';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'TEST GROUP 4B PASS: deactivated owner cannot clear a metric target';
  END;
END $metric_target_auth$;

-- TEST GROUP 5: positive control -- reactivating restores access through both.
DO $$
DECLARE
  v_staff_rows integer;
  v_member_active boolean;
BEGIN
  UPDATE public.staff SET is_active = true WHERE id = 'cf000000-0000-0000-0000-000000000001';

  PERFORM set_config('request.jwt.claims',
    json_build_object('sub','66666666-6666-6666-6666-666666666666','role','authenticated')::text, false);

  SELECT count(*) INTO v_staff_rows FROM public.get_current_staff();
  IF v_staff_rows <> 1 THEN
    RAISE EXCEPTION 'TEST FAIL: get_current_staff returned % rows for an active member', v_staff_rows;
  END IF;

  SELECT is_active INTO v_member_active FROM public.get_current_membership();
  IF v_member_active IS NOT true THEN
    RAISE EXCEPTION 'TEST FAIL: get_current_membership reported is_active=% for an active member', v_member_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 5 PASS: reactivation restores access through both helpers';
END $$;

-- TEST GROUP 5B: an active owner retains the target-management capability.
DO $metric_target_active$
DECLARE
  v_metric_key text;
  v_result jsonb;
BEGIN
  SELECT d.key INTO v_metric_key
  FROM public.metric_definitions d
  ORDER BY d.key
  LIMIT 1;
  SELECT public.set_metric_target(
    v_metric_key, 123, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
  ) INTO v_result;
  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: active owner could not set a metric target: %', v_result;
  END IF;

  SELECT public.clear_metric_target(
    v_metric_key, 'cccccccc-cccc-cccc-cccc-cccccccccccc'::uuid
  ) INTO v_result;
  IF COALESCE((v_result->>'ok')::boolean, false) IS NOT TRUE THEN
    RAISE EXCEPTION 'TEST FAIL: active owner could not clear a metric target: %', v_result;
  END IF;
  RAISE NOTICE 'TEST GROUP 5B PASS: active owner can set and clear metric targets';
END $metric_target_active$;

SELECT set_config('request.jwt.claims', '', false);

ROLLBACK;
