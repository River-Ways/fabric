-- Red-team hardening: internal tables are database/service-role infrastructure, not public API contracts.
-- Guarded with to_regclass: `integrity_dependencies` is named here but is not
-- created by any migration, so an unguarded REVOKE aborted the file and none of
-- the other 26 tables were locked down. Same fail-closed pattern as
-- 20260909230100_production_internal_rls_surface_hardening.sql.
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['auth_rate_limits','autonomy_actions','avenize_feature_contracts','business_email_domains','email_events','governance_audit_log','governance_events','governance_incidents','governance_reports','human_decisions','integrity_dependencies','intelligence_notification_log','payment_webhook_events','plan_pricing','platform_alert_thresholds','platform_error_events','platform_incident_investigations','platform_incidents','platform_integration_status','platform_oncall_contacts','platform_pages','platform_payment_instructions','report_filters','report_snapshots','transactional_email_templates','webauthn_challenges','webhook_logs'] LOOP
    IF to_regclass('public.' || t) IS NOT NULL THEN
      EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon, authenticated',t);
    END IF;
  END LOOP;
END $$;