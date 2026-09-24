-- Full-app operational closure hardening
-- 2026-09-24
--
-- 1. Lock the direct-channel function search path.
-- 2. Remove two exact duplicate indexes identified by the live performance advisor.
-- 3. Keep all changes additive/safe; no business data is deleted.

BEGIN;

ALTER FUNCTION public.create_direct_channel(uuid)
  SET search_path = public, extensions, auth, storage, pg_temp;

DROP INDEX IF EXISTS public.idx_avenize_audit_events_business_time;
DROP INDEX IF EXISTS public.idx_oi_saved_views_user_desk;

COMMIT;
