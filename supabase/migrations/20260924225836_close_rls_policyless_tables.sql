-- Deny direct API access to internal tables that intentionally have no application RLS policy.
-- RLS was already enabled on these tables; the explicit deny policies make the
-- intended fail-closed boundary machine-verifiable without changing service-role access.
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY[
    'auth_rate_limits','autonomy_actions','avenize_feature_contracts','business_email_domains',
    'email_events','governance_audit_log','governance_events','governance_incidents',
    'governance_reports','human_decisions','integrity_dependencies','intelligence_notification_log',
    'payment_webhook_events','plan_pricing','platform_alert_thresholds','platform_error_events',
    'platform_incident_investigations','platform_incidents','platform_integration_status',
    'platform_oncall_contacts','platform_pages','platform_payment_instructions','report_filters',
    'report_snapshots','transactional_email_templates','webauthn_challenges','webhook_logs'
  ] LOOP
    -- `integrity_dependencies` is listed but created by no migration; without this
    -- guard the file aborted and the other 26 tables kept no deny policy at all.
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('DROP POLICY IF EXISTS "deny_public_direct_access" ON public.%I', t);
      BEGIN
        EXECUTE format('CREATE POLICY "deny_public_direct_access" ON public.%I FOR ALL TO anon, authenticated USING (false) WITH CHECK (false)', t);
        EXCEPTION WHEN duplicate_object THEN NULL;
      END;
    END IF;
  END LOOP;
END $$;
