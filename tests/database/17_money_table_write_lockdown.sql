-- =============================================================================
-- REGRESSION — money-table write lockdown survives the 998 blanket grant
-- =============================================================================
-- Guards the defect fixed by
--   supabase/migrations/zzzzzzzzzzzz_money_table_write_lockdown_closure.sql
--
-- The bug was an ORDERING trap, not a missing rule: 998_create_all_missing_tables
-- ends with `GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES ... TO
-- authenticated` and sorts AFTER the two 2026100300000{4,5} lockdown
-- migrations, so it silently re-granted every write verb they had removed. The
-- lockdown migrations passed their own assertions in isolation; the breach only
-- appeared on a full fresh replay. This suite therefore asserts the EFFECTIVE
-- state (via has_table_privilege after the whole chain), which is what an
-- isolated unit check cannot see.
--
-- Severity when unpatched (reproduced): acting as a business OWNER,
--   UPDATE public.business_entitlements SET plan='scale' WHERE business_id=<own>;
-- moved the plan free -> scale with no payment and no ledger row — a direct
-- revenue bypass, since the plan is what has_feature()/can_access_module() gate on.
--
-- Run with a privileged test role, after the full migration chain:
--   psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/17_money_table_write_lockdown.sql
-- =============================================================================

DO $$
DECLARE
  v_bad         TEXT;
  v_missing_sel TEXT;
BEGIN
  -- 1. No write verb may remain granted to `authenticated` on a money table.
  SELECT string_agg(format('%s(%s)', t.tablename, c.cmd), ', ')
    INTO v_bad
    FROM (VALUES ('payments'),('payment_transactions'),('payment_webhook_events'),
                 ('business_subscriptions'),('business_entitlements'),('business_product_entitlements'),
                 ('email_events'),('transactional_email_templates')) t(tablename)
    CROSS JOIN (VALUES ('INSERT'),('UPDATE'),('DELETE')) c(cmd)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND has_table_privilege('authenticated', format('public.%I', t.tablename), c.cmd);

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION
      'FAIL: authenticated can write money tables (998 blanket grant reopened the bypass): %', v_bad;
  END IF;

  -- 2. Reads must SURVIVE — the browser legitimately reads these tables
  --    (useEntitlement, useToolAccess, Premium, Subscription) and RLS scopes
  --    them per business. A fix that also broke reads would be a regression.
  SELECT string_agg(t.tablename, ', ')
    INTO v_missing_sel
    FROM (VALUES ('business_entitlements'),('business_subscriptions'),('business_product_entitlements'),('payment_transactions')) t(tablename)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND NOT has_table_privilege('authenticated', format('public.%I', t.tablename), 'SELECT');

  IF v_missing_sel IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: authenticated lost SELECT on money tables: %', v_missing_sel;
  END IF;

  -- 3. anon must hold nothing at all on these tables.
  SELECT string_agg(t.tablename, ', ')
    INTO v_bad
    FROM (VALUES ('business_entitlements'),('business_product_entitlements'),('payments'),('payment_transactions')) t(tablename)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND (has_table_privilege('anon', format('public.%I', t.tablename), 'SELECT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'INSERT')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'UPDATE')
       OR has_table_privilege('anon', format('public.%I', t.tablename), 'DELETE'));

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: anon holds privileges on money tables: %', v_bad;
  END IF;

  -- 4. service_role keeps full access — edge functions and pg_cron are the
  --    legitimate writers of the ledger and of entitlement state.
  IF NOT has_table_privilege('service_role','public.business_entitlements','UPDATE')
     OR NOT has_table_privilege('service_role','public.payments','INSERT')
     OR NOT has_table_privilege('service_role','public.business_product_entitlements','UPDATE') THEN
    RAISE EXCEPTION 'FAIL: service_role lost write access to the money tables';
  END IF;

  -- 5. RLS must still be enabled: the grant revoke is defence in depth, not a
  --    replacement for row-level policy.
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.business_entitlements'::regclass)
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.payments'::regclass)
     OR NOT (SELECT relrowsecurity FROM pg_class WHERE oid = 'public.business_product_entitlements'::regclass) THEN
    RAISE EXCEPTION 'FAIL: RLS disabled on a money table';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'business_product_entitlements'
      AND policyname = 'business_product_entitlements_manage'
  ) THEN
    RAISE EXCEPTION 'FAIL: business owners/admins retain a direct entitlement-management policy';
  END IF;

  RAISE NOTICE 'PASS: money and commercial entitlement writes are server-owned (reads intact, service_role intact, RLS on)';
END $$;
