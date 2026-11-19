-- The platform activity emitter is an internal write primitive.
-- Its only application caller is the SECURITY DEFINER account-management RPC.
-- Authenticated clients must not be able to forge platform-wide activity events.

BEGIN;

REVOKE ALL ON FUNCTION public.emit_platform_activity(
  text, text, uuid, text, text, text, text, jsonb
) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.emit_platform_activity(
  text, text, uuid, text, text, text, text, jsonb
) TO service_role;

COMMENT ON FUNCTION public.emit_platform_activity(
  text, text, uuid, text, text, text, text, jsonb
) IS 'Internal platform activity writer. Client callers must use the separately authorized SECURITY DEFINER business/admin operations that emit events.';

COMMIT;
