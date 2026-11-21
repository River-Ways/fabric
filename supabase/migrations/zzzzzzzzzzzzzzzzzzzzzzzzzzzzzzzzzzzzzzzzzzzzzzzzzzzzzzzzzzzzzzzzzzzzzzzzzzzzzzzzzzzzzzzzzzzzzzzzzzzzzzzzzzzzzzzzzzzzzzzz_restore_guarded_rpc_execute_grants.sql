-- Restore the intended execution boundary after legacy/default privilege drift.
-- record_integration_check has no caller guard: service_role only.
-- seed_discovery_defaults performs its own active business-membership check.

REVOKE ALL ON FUNCTION public.record_integration_check(text, text, text, integer)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_integration_check(text, text, text, integer)
  TO service_role;

REVOKE ALL ON FUNCTION public.seed_discovery_defaults(uuid)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.seed_discovery_defaults(uuid)
  TO authenticated;

DO $verify$
BEGIN
  IF NOT has_function_privilege('service_role',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role cannot execute record_integration_check';
  END IF;
  IF has_function_privilege('authenticated',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE')
     OR has_function_privilege('anon',
      'public.record_integration_check(text,text,text,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'record_integration_check is exposed beyond service_role';
  END IF;

  IF NOT has_function_privilege('authenticated',
      'public.seed_discovery_defaults(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated cannot execute guarded seed_discovery_defaults';
  END IF;
  IF has_function_privilege('anon',
      'public.seed_discovery_defaults(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute seed_discovery_defaults';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.record_integration_check(text,text,text,integer)'::regprocedure
      AND prosecdef
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.seed_discovery_defaults(uuid)'::regprocedure
      AND prosecdef
  ) THEN
    RAISE EXCEPTION 'Expected guarded RPCs must remain SECURITY DEFINER';
  END IF;
END
$verify$;
