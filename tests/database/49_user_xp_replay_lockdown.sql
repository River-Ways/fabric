-- Regression: a full migration replay must not restore the historical
-- world-open user_xp policy created by 041_business_insert_policy.sql.
--
-- 074_critical_rls_fix.sql must complete on replay. Its own policy names must
-- be dropped before recreation; otherwise a duplicate-policy error aborts the
-- migration before it removes "Allow all on user_xp".
--
-- Run after a clean apply AND a second full migration pass.

DO $$
DECLARE
  v_bad TEXT;
  v_missing TEXT;
  v_rls BOOLEAN;
BEGIN
  SELECT relrowsecurity INTO v_rls
  FROM pg_class
  WHERE oid = 'public.user_xp'::regclass;

  IF v_rls IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: RLS is not enabled on public.user_xp after migration replay';
  END IF;

  SELECT string_agg(policyname, ', ' ORDER BY policyname)
    INTO v_bad
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'user_xp'
    AND (
      lower(COALESCE(qual, '')) IN ('true', '(true)')
      OR lower(COALESCE(with_check, '')) IN ('true', '(true)')
      OR policyname = 'Allow all on user_xp'
    );

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: permissive world-open user_xp policies remain after replay: %', v_bad;
  END IF;

  SELECT string_agg(required.policyname, ', ')
    INTO v_missing
  FROM (VALUES
    ('user_xp_own_select'),
    ('user_xp_own_insert'),
    ('user_xp_own_update'),
    ('user_xp_own_delete')
  ) AS required(policyname)
  WHERE NOT EXISTS (
    SELECT 1 FROM pg_policies p
    WHERE p.schemaname = 'public'
      AND p.tablename = 'user_xp'
      AND p.policyname = required.policyname
  );

  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: required own-user XP policies are missing: %', v_missing;
  END IF;

  RAISE NOTICE 'PASS: user_xp remains RLS-protected and own-user scoped after replay';
END
$$;
