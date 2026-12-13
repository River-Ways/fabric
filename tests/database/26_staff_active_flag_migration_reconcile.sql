-- ============================================
-- Staff active-flag migration reconciliation (P0-4)
-- ============================================
-- The earlier 20261008202000_staff_active_identity_repair.sql backfilled
-- is_active = active once, and its sync trigger fired BEFORE UPDATE only. Between
-- that migration and the closure migration, an INSERT could still leave the two
-- flags divergent. The closure migration's trigger protects future writes but
-- cannot repair a row that is already bad.
--
-- This suite proves the closure migration reconciles pre-existing drift. It seeds
-- divergent rows with the trigger disabled (the pre-migration state), asserts the
-- drift is real, then re-executes the actual migration file and asserts the rows
-- are reconciled. Re-executing the file -- rather than re-implementing the rule
-- here -- means the test fails if the migration ever loses its reconciliation.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/26_staff_active_flag_migration_reconcile.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

DO $fixture$
BEGIN
  INSERT INTO auth.users (id, email) VALUES
    ('77777777-7777-7777-7777-777777777701', 'drift-1@biz-drift.test'),
    ('77777777-7777-7777-7777-777777777702', 'drift-2@biz-drift.test'),
    ('77777777-7777-7777-7777-777777777703', 'drift-3@biz-drift.test'),
    ('77777777-7777-7777-7777-777777777704', 'drift-4@biz-drift.test')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.organizations (id, name) VALUES
    ('ddd00000-0000-0000-0000-000000000001', 'Drift Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id) VALUES
    ('dddddddd-dddd-dddd-dddd-dddddddddddd', 'Drift Business', 'ddd00000-0000-0000-0000-000000000001')
  ON CONFLICT (id) DO NOTHING;
END $fixture$;

-- Seed the pre-migration state: divergent rows written while the trigger only
-- guarded UPDATE. Disabling the trigger reproduces exactly that interval.
ALTER TABLE public.staff DISABLE TRIGGER trg_staff_active_flag_sync;

INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, active, is_active) VALUES
  ('df000000-0000-0000-0000-000000000001', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '77777777-7777-7777-7777-777777777701', 'Drift 1', 'drift-1@biz-drift.test', 'staff', 'staff', false, true),
  ('df000000-0000-0000-0000-000000000002', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '77777777-7777-7777-7777-777777777702', 'Drift 2', 'drift-2@biz-drift.test', 'staff', 'staff', true, false),
  ('df000000-0000-0000-0000-000000000003', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '77777777-7777-7777-7777-777777777703', 'Drift 3', 'drift-3@biz-drift.test', 'staff', 'staff', NULL, false),
  ('df000000-0000-0000-0000-000000000004', 'dddddddd-dddd-dddd-dddd-dddddddddddd', '77777777-7777-7777-7777-777777777704', 'Drift 4', 'drift-4@biz-drift.test', 'staff', 'staff', true, NULL)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.staff ENABLE TRIGGER trg_staff_active_flag_sync;

-- TEST GROUP 1: the pre-state is genuinely divergent (non-vacuity). If the seed
-- did not produce drift, the reconciliation below would prove nothing.
DO $$
DECLARE
  v_drift BIGINT;
  v_fail_open boolean;
BEGIN
  SELECT count(*) INTO v_drift
    FROM public.staff
   WHERE id::text LIKE 'df000000-0000-0000-0000-00000000000%'
     AND active IS DISTINCT FROM is_active;
  IF v_drift <> 4 THEN
    RAISE EXCEPTION 'TEST FAIL: seeded % divergent rows, expected 4', v_drift;
  END IF;

  -- The security-relevant pre-state: the fail-open read the other functions use
  -- reports this deactivated row as active.
  SELECT COALESCE(is_active, active, true) INTO v_fail_open
    FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000001';
  IF v_fail_open IS NOT true THEN
    RAISE EXCEPTION 'TEST FAIL: expected the fail-open read to report true, got %', v_fail_open;
  END IF;
  RAISE NOTICE 'TEST GROUP 1 PASS: seeded 4 divergent rows; fail-open read reports a deactivated row as active';
END $$;

