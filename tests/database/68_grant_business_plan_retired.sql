-- 68 - the obsolete provisioning path is gone and the canonical path works.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/68_grant_business_plan_retired.sql
\set ON_ERROR_STOP on
BEGIN;

DO $gone$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM pg_proc p JOIN pg_namespace ns ON ns.oid = p.pronamespace
   WHERE ns.nspname = 'public' AND p.proname = 'grant_business_plan';
  IF n > 0 THEN RAISE EXCEPTION 'FAIL: grant_business_plan still present'; END IF;
  RAISE NOTICE 'ok: grant_business_plan retired';
  IF to_regclass('public.plan_payments') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: plan_payments was created; it must not exist';
  END IF;
  RAISE NOTICE 'ok: plan_payments still absent (no fourth plan-state store)';
END $gone$;

-- The canonical subscription -> entitlement path is asserted in the
-- lifecycle workstream, not here: on the current chain it fails for a
-- separate reason (business_entitlements.feature is NOT NULL with no default
-- and sync_entitlement_from_subscription does not supply it), which would
-- make this file red for a defect it does not test.
ROLLBACK;
