-- Ads Gate Criterion 6: turn critical customer-flow failures into
-- platform incidents and make the incident evaluator actually scheduled.
-- All event payloads are PII-free; detailed tenant investigation remains
-- behind the existing audited platform-ops RPC.

INSERT INTO public.platform_alert_thresholds
  (key, display_name, system, metric, warning_value, critical_value, enabled)
VALUES
  ('payments.failure_count_5m', 'Payment failures (5 min window)', 'payments', 'error_count_5m', 1, 5, TRUE)
ON CONFLICT (key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.evaluate_platform_alerts()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions, auth, storage, pg_temp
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
      ELSIF v_threshold.key LIKE 'payments.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source_detail = 'payments.transaction_failed'
            AND severity IN ('error','critical')
            AND captured_at > now() - interval '5 minutes';
      ELSIF v_threshold.key LIKE 'webhook.%' THEN
        SELECT count(*) INTO v_count FROM platform_error_events
          WHERE source = 'webhook' AND severity IN ('error','critical')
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
              AND captured_at > now() - CASE
                WHEN v_threshold.key LIKE 'payments.%'
                  OR v_threshold.key LIKE 'frontend.%'
                  OR v_threshold.key LIKE 'auth.%'
                  THEN interval '5 minutes'
                ELSE interval '15 minutes'
              END
              AND (
                (v_threshold.key LIKE 'payments.%' AND source_detail = 'payments.transaction_failed')
                OR (v_threshold.key LIKE 'frontend.%' AND source = 'frontend')
                OR (v_threshold.key LIKE 'auth.%' AND source = 'auth')
                OR (v_threshold.key LIKE 'automation.%' AND source = 'automation')
                OR (v_threshold.key LIKE 'webhook.%' AND source = 'webhook')
                OR (v_threshold.key LIKE 'onboarding.%' AND source_detail ILIKE '%onboarding%')
              );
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

-- Correct the original migration's pg_cron schema path. Supabase installs
-- pg_cron in schema "cron", not "extensions.cron".
DO $cron$
BEGIN
  IF to_regclass('cron.job') IS NOT NULL THEN
    PERFORM cron.unschedule('avenize-platform-alerts');
    PERFORM cron.schedule(
      'avenize-platform-alerts',
      '*/3 * * * *',
      'SELECT public.evaluate_platform_alerts();'
    );
    IF NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'avenize-platform-alerts') THEN
      RAISE EXCEPTION 'platform alert evaluator cron job was not registered';
    END IF;
  ELSE
    RAISE NOTICE 'pg_cron is not installed; platform alerts require a scheduled evaluator';
  END IF;
END
$cron$;

CREATE OR REPLACE FUNCTION public.queue_payment_lifecycle_email()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_recipient text;
  v_template text;
  v_amount text;