-- Apply the timestamped production migration and the canonical final-chain
-- closure. \ir resolves relative to this script, so it works from any directory.
\ir ../../supabase/migrations/20261213140000_staff_active_flag_consistency_versioned_closure.sql
\ir ../../supabase/migrations/zzzzzzzzzzzzzzzz_staff_active_flag_consistency_closure.sql

-- TEST GROUP 2: the migration reconciled every seeded row to the documented rule
-- (both flags = COALESCE(active,true) AND COALESCE(is_active,true)).
DO $$
DECLARE
  v_rec record;
  v_expected boolean;
BEGIN
  FOR v_rec IN
    SELECT id, active, is_active,
           COALESCE(active, true) AND COALESCE(is_active, true) AS expect
      FROM public.staff
     WHERE id::text LIKE 'df000000-0000-0000-0000-00000000000%'
     ORDER BY id
  LOOP
    IF v_rec.active IS DISTINCT FROM v_rec.expect OR v_rec.is_active IS DISTINCT FROM v_rec.expect THEN
      RAISE EXCEPTION 'TEST FAIL: row % not reconciled (active=%, is_active=%, expected %)',
        v_rec.id, v_rec.active, v_rec.is_active, v_rec.expect;
    END IF;
  END LOOP;

  -- Spot-check the security-relevant direction: deactivation through either flag
  -- is honoured, and a legacy NULL flag does not deactivate.
  PERFORM 1 FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000001' AND active = false AND is_active = false;
  IF NOT FOUND THEN RAISE EXCEPTION 'TEST FAIL: (false,true) was not reconciled to false/false'; END IF;
  PERFORM 1 FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000002' AND active = false AND is_active = false;
  IF NOT FOUND THEN RAISE EXCEPTION 'TEST FAIL: (true,false) was not reconciled to false/false'; END IF;
  PERFORM 1 FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000003' AND active = false AND is_active = false;
  IF NOT FOUND THEN RAISE EXCEPTION 'TEST FAIL: (NULL,false) was not reconciled to false/false'; END IF;
  PERFORM 1 FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000004' AND active = true AND is_active = true;
  IF NOT FOUND THEN RAISE EXCEPTION 'TEST FAIL: (true,NULL) was not reconciled to true/true'; END IF;
  RAISE NOTICE 'TEST GROUP 2 PASS: migration reconciled all four drift patterns per the documented rule';
END $$;

-- TEST GROUP 3: the vulnerable read now fails closed, and no drift remains.
DO $$
DECLARE
  v_drift BIGINT;
  v_fail_open boolean;
BEGIN
  SELECT count(*) INTO v_drift FROM public.staff WHERE active IS DISTINCT FROM is_active;
  IF v_drift <> 0 THEN
    RAISE EXCEPTION 'TEST FAIL: % divergent rows remain after reconciliation', v_drift;
  END IF;

  SELECT COALESCE(is_active, active, true) INTO v_fail_open
    FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000001';
  IF v_fail_open IS NOT false THEN
    RAISE EXCEPTION 'TEST FAIL: previously deactivated row still reads active (%)', v_fail_open;
  END IF;
  RAISE NOTICE 'TEST GROUP 3 PASS: no drift remains; the previously vulnerable read now returns false';
END $$;

-- TEST GROUP 4 (negative control): with the migration's trigger in place, a
-- normal write cannot reintroduce drift -- so the reconciliation cannot be
-- silently undone by later activity.
DO $$
DECLARE
  v_active boolean;
  v_is_active boolean;
BEGIN
  UPDATE public.staff SET active = true, is_active = false
    WHERE id = 'df000000-0000-0000-0000-000000000004';
  SELECT active, is_active INTO v_active, v_is_active
    FROM public.staff WHERE id = 'df000000-0000-0000-0000-000000000004';
  IF v_active IS DISTINCT FROM v_is_active THEN
    RAISE EXCEPTION 'TEST FAIL: trigger allowed drift after migration (active=%, is_active=%)', v_active, v_is_active;
  END IF;
  RAISE NOTICE 'TEST GROUP 4 PASS: post-migration writes cannot reintroduce drift';
END $$;

ROLLBACK;
