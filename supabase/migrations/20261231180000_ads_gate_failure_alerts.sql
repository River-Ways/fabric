-- Restore the platform operations alert path and emit incidents for
-- signup, lead-capture, and payment failures. All direct table access remains
-- restricted to platform administrators.

REVOKE ALL ON FUNCTION public.platform_ops() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.platform_ops() TO authenticated;

REVOKE ALL ON FUNCTION public.log_platform_error(text, text, text, text, uuid, text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_platform_error(text, text, text, text, uuid, text, uuid) TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.record_integration_check(text, text, text, integer) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_integration_check(text, text, text, integer) TO service_role;

REVOKE ALL ON FUNCTION public.evaluate_platform_alerts() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.evaluate_platform_alerts() TO service_role;

-- The RPC performs an explicit platform-admin check; table access remains RLS
-- restricted and read-only for platform admins.
GRANT SELECT ON TABLE public.platform_error_events, public.platform_incidents, public.platform_integration_status TO authenticated;

DROP POLICY IF EXISTS platform_error_events_admin_select ON public.platform_error_events;
CREATE POLICY platform_error_events_admin_select
  ON public.platform_error_events FOR SELECT TO authenticated
  USING (public.is_platform_admin());

DROP POLICY IF EXISTS platform_incidents_admin_select ON public.platform_incidents;
CREATE POLICY platform_incidents_admin_select
  ON public.platform_incidents FOR SELECT TO authenticated
  USING (public.is_platform_admin());

DROP POLICY IF EXISTS platform_integration_status_admin_select ON public.platform_integration_status;
CREATE POLICY platform_integration_status_admin_select
  ON public.platform_integration_status FOR SELECT TO authenticated
  USING (public.is_platform_admin());

-- Publish incident and status changes to authorized platform-operations clients.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'platform_incidents') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.platform_incidents;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'platform_error_events') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.platform_error_events;
    END IF;
    IF NOT EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'platform_integration_status') THEN
      ALTER PUBLICATION supabase_realtime ADD TABLE public.platform_integration_status;
    END IF;
  END IF;
END;
$$;

INSERT INTO public.platform_alert_thresholds
  (key, display_name, system, metric, warning_value, critical_value, enabled)
VALUES
  ('signup.failure_count_5m', 'Signup service failures', 'auth', 'error_count_5m', 1, 5, TRUE),
  ('lead.failure_count_15m', 'Lead capture failures', 'onboarding', 'error_count_5m', 1, 5, TRUE),
  ('payment.failure_count_15m', 'Payment failures', 'payments', 'error_count_5m', 1, 5, TRUE)
ON CONFLICT (key) DO UPDATE SET
  display_name = EXCLUDED.display_name,
  system = EXCLUDED.system,
  metric = EXCLUDED.metric,
  warning_value = EXCLUDED.warning_value,
  critical_value = EXCLUDED.critical_value,
  enabled = TRUE;

CREATE OR REPLACE FUNCTION public.evaluate_platform_alerts()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_threshold record;
  v_count integer;
  v_severity text;
  v_existing uuid;
  v_affected_ids uuid[];
