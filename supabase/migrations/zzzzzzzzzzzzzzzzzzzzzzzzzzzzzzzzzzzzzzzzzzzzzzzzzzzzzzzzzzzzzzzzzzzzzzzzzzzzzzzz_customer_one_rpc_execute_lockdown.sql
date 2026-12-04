-- Customer One: restrict privileged routines to their intended execution roles.
-- Trigger functions are invoked by their triggers; clients must not be able to call
-- them as RPCs. The scheduled escalation job runs as postgres, while trusted
-- server-side callers may use the explicit service_role grant below.

DO $$
DECLARE
  v_function regprocedure;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prorettype = 'trigger'::regtype
  LOOP
    EXECUTE format(
      'REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      v_function
    );
  END LOOP;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.run_operational_intelligence_escalations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_operational_intelligence_escalations()
  TO service_role;
