-- Red-team hardening: internal tables are database/service-role infrastructure, not public API contracts.
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['auth_rate_limits','autonomy_actions','avenize_feature_contracts','business_email_domains','email_events','governance_audit_log','governance_events','governance_incidents','governance_reports','human_decisions','integrity_dependencies','intelligence_notification_log','payment_webhook_events','plan_pricing','platform_alert_thresholds','platform_error_events','platform_incident_investigations','platform_incidents','platform_integration_status','platform_oncall_contacts','platform_pages','platform_payment_instructions','report_filters','report_snapshots','transactional_email_templates','webauthn_challenges','webhook_logs'] LOOP
    -- Only lock down tables that exist at this point in the chain; a table
    -- created by a later migration is locked down there instead.
    IF to_regclass(format('public.%I', t)) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon, authenticated', t);
    END IF;
  END LOOP;
END $$;