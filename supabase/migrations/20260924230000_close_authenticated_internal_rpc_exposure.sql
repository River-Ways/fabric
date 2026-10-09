-- Internal helpers must not be callable through the authenticated REST RPC surface.
--
-- Both targets are guarded. reset_auth_rate_limit is (re)defined in
-- zzz_auth_protocol_repair.sql, which sorts AFTER this file and deliberately
-- re-grants it to authenticated (the login flow calls it), so the revoke here is
-- a no-op at this chain position by design. handler_global_business_event is
-- referenced by 20260925002000_business_lifecycle_event_automation.sql but defined
-- by no migration. Without guards these bare REVOKEs aborted the file.
DO $$ BEGIN
  REVOKE EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text) FROM PUBLIC, anon, authenticated;
EXCEPTION WHEN undefined_function THEN NULL;
END $$;
DO $$ BEGIN
  REVOKE EXECUTE ON FUNCTION public.handler_global_business_event(uuid) FROM PUBLIC, anon, authenticated;
EXCEPTION WHEN undefined_function THEN NULL;
END $$;