BEGIN
  -- 1. Integration consecutive-failure thresholds.
  FOR v_threshold IN
    SELECT t.key, t.display_name, t.system, t.metric,
           t.warning_value, t.critical_value, i.integration
    FROM platform_alert_thresholds t
    JOIN platform_integration_status i
      ON i.integration = split_part(t.key, '.', 1)
    WHERE t.enabled AND t.metric = 'consecutive_failures'
  LOOP
    BEGIN
      SELECT consecutive_failures INTO v_count
        FROM platform_integration_status WHERE integration = v_threshold.integration;
      v_severity := CASE
        WHEN v_count >= COALESCE(v_threshold.critical_value, 999999) THEN 'critical'
        WHEN v_count >= COALESCE(v_threshold.warning_value, 999999) THEN 'warning'
        ELSE NULL
      END;
      IF v_severity IS NOT NULL THEN
        SELECT id INTO v_existing FROM platform_incidents
          WHERE trigger_key = v_threshold.key AND status IN ('open','investigating')
          LIMIT 1;
        IF v_existing IS NULL THEN
          INSERT INTO platform_incidents
            (trigger_key, severity, title, summary, affected_business_count)
          VALUES
            (v_threshold.key, v_severity,
             v_threshold.display_name || ' degraded',
             COALESCE(v_count,0) || ' consecutive failures on ' || v_threshold.integration,
             0);
        END IF;
      ELSE
        -- Condition cleared: auto-resolve any open incident for this key.
        UPDATE platform_incidents SET status = 'resolved',
          closed_at = now(), closed_by = 'system',
          resolution_notes = COALESCE(resolution_notes, 'Auto-resolved: condition cleared')
          WHERE trigger_key = v_threshold.key AND status IN ('open','investigating');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      -- Best-effort per rule: a failure here never aborts the batch.
      CONTINUE;
    END;
  END LOOP;

  -- 2. Rolling error-count thresholds (5m / 15m windows).
  FOR v_threshold IN
    SELECT key, display_name, system, metric, warning_value, critical_value
    FROM platform_alert_thresholds
    WHERE enabled AND metric = 'error_count_5m'
  LOOP
    BEGIN
      v_count := 0;
      -- Parse the source/system from the key. Keys are like
      -- 'frontend.error_count_5m', 'auth.failure_count_5m',
      -- 'automation.failure_count_15m', 'webhook.failure_count_15m',
      -- 'onboarding.failure_count_15m'.
      IF v_threshold.key LIKE 'frontend.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source IN ('frontend') AND severity IN ('error','critical')
            AND captured_at > now() - interval '5 minutes';
      ELSIF v_threshold.key LIKE 'signup.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'auth' AND source_detail = 'signup_failed'
            AND severity IN ('error','critical')
            AND captured_at > now() - interval '5 minutes';
      ELSIF v_threshold.key LIKE 'auth.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'auth' AND severity IN ('error','critical')
            AND captured_at > now() - interval '5 minutes';
      ELSIF v_threshold.key LIKE 'automation.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'automation' AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes';
      ELSIF v_threshold.key LIKE 'webhook.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'webhook' AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes';
      ELSIF v_threshold.key LIKE 'payment.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'webhook' AND source_detail = 'payment_failed'
            AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes';
      ELSIF v_threshold.key LIKE 'lead.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'edge-function' AND source_detail = 'lead_capture_failed'
            AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes';
      ELSIF v_threshold.key LIKE 'onboarding.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source_detail ILIKE '%onboarding%' AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes';
      END IF;

      v_severity := CASE
        WHEN v_count >= COALESCE(v_threshold.critical_value, 999999) THEN 'critical'
        WHEN v_count >= COALESCE(v_threshold.warning_value, 999999) THEN 'warning'
        ELSE NULL
      END;
      IF v_severity IS NOT NULL THEN
        SELECT id INTO v_existing FROM platform_incidents
          WHERE trigger_key = v_threshold.key AND status IN ('open','investigating')
          LIMIT 1;
        SELECT array_agg(DISTINCT business_id) INTO v_affected_ids
          FROM platform_error_events
          WHERE business_id IS NOT NULL
            AND severity IN ('error','critical')
            AND captured_at > now() - interval '15 minutes'
            AND (
              (v_threshold.key LIKE 'signup.%' AND source = 'auth' AND source_detail = 'signup_failed')
              OR (v_threshold.key LIKE 'lead.%' AND source = 'edge-function' AND source_detail = 'lead_capture_failed')
              OR (v_threshold.key LIKE 'payment.%' AND source = 'webhook' AND source_detail = 'payment_failed')
              OR (v_threshold.key NOT LIKE 'signup.%' AND v_threshold.key NOT LIKE 'lead.%' AND v_threshold.key NOT LIKE 'payment.%')
            );
        IF v_existing IS NULL THEN
          INSERT INTO platform_incidents
            (trigger_key, severity, title, summary, affected_business_count, affected_business_ids)
          VALUES
            (v_threshold.key, v_severity,
             v_threshold.display_name,
             v_count || ' events in window',
             COALESCE(array_length(v_affected_ids, 1), 0),
             COALESCE(v_affected_ids, ARRAY[]::uuid[]));
        ELSE
          UPDATE platform_incidents
          SET severity = CASE WHEN severity = 'critical' THEN 'critical' ELSE v_severity END,
              title = v_threshold.display_name,
              summary = v_count || ' events in window',
              affected_business_count = COALESCE(array_length(v_affected_ids, 1), 0),
              affected_business_ids = COALESCE(v_affected_ids, ARRAY[]::uuid[])
          WHERE id = v_existing;
        END IF;
      ELSE
        UPDATE platform_incidents SET status = 'resolved',
          closed_at = now(), closed_by = 'system',
          resolution_notes = COALESCE(resolution_notes, 'Auto-resolved: error rate returned to normal')
          WHERE trigger_key = v_threshold.key AND status IN ('open','investigating');
      END IF;
    EXCEPTION WHEN OTHERS THEN
      CONTINUE;
    END;
  END LOOP;
END;
$$;


REVOKE ALL ON FUNCTION public.evaluate_platform_alerts() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.evaluate_platform_alerts() TO service_role;

-- A failed provider transaction becomes a platform error event. The event is
-- evaluated by the one-minute cron job; no network call is made in the trigger.
CREATE OR REPLACE FUNCTION public.capture_payment_failure_platform_alert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'failed'
     AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM NEW.status) THEN
    PERFORM public.log_platform_error(
      'webhook',
      'error',
      'A payment transaction failed',
      'payment_failed',
      NEW.business_id,
      NULL,
      NEW.id
    );
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.capture_payment_failure_platform_alert() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_payment_failure_platform_alert ON public.payment_transactions;
CREATE TRIGGER trg_payment_failure_platform_alert
  AFTER INSERT OR UPDATE OF status ON public.payment_transactions
  FOR EACH ROW
  EXECUTE FUNCTION public.capture_payment_failure_platform_alert();

-- The previous intended cron job is absent in production. Recreate it
-- idempotently so newly logged failures become visible incidents within a minute.
DO $$
DECLARE
  v_job RECORD;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    FOR v_job IN SELECT jobid FROM cron.job WHERE jobname = 'avenize-evaluate-platform-alerts' LOOP
      PERFORM cron.unschedule(v_job.jobid);
    END LOOP;
    PERFORM cron.schedule(
      'avenize-evaluate-platform-alerts',
      '* * * * *',
      'SELECT public.evaluate_platform_alerts();'
    );
  END IF;
END;
$$;
