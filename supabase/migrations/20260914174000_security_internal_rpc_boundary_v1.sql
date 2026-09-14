BEGIN;

-- These RPCs are internal control-plane/monitoring operations and are not
-- part of the signed-in application contract. Do not expose them to browser
-- clients merely because the functions exist in public schema.
REVOKE EXECUTE ON FUNCTION public.resolve_incident(uuid,text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.resolve_incident(uuid,text,text) TO service_role;

REVOKE EXECUTE ON FUNCTION public.run_report(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_report(uuid) TO service_role;

COMMIT;
