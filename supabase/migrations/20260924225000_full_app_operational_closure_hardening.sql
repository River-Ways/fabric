-- Full-app operational closure hardening
-- 2026-09-24
--
-- 1. Lock the direct-channel function search path.
-- 2. Remove two exact duplicate indexes identified by the live performance advisor.
-- 3. Keep all changes additive/safe; no business data is deleted.

BEGIN;

-- create_direct_channel is (re)defined later, in
-- 20260924233000_processes_document_sharing.sql, which sorts AFTER this file.
-- A bare ALTER FUNCTION therefore aborted the whole transaction on a fresh
-- chain and the duplicate-index drops below never ran. Guard it so the ordering
-- does not matter; the later definition carries its own search_path.
DO $guard$
BEGIN
  IF to_regprocedure('public.create_direct_channel(uuid)') IS NOT NULL THEN
    ALTER FUNCTION public.create_direct_channel(uuid)
      SET search_path = public, extensions, auth, storage, pg_temp;
  END IF;
END
$guard$;

DROP INDEX IF EXISTS public.idx_avenize_audit_events_business_time;
DROP INDEX IF EXISTS public.idx_oi_saved_views_user_desk;

COMMIT;
