-- P0 regression: customer portal token/comment isolation and alert-history tenant boundary.
-- Run after the migration on the disposable CI database.

DO $test$
DECLARE
  v_policy record;
BEGIN
  -- Bearer-token rows must never be readable or writable by API roles.
  IF has_table_privilege('anon', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_sessions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: portal_sessions API access is not revoked';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'portal_sessions'
      AND policyname = 'Sessions view token'
  ) THEN
    RAISE EXCEPTION 'FAIL: unrestricted portal session policy still exists';
  END IF;

  -- Comments stay server-only until a token-verified RPC exists.
  IF has_table_privilege('anon', 'public.portal_comments', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'SELECT')
     OR has_table_privilege('anon', 'public.portal_comments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'INSERT')
     OR has_table_privilege('anon', 'public.portal_comments', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.portal_comments', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: portal_comments API access is not revoked';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'portal_comments'
      AND policyname IN ('Comments create portal', 'Comments view portal')
  ) THEN
    RAISE EXCEPTION 'FAIL: unsafe portal comment policy still exists';
  END IF;

  -- Acknowledge remains available to authenticated staff, never anonymous,
  -- and both USING and WITH CHECK must scope the linked alert rule to staff.
  IF has_table_privilege('anon', 'public.alert_history', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.alert_history', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.alert_history', 'UPDATE') THEN
    RAISE EXCEPTION 'FAIL: alert_history grants are incorrect';
  END IF;

  SELECT * INTO v_policy
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'alert_history'
    AND policyname = 'Alert history update';

  IF v_policy.policyname IS NULL
     OR NOT ('authenticated' = ANY(v_policy.roles))
     OR ('anon' = ANY(v_policy.roles))
     OR ('public' = ANY(v_policy.roles))
     OR COALESCE(v_policy.qual, '') NOT ILIKE '%get_current_staff%'
     OR COALESCE(v_policy.with_check, '') NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'FAIL: alert_history update is not tenant-scoped in both directions';
  END IF;
END;
$test$;

SELECT 'PASS: portal token/comment grants closed; alert history tenant-scoped' AS result;
