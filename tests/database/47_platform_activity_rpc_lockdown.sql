-- ===========================================================================
-- Platform activity event integrity
-- ===========================================================================
-- The SECURITY DEFINER emitter is an internal write primitive. Authenticated
-- clients must not be able to call it directly and forge platform activity.

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.assert_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement was permitted', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

SELECT CASE
  WHEN has_function_privilege(
    'authenticated',
    'public.emit_platform_activity(text,text,uuid,text,text,text,text,jsonb)',
    'EXECUTE'
  ) THEN pg_catalog.raise_exception('authenticated can still execute platform activity emitter')
  ELSE true
END;

SET LOCAL ROLE authenticated;
SELECT tests.assert_denied(
  $q$SELECT public.emit_platform_activity(
    'security.admin_override', 'admin', NULL, 'completed', 'critical',
    'forged-client-event', NULL, '{"forged":true}'::jsonb
  )$q$,
  'authenticated clients cannot forge platform activity events');
RESET ROLE;

ROLLBACK;
