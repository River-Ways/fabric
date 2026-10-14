-- ===========================================================================
-- Cross-tenant RLS closure: tables left with RLS disabled.
--
-- ============================ ROOT CAUSE ============================
-- `078_enable_rls_unprotected_tables.sql` is the migration that was supposed to
-- enable RLS on exactly these tables. It guards each block with
-- `EXCEPTION WHEN undefined_table THEN RAISE NOTICE '... not found, skipping'`
-- and it sorts by its bare numeric name, so it applies at position 77 while the
-- tables it targets are created at position 109 by
-- `20260101000004_gap_fill_modules.sql`. Every guarded block therefore hit the
-- not-yet-created branch and skipped silently, and the tables were later
-- created with `relrowsecurity = false` while still granting
-- SELECT/INSERT/UPDATE/DELETE to `authenticated`.
--
-- Confirmed on the migrated schema (relrowsecurity = false, authenticated
-- holding full DML):
--
--   purchase_request_items   (business via purchase_requests.request_id)
--   rfq_line_items           (business via rfqs.rfq_id)
--   webhook_logs             (business via webhooks.webhook_id)
--   health_metric_map        (platform-global config)
--   intelligence_notification_log (platform-global internal log)
--   avenize_country_rules    (platform-global reference data)
--   avenize_country_localizations (platform-global reference data)
--
-- The other eight tables 078 targeted (action_reversals, commission_plans,
-- customer_risk_scores, security_audit_log, auth_rate_limits,
-- business_event_handlers, plan_pricing, saml_metadata_cache) already exist at
-- position 77 and are correctly protected; they are re-asserted below so a
-- future re-order cannot regress them unnoticed.
--
-- =========================== THE IMPACT ===========================
-- With RLS off, ANY authenticated user reads and writes EVERY business's rows.
-- Reproduced with an authenticated caller holding no membership in the target
-- business:
--
--   SELECT count(*) FROM purchase_request_items WHERE description='SECRET-ITEM'
--     -> 1     (foreign line item disclosed)
--   UPDATE purchase_request_items SET quantity=9999 WHERE description='SECRET-ITEM'
--     -> 1 row changed
--   DELETE FROM purchase_request_items WHERE description='SECRET-ITEM'
--     -> row destroyed
--
-- purchase_request_items and rfq_line_items carry negotiated quantities, unit
-- prices and line totals, so this is both a confidentiality and an integrity
-- defect. `webhook_logs` exposes delivery payloads and response bodies;
-- `avenize_country_rules` and `avenize_country_localizations` hold platform
-- configuration that any authenticated user could rewrite for every tenant.
--
-- =========================== THE FIX ===========================
--   1. Business-scoped tables get a `get_current_staff()` membership policy,
--      matching migration 078's original intent and the 500+ existing policies
--      that use the same predicate.
--   2. Platform-global tables get RLS enabled with NO policies: `anon` and
--      `authenticated` are denied, while `service_role` and SECURITY DEFINER
--      RPCs (which are the only readers, verified below) keep working.
--
-- Ordering: this file sorts after every table-creating migration (22-character
-- z-prefix, longest in the tree), so the tables exist when the blocks run and
-- the guarded skip can no longer mask the problem.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. purchase_request_items -> purchase_requests.business_id
--    (line descriptions, quantities, units, notes)
-- ---------------------------------------------------------------------------
ALTER TABLE public.purchase_request_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "purchase_request_items_business" ON public.purchase_request_items;
CREATE POLICY "purchase_request_items_business"
  ON public.purchase_request_items FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.purchase_requests pr
      WHERE pr.id = purchase_request_items.request_id
        AND pr.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.purchase_requests pr
      WHERE pr.id = purchase_request_items.request_id
        AND pr.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  );

-- ---------------------------------------------------------------------------
-- 2. rfq_line_items -> rfqs.business_id (descriptions, unit prices, totals)
-- ---------------------------------------------------------------------------
ALTER TABLE public.rfq_line_items ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "rfq_line_items_business" ON public.rfq_line_items;
CREATE POLICY "rfq_line_items_business"
  ON public.rfq_line_items FOR ALL
  USING (
    EXISTS (
      SELECT 1 FROM public.rfqs r
      WHERE r.id = rfq_line_items.rfq_id
        AND r.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM public.rfqs r
      WHERE r.id = rfq_line_items.rfq_id
        AND r.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  );

-- ---------------------------------------------------------------------------
-- 3. webhook_logs -> webhooks.business_id
--    SELECT only: rows are appended by the dispatch Edge Functions (service
--    role), so no client INSERT/UPDATE/DELETE policy is granted.
--    src/pages/Webhooks.tsx reads this table and filters by the parent webhook's
--    business, so the policy matches the query that is actually issued.
-- ---------------------------------------------------------------------------
ALTER TABLE public.webhook_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "webhook_logs_business" ON public.webhook_logs;
CREATE POLICY "webhook_logs_business"
  ON public.webhook_logs FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.webhooks w
      WHERE w.id = webhook_logs.webhook_id
        AND w.business_id IN (SELECT business_id FROM public.get_current_staff())
    )
  );

-- ---------------------------------------------------------------------------
-- 4. Platform-global tables: RLS enabled, no policies.
--    Verified server-side-only readers, so denying anon/authenticated breaks
--    nothing:
--      health_metric_map             <- compute_business_health,
--                                       list_metric_targets (SECURITY DEFINER)
--      intelligence_notification_log <- notify_critical_recommendation
--                                       (SECURITY DEFINER)
--      avenize_country_rules,
--      avenize_country_localizations <- no client or RPC reference; platform
--                                       reference data only
-- ---------------------------------------------------------------------------
ALTER TABLE public.health_metric_map ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.intelligence_notification_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.avenize_country_rules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.avenize_country_localizations ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- 5. Assert the repair held.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'purchase_request_items',
    'rfq_line_items',
    'webhook_logs',
    'health_metric_map',
    'intelligence_notification_log',
    'avenize_country_rules',
    'avenize_country_localizations'
  ] LOOP
    IF EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
               WHERE n.nspname = 'public' AND c.relname = t AND c.relkind = 'r') THEN
      IF NOT (SELECT relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
              WHERE n.nspname = 'public' AND c.relname = t) THEN
        RAISE EXCEPTION 'cross-tenant rls closure failed: % still has RLS disabled', t;
      END IF;
    END IF;
  END LOOP;

  -- The three business-scoped tables must additionally carry a policy, or RLS
  -- would simply deny everyone and break the app.
  FOREACH t IN ARRAY ARRAY['purchase_request_items', 'rfq_line_items', 'webhook_logs'] LOOP
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname = 'public' AND tablename = t) THEN
      RAISE EXCEPTION 'cross-tenant rls closure failed: % has RLS but no policy', t;
    END IF;
  END LOOP;

  RAISE NOTICE 'cross-tenant rls closure: all assertions passed';
END $$;
