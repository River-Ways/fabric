-- Internal RPC execute lockdown for catalog/integrity helpers.
--
-- These helpers are implementation details used only by privileged
-- SECURITY DEFINER scan functions. Direct client execution exposes internal
-- schema/function-existence information without serving a supported user flow.
-- Their SECURITY DEFINER callers execute as the owner and retain permission.

REVOKE EXECUTE ON FUNCTION public.contract_function_status(text, jsonb)
  FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.integrity_dependency_exists(uuid)
  FROM PUBLIC, anon, authenticated;

DO $assert$
BEGIN
  IF has_function_privilege('anon', 'public.contract_function_status(text,jsonb)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.contract_function_status(text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'contract_function_status remains directly executable by a client role';
  END IF;

  IF has_function_privilege('anon', 'public.integrity_dependency_exists(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.integrity_dependency_exists(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'integrity_dependency_exists remains directly executable by a client role';
  END IF;
END
$assert$;


-- track_event is an unused legacy analytics writer (no application caller).
-- Revoke client access where the historical function still exists; retain
-- service-role compatibility for trusted internal tooling.
DO $track_event$
BEGIN
  IF to_regprocedure('public.track_event(text,text,jsonb,text,text)') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text) FROM PUBLIC, anon, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text) TO service_role';
  END IF;
END
$track_event$;


-- Security audit logging has no live browser caller and requires an authenticated
-- identity. Keep it available only to trusted server-side operations.
REVOKE EXECUTE ON FUNCTION public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)
  TO service_role;


-- Raw API-key verification is invoked only by the service-role API gateway.
-- Browser roles must not be able to use this RPC as a key-validity oracle.
REVOKE EXECUTE ON FUNCTION public.verify_api_key(text,inet)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_api_key(text,inet)
  TO service_role;
