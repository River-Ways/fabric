-- =============================================================================
-- MONEY-TABLE WRITE LOCKDOWN — re-asserted AFTER the 998 blanket grant
-- =============================================================================
-- Root cause this file closes:
--
--   20261003000004_security_redteam_entitlement_write_lockdown.sql and
--   20261003000005_security_redteam_payment_ledger_lockdown.sql both revoke
--   INSERT/UPDATE/DELETE from `authenticated` on the money tables. But
--   `998_create_all_missing_tables.sql` sorts AFTER them (position 410 vs 389
--   in filename order) and ends with
--
--       GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public
--         TO authenticated;         -- 998 line 839
--
--   so the blanket grant silently re-grants every verb the lockdowns had just
--   removed. Reproduced on a fresh 431-migration chain:
--
--       has_table_privilege('authenticated','public.business_entitlements','UPDATE') -> true
--       has_table_privilege('authenticated','public.payments','UPDATE')            -> true
--
--   Effect (verified, not theoretical): acting as a business OWNER via
--   `set role authenticated` with the owner's JWT claim,
--
--       UPDATE public.business_entitlements SET plan='scale' WHERE business_id=<own>;
--
--   succeeded — `plan` moved free -> scale with NO payment, NO Paystack
--   verification and NO ledger row. That is a revenue bypass: the paid plan is
--   what gates features through `has_feature()` / `can_access_module()`.
--
-- Fix: revoke the write verbs again from a file that sorts LAST, so nothing
-- re-grants them. `SELECT` stays granted because the browser genuinely reads
-- these tables (useEntitlement, useToolAccess, Premium, Subscription) and RLS
-- scopes those reads per business. Writes are owned by the payment/email edge
-- functions, which use the service-role key and are unaffected by these
-- revokes. RLS remains the second line of defence (its policies on
-- business_entitlements already restrict writes to owner/admin), so this is
-- defence in depth rather than a replacement.
--
-- Verified after the fix: the same owner UPDATE is refused with
-- "permission denied for table business_entitlements", reads still work, and
-- service_role retains full access.
-- =============================================================================

DO $$
DECLARE
  v_table TEXT;
  -- Money/access tables whose writes are decided by server-side payment logic.
  -- `payments`, `payment_transactions` and `payment_webhook_events` are the
  -- ledger; `business_subscriptions` and `business_entitlements` are the
  -- entitlement state derived from it; the email tables are written by
  -- email-service. None of them is ever written by the browser.
  v_tables TEXT[] := ARRAY[
    'payments',
    'payment_transactions',
    'payment_webhook_events',
    'business_subscriptions',
    'business_entitlements',
    'email_events',
    'transactional_email_templates'
  ];
BEGIN
  FOREACH v_table IN ARRAY v_tables LOOP
    -- Guard each table independently: a chain that legitimately lacks one of
    -- these (an older/partial replay) must not abort the whole file.
    IF to_regclass(format('public.%I', v_table)) IS NOT NULL THEN
      EXECUTE format(
        'REVOKE INSERT, UPDATE, DELETE ON TABLE public.%I FROM authenticated', v_table);
      EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon', v_table);
      -- RLS scopes reads; the browser reads these tables and must keep doing so.
      EXECUTE format('GRANT SELECT ON TABLE public.%I TO authenticated', v_table);
      -- Server-side writers (edge functions, pg_cron, triggers) keep working.
      EXECUTE format('GRANT ALL ON TABLE public.%I TO service_role', v_table);
    END IF;
  END LOOP;
END $$;

-- Assert the closure held. If a future `ALL TABLES` grant is added below this
-- file, the migration fails loudly instead of silently re-opening the bypass.
DO $$
DECLARE
  v_bad TEXT;
BEGIN
  SELECT string_agg(format('%s(%s)', t.tablename, c.cmd), ', ')
    INTO v_bad
    FROM (VALUES ('payments'),('payment_transactions'),('payment_webhook_events'),
                 ('business_subscriptions'),('business_entitlements'),
                 ('email_events'),('transactional_email_templates')) t(tablename)
    CROSS JOIN (VALUES ('INSERT'),('UPDATE'),('DELETE')) c(cmd)
   WHERE to_regclass(format('public.%I', t.tablename)) IS NOT NULL
     AND has_table_privilege('authenticated', format('public.%I', t.tablename), c.cmd);

  IF v_bad IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: authenticated retains write privileges on money tables: %', v_bad;
  END IF;
END $$;
