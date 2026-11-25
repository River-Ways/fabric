-- track_event privilege closure.
--
-- 019_reports_analytics.sql creates track_event with no accompanying REVOKE, so
-- it receives PostgreSQL's default PUBLIC EXECUTE grant. Nothing later in the
-- chain revokes it: no migration names track_event in a REVOKE, and no bulk
-- REVOKE ... ON ALL FUNCTIONS exists. A fresh install therefore lets `anon`
-- execute a SECURITY DEFINER function that writes analytics events.
--
-- Production does not behave this way. Its ACL is
--
--   postgres=X/postgres service_role=X/postgres authenticated=X/postgres
--
-- with PUBLIC revoked, so `anon` is denied and only `authenticated` and
-- `service_role` may call it. The fresh chain and production disagree, and
-- production is the stricter side.
--
-- This restores the intended privileges: same callers as production, anonymous
-- execution denied, function retained in the contract.
DO $$
DECLARE
  fn REGPROCEDURE;
BEGIN
  fn := to_regprocedure('public.track_event(text,text,jsonb,text,text)');
  IF fn IS NULL THEN
    RAISE EXCEPTION 'track_event(text,text,jsonb,text,text) is missing; contract requires it';
  END IF;
  EXECUTE 'REVOKE EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text) FROM PUBLIC, anon';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.track_event(text,text,jsonb,text,text) TO authenticated, service_role';
END;
$$;

NOTIFY pgrst, 'reload schema';
