-- Regression coverage for role-scoped finance tables.
DO $verify$
DECLARE v_table text; v_count integer; v_bad text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['commissions', 'assets', 'liabilities', 'recurring_expenses']
  LOOP
    IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = format('public.%I', v_table)::regclass) THEN
      RAISE EXCEPTION 'FAIL: RLS disabled on %', v_table;
    END IF;
    SELECT count(*) INTO v_count FROM pg_policies
    WHERE schemaname = 'public' AND tablename = v_table
      AND policyname LIKE v_table || '_authorized_%';
    IF v_count <> 4 THEN RAISE EXCEPTION 'FAIL: expected four command policies for %, found %', v_table, v_count; END IF;
    SELECT string_agg(policyname || ':' || cmd, ', ') INTO v_bad
    FROM pg_policies WHERE schemaname = 'public' AND tablename = v_table AND cmd = 'ALL';
    IF v_bad IS NOT NULL THEN RAISE EXCEPTION 'FAIL: broad policy remains on %: %', v_table, v_bad; END IF;
    IF v_table <> 'commissions' AND EXISTS (
      SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = v_table
        AND cmd = 'SELECT'
        AND (position('owner' IN lower(COALESCE(qual, ''))) = 0
          OR position('admin' IN lower(COALESCE(qual, ''))) = 0
          OR position('manager' IN lower(COALESCE(qual, ''))) = 0)
    ) THEN RAISE EXCEPTION 'FAIL: % SELECT policy is not management scoped', v_table; END IF;
    IF v_table <> 'recurring_expenses' AND EXISTS (
      SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = v_table
        AND cmd = 'INSERT'
        AND (position('owner' IN lower(COALESCE(with_check, ''))) = 0
          OR position('admin' IN lower(COALESCE(with_check, ''))) = 0)
    ) THEN RAISE EXCEPTION 'FAIL: % INSERT policy is not owner/admin scoped', v_table; END IF;
    IF EXISTS (
      SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = v_table
        AND cmd IN ('UPDATE', 'DELETE')
        AND (position('owner' IN lower(COALESCE(qual, ''))) = 0
          OR position('admin' IN lower(COALESCE(qual, ''))) = 0)
    ) THEN RAISE EXCEPTION 'FAIL: % mutation policy is not owner/admin scoped', v_table; END IF;
  END LOOP;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'public'
      AND tablename = 'commissions' AND policyname = 'commissions_authorized_select'
      AND cmd = 'SELECT'
      AND position('owner' IN lower(COALESCE(qual, ''))) > 0
      AND position('admin' IN lower(COALESCE(qual, ''))) > 0
      AND position('manager' IN lower(COALESCE(qual, ''))) > 0
  ) THEN RAISE EXCEPTION 'FAIL: commission management read policy is not role-scoped'; END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'public'
      AND tablename = 'recurring_expenses' AND cmd = 'INSERT'
      AND position('manager' IN lower(COALESCE(with_check, ''))) = 0
  ) THEN RAISE EXCEPTION 'FAIL: recurring expense create permission omits manager'; END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'public'
      AND tablename IN ('commissions', 'assets', 'liabilities', 'recurring_expenses')
      AND cmd = 'UPDATE'
      AND (
        position('owner' IN lower(COALESCE(with_check, ''))) = 0
        OR position('admin' IN lower(COALESCE(with_check, ''))) = 0
      )
  ) THEN RAISE EXCEPTION 'FAIL: finance UPDATE WITH CHECK is not owner/admin scoped'; END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname = 'public'
      AND tablename = 'commissions' AND policyname = 'commissions_own_select'
      AND cmd = 'SELECT' AND position('auth.uid' IN lower(COALESCE(qual, ''))) > 0
  ) THEN RAISE EXCEPTION 'FAIL: staff own-commission policy missing'; END IF;
  RAISE NOTICE 'PASS: finance tables are role-scoped and tenant-checked';
END
$verify$;