BEGIN
  IF new.status = old.status THEN RETURN new; END IF;
  IF new.status NOT IN ('success', 'failed') THEN RETURN new; END IF;

  -- Record a platform alert before attempting customer email delivery. The
  -- nested blocks keep telemetry, alert evaluation, and email delivery
  -- independent: a failure in one must not roll back the payment transition
  -- or suppress the other paths.
  IF new.status = 'failed' THEN
    BEGIN
      INSERT INTO public.platform_error_events
        (source, source_detail, severity, message, business_id, client_event_id)
      VALUES
        ('webhook', 'payments.transaction_failed', 'error',
         'A payment transaction failed', new.business_id, new.id)
      ON CONFLICT (client_event_id) WHERE client_event_id IS NOT NULL
      DO NOTHING;
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;

    BEGIN
      PERFORM public.evaluate_platform_alerts();
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
  END IF;

  v_template := CASE WHEN new.status = 'success' THEN 'payment_receipt' ELSE 'payment_failed' END;
  v_amount := coalesce(
    to_char(coalesce(new.amount_cents, 0) / 100.0, 'FM999,999,990.00') || ' ' || new.currency,
    new.currency
  );

  SELECT s.email INTO v_recipient
    FROM public.staff s
   WHERE s.business_id = new.business_id
     AND s.user_id = new.user_id
     AND s.email IS NOT NULL
   LIMIT 1;

  IF v_recipient IS NULL THEN
    SELECT s.email INTO v_recipient
      FROM public.staff s
     WHERE s.business_id = new.business_id
       AND s.role = 'owner'
       AND s.active
       AND s.email IS NOT NULL
     ORDER BY s.created_at
     LIMIT 1;
  END IF;

  BEGIN
    PERFORM public.queue_email(
      new.business_id,
      v_template,
      v_recipient,
      jsonb_build_object(
        'amount', v_amount,
        'plan_name', coalesce(new.plan_code, 'plan'),
        'billing_cycle', coalesce(new.billing_cycle, ''),
        'reference', new.provider_reference,
        'app_url', 'https://app.avenize.com/app/settings/subscription'
      ),
      new.user_id
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN new;
EXCEPTION WHEN OTHERS THEN
  RETURN new;
END;
$$;



-- Keep the lightweight overview aggregate-only. Detailed failure events are
-- available only through the sanitised riverways_error_center RPC below.
CREATE OR REPLACE FUNCTION public.riverways_admin_overview()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_total INTEGER := 0;
  v_healthy INTEGER := 0;
  v_degraded INTEGER := 0;
  v_failed INTEGER := 0;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object('authorized', FALSE);
  END IF;

  SELECT
    count(*)::INTEGER,
    count(*) FILTER (WHERE status = 'ok')::INTEGER,
    count(*) FILTER (WHERE status NOT IN ('ok', 'failed'))::INTEGER,
    count(*) FILTER (WHERE status = 'failed')::INTEGER
  INTO v_total, v_healthy, v_degraded, v_failed
  FROM public.platform_integration_status;

  RETURN jsonb_build_object(
    'authorized', TRUE,
    'generated_at', now(),
    'businesses', (SELECT count(*) FROM public.businesses),
    'staff', (SELECT count(*) FROM public.staff WHERE active),
    'integrations_ok', v_healthy,
    'integrations_total', v_total,
    'open_incidents', (SELECT count(*) FROM public.platform_incidents WHERE closed_at IS NULL),
    'dependencies', jsonb_build_object(
      'total', v_total,
      'healthy', v_healthy,
      'degraded', v_degraded,
      'failed', v_failed
    )
  );
END
$$;

REVOKE ALL ON FUNCTION public.riverways_admin_overview() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_admin_overview() TO authenticated;

-- The existing Riverways Admin Errors tab is the alert destination.
-- Return only structural incident/error metadata; never expose error messages,
-- stack traces, business IDs, or affected-business ID arrays through this RPC.
CREATE OR REPLACE FUNCTION public.riverways_error_center()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $
DECLARE
  v_incidents JSONB := '[]'::JSONB;
  v_recent JSONB := '[]'::JSONB;
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN jsonb_build_object('authorized', FALSE, 'incidents', '[]'::jsonb, 'recent_errors', '[]'::jsonb);
  END IF;

  SELECT COALESCE(jsonb_agg(t), '[]'::jsonb)
    INTO v_incidents
    FROM (
      SELECT id, title, status, severity,
             opened_at AS created_at, closed_at AS resolved_at
        FROM public.platform_incidents
       ORDER BY opened_at DESC
       LIMIT 50
    ) t;

  SELECT COALESCE(jsonb_agg(t), '[]'::jsonb)
    INTO v_recent
    FROM (
      SELECT id, source,
             CASE WHEN source_detail ~ '^[A-Za-z0-9_.:-]{1,80}
        FROM public.platform_error_events
       ORDER BY captured_at DESC
       LIMIT 50
    ) t;

  RETURN jsonb_build_object(
    'authorized', TRUE,
    'incidents', v_incidents,
    'recent_errors', v_recent
  );
END
$;

REVOKE ALL ON FUNCTION public.riverways_error_center() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_error_center() TO authenticated;

NOTIFY pgrst, 'reload schema';
 THEN source_detail ELSE 'other' END AS source_detail,
             severity, captured_at, resolved_at
        FROM public.platform_error_events
       ORDER BY captured_at DESC
       LIMIT 50
    ) t;

  RETURN jsonb_build_object(
    'authorized', TRUE,
    'incidents', v_incidents,
    'recent_errors', v_recent
  );
END
$;

REVOKE ALL ON FUNCTION public.riverways_error_center() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_error_center() TO authenticated;

NOTIFY pgrst, 'reload schema';
