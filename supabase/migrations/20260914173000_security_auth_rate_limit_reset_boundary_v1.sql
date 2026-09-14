BEGIN;

-- Rate-limit reset is an administrative/authentication-control operation. A
-- signed-in client must not be able to clear an arbitrary identifier's lock.
-- The public record_auth_failure/check_auth_rate_limit flow remains intact.
REVOKE EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text) TO service_role;

COMMIT;
