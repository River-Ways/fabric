-- Include server-side edge-function failures (lead capture, auth edge and pager)
-- in the existing threshold-to-incident pipeline. The scheduled evaluator and
-- on-call pager then deliver the configured P1 notifications.
INSERT INTO public.platform_alert_thresholds (key, display_name, system, metric, warning_value, critical_value)
VALUES ('edge-function.failure_count_15m', 'Edge function failures (15 min window)', 'automations', 'error_count_5m', 1, 5)
ON CONFLICT (key) DO UPDATE SET warning_value = LEAST(COALESCE(platform_alert_thresholds.warning_value, 1), 1), critical_value = LEAST(COALESCE(platform_alert_thresholds.critical_value, 5), 5), updated_at = now();

-- One failure is visible as a warning; repeated failures page the on-call at five.
UPDATE public.platform_alert_thresholds
SET warning_value = LEAST(COALESCE(warning_value, 1), 1),
    critical_value = LEAST(COALESCE(critical_value, 5), 5),
    updated_at = now()
WHERE key IN ('auth.failure_count_5m', 'webhook.failure_count_15m');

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
      ELSIF v_threshold.key LIKE 'edge-function.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'edge-function' AND severity IN ('error','critical')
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
        IF v_existing IS NULL THEN
          SELECT array_agg(DISTINCT business_id) INTO v_affected_ids
            FROM platform_error_events
            WHERE business_id IS NOT NULL
              AND severity IN ('error','critical')
              AND captured_at > now() - interval '15 minutes';
          INSERT INTO platform_incidents
            (trigger_key, severity, title, summary, affected_business_count, affected_business_ids)
          VALUES
            (v_threshold.key, v_severity,
             v_threshold.display_name,
             v_count || ' events in window',
             COALESCE(array_length(v_affected_ids, 1), 0),
             COALESCE(v_affected_ids, ARRAY[]::uuid[]));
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
