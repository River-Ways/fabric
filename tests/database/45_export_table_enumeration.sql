-- ============================================
-- Export table-enumeration authorization (P0 closure)
-- ============================================
-- Guards the defect verified live on 2026-10-25: list_exportable_business_tables()
-- is SECURITY DEFINER and granted to `authenticated`, but the live body carried NO
-- role check, so any authenticated member (including a plain `staff` member) could
-- enumerate the names of every business_id-bearing table in `public` — including
-- payroll, legal and financial tables.
--
-- This suite asserts the authorization matrix:
--   * a plain `staff` member gets ZERO rows (the P0);
--   * an owner/admin gets the full list (the legitimate export flow still works);
--   * `anon` cannot execute at all;
--   * the function is still SECURITY DEFINER and still callable by `authenticated`
--     (revoking it would break the export edge function, which calls this RPC with
--     the CALLER's JWT — see supabase/functions/export-business-data/index.ts:140).
--
-- Negative control: restoring the pre-fix body (no get_current_staff/role guard)
-- makes TEST GROUP 1 fail — that is what proves this suite is not vacuous.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_export_table_enumeration.sql
-- ============================================

BEGIN;

DO $suite$
DECLARE
  v_staff_rows  integer;
  v_owner_rows  integer;
  v_secdef      boolean;
  v_authenticated_can boolean;
  v_anon_can    boolean;
  v_uid_staff   uuid := '11111111-1111-1111-1111-111111111111';
  v_uid_owner   uuid := '22222222-2222-2222-2222-222222222222';
  v_business    uuid := 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';
BEGIN
  -- ===================== TEST GROUP 0 — preconditions =====================
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'list_exportable_business_tables'
  ) THEN
    RAISE EXCEPTION 'PRECONDITION FAILED: list_exportable_business_tables is absent';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public' AND p.proname = 'get_current_staff'
  ) THEN
    RAISE EXCEPTION 'PRECONDITION FAILED: get_current_staff is absent';
  END IF;

  RAISE NOTICE 'GROUP 0 preconditions: OK';

  -- ===================== TEST GROUP 1 — the P0: staff must see nothing =====
  SET LOCAL ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub', v_uid_staff::text, true);

  SELECT count(*) INTO v_staff_rows FROM public.list_exportable_business_tables();

  IF v_staff_rows <> 0 THEN
    RAISE EXCEPTION 'P0 NOT CLOSED: a plain staff member enumerated % table name(s); expected 0', v_staff_rows;
  END IF;
  RAISE NOTICE 'GROUP 1 staff sees 0 tables: OK';

  -- ===================== TEST GROUP 2 — owner keeps legitimate access =====
  PERFORM set_config('request.jwt.claim.sub', v_uid_owner::text, true);
  SELECT count(*) INTO v_owner_rows FROM public.list_exportable_business_tables();

  IF v_owner_rows <= 0 THEN
    RAISE EXCEPTION 'REGRESSION: an owner enumerated 0 tables; the export flow is broken';
  END IF;
  RAISE NOTICE 'GROUP 2 owner sees % tables: OK', v_owner_rows;

  RESET ROLE;

  -- ===================== TEST GROUP 3 — anon must be denied ===============
  SET LOCAL ROLE anon;
  BEGIN
    PERFORM count(*) FROM public.list_exportable_business_tables();
    v_anon_can := true;
  EXCEPTION WHEN insufficient_privilege THEN
    v_anon_can := false;
  END;
  RESET ROLE;

  IF v_anon_can THEN
    RAISE EXCEPTION 'anon can execute list_exportable_business_tables; expected permission denied';
  END IF;
  RAISE NOTICE 'GROUP 3 anon denied: OK';

  -- ===================== TEST GROUP 4 — shape preserved ===================
  SELECT p.prosecdef INTO v_secdef
  FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'list_exportable_business_tables';

  IF NOT v_secdef THEN
    RAISE EXCEPTION 'list_exportable_business_tables lost SECURITY DEFINER';
  END IF;

  -- authenticated MUST keep EXECUTE: the export edge function calls this with
  -- the caller's JWT. A revocation here would break the export flow, not fix it.
  SELECT has_function_privilege('authenticated',
           'public.list_exportable_business_tables()', 'EXECUTE')
    INTO v_authenticated_can;

  IF NOT v_authenticated_can THEN
    RAISE EXCEPTION 'authenticated lost EXECUTE; the export edge function would fail';
  END IF;
  RAISE NOTICE 'GROUP 4 security definer + authenticated grant preserved: OK';

  RAISE NOTICE 'ALL CHECKS PASSED';
END
$suite$;

ROLLBACK;
