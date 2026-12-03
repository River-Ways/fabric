-- SECURITY REGRESSION: portal session tokens are capability secrets, not
-- rows that authenticated users may enumerate. The only supported client
-- path is the narrowly scoped verify_portal_session(token) SECURITY DEFINER RPC.
-- Alert-history acknowledgement must remain scoped through its parent rule.
DO $$
DECLARE
  v_alert_update_qual text;
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'portal_sessions'
      AND policyname = 'Sessions view token'
  ) THEN
    RAISE EXCEPTION 'FAIL: portal_sessions token-wide SELECT policy still exists';
  END IF;

  IF has_table_privilege('anon', 'public.portal_sessions', 'SELECT')
     OR has_table_privilege('authenticated', 'public.portal_sessions', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: client roles retain direct SELECT on portal_sessions';
  END IF;

  IF NOT has_function_privilege('anon', 'public.verify_portal_session(text)', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.verify_portal_session(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: token-scoped portal verification RPC lost its intended grants';
  END IF;

  SELECT qual
    INTO v_alert_update_qual
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'alert_history'
    AND policyname = 'Alert history update'
    AND cmd = 'UPDATE';

  IF v_alert_update_qual IS NULL
     OR v_alert_update_qual IN ('true', '(true)')
     OR v_alert_update_qual NOT ILIKE '%alert_rules%'
     OR v_alert_update_qual NOT ILIKE '%get_current_staff%' THEN
    RAISE EXCEPTION 'FAIL: alert_history UPDATE is not scoped through the current staff business';
  END IF;

  RAISE NOTICE 'PORTAL SESSION AND ALERT HISTORY POLICY GUARD PASS';
END
$$;
