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


-- Use a private, stable Vault key for IP pseudonyms. Never fall back to an
-- unkeyed digest: it is enumerable and does not protect client IP addresses.
DO $public_ip_hash_secret$
DECLARE
  v_random_key BYTEA;
BEGIN
  IF to_regclass('vault.decrypted_secrets') IS NULL
     OR to_regprocedure('vault.create_secret(text,text,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'Supabase Vault is required for public IP pseudonymisation';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets
    WHERE name = 'avenize_public_ip_hash_key'
  ) THEN
    IF to_regprocedure('extensions.gen_random_bytes(integer)') IS NOT NULL THEN
      EXECUTE 'SELECT extensions.gen_random_bytes(32)' INTO v_random_key;
    ELSIF to_regprocedure('public.gen_random_bytes(integer)') IS NOT NULL THEN
      EXECUTE 'SELECT public.gen_random_bytes(32)' INTO v_random_key;
    ELSE
      RAISE EXCEPTION 'pgcrypto gen_random_bytes is required for the public IP HMAC key';
    END IF;

    PERFORM vault.create_secret(
      encode(v_random_key, 'hex'),
      'avenize_public_ip_hash_key',
      'HMAC key for public lead and platform failure IP pseudonyms',
      NULL
    );
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM vault.decrypted_secrets
    WHERE name = 'avenize_public_ip_hash_key'
      AND length(decrypted_secret) >= 64
  ) THEN
    RAISE EXCEPTION 'Supabase Vault public IP hash key is missing or invalid';
  END IF;
END
$public_ip_hash_secret$;

CREATE OR REPLACE FUNCTION public.public_ip_hmac(p_ip TEXT)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, vault, pg_temp
AS $$
DECLARE
  v_ip_key TEXT;
BEGIN
  IF p_ip IS NULL OR btrim(p_ip) = '' THEN
    RAISE EXCEPTION 'IP address unavailable for pseudonymisation';
  END IF;

  SELECT decrypted_secret
    INTO v_ip_key
    FROM vault.decrypted_secrets
   WHERE name = 'avenize_public_ip_hash_key'
   LIMIT 1;

  IF v_ip_key IS NULL OR length(v_ip_key) < 64 THEN
    RAISE EXCEPTION 'Public IP pseudonymisation key unavailable';
  END IF;

  RETURN encode(hmac(p_ip, v_ip_key, 'sha256'), 'hex');
END
$$;

REVOKE ALL ON FUNCTION public.public_ip_hmac(TEXT) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.log_public_platform_failure(
  p_event TEXT,
  p_client_event_id UUID DEFAULT gen_random_uuid()
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $fn$
DECLARE
  v_headers JSONB;
  v_ip TEXT;
  v_ip_hash TEXT;
  v_source_detail TEXT;
  v_message TEXT;
  v_rl RECORD;
BEGIN
  IF p_event IS NULL OR p_event NOT IN ('signup', 'lead_capture') THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'INVALID_EVENT');
  END IF;

  BEGIN
    v_headers := NULLIF(current_setting('request.headers', TRUE), '')::JSONB;
  EXCEPTION WHEN OTHERS THEN
    v_headers := NULL;
  END;

  v_ip := COALESCE(
    NULLIF(TRIM(SPLIT_PART(COALESCE(v_headers->>'x-forwarded-for', ''), ',', 1)), ''),
    NULLIF(TRIM(COALESCE(v_headers->>'x-real-ip', '')), ''),
    'unknown'
  );
  v_ip_hash := public.public_ip_hmac(v_ip);

  DELETE FROM public.auth_rate_limits
   WHERE action = 'public_platform_failure'
     AND last_attempted_at < now() - INTERVAL '1 day'
     AND (locked_until IS NULL OR locked_until < now());

  SELECT * INTO v_rl
    FROM public.consume_public_form_rate_limit(
      'public_failure:' || v_ip_hash,
      'public_platform_failure',
      10,
      3600,
      3600
    );

  IF NOT v_rl.allowed THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'RATE_LIMITED', 'retry_after', v_rl.retry_after);
  END IF;

  v_source_detail := CASE p_event
    WHEN 'signup' THEN 'onboarding.signup'
    ELSE 'onboarding.lead_capture'
  END;
  v_message := CASE p_event
    WHEN 'signup' THEN 'A signup request failed at the authentication boundary'
    ELSE 'A public lead submission failed at the intake boundary'
  END;

  INSERT INTO public.platform_error_events
    (source, source_detail, severity, message, client_event_id)
  VALUES
    ('frontend', v_source_detail, 'error', v_message, COALESCE(p_client_event_id, gen_random_uuid()))
  ON CONFLICT (client_event_id) WHERE client_event_id IS NOT NULL
  DO NOTHING;

  -- Open an incident immediately; the scheduled evaluator remains the
  -- reconciliation/auto-resolution path.
  BEGIN
    PERFORM public.evaluate_platform_alerts();
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN jsonb_build_object('ok', TRUE);
EXCEPTION WHEN OTHERS THEN
  RETURN jsonb_build_object('ok', FALSE, 'error', 'UNAVAILABLE');
END
$fn$;

REVOKE ALL ON FUNCTION public.log_public_platform_failure(TEXT, UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.log_public_platform_failure(TEXT, UUID) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.submit_public_lead(p_payload JSONB)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $fn$
DECLARE
  v_dest UUID;
  v_accepts BOOLEAN;
  v_consent_version TEXT;
  v_honeypot TEXT;
  v_name TEXT;
  v_company TEXT;
  v_email TEXT;
  v_phone TEXT;
  v_message TEXT;
  v_interest TEXT;
  v_source TEXT;
  v_referrer TEXT;
  v_landing TEXT;
  v_utm_source TEXT;
  v_utm_medium TEXT;
  v_utm_campaign TEXT;
  v_utm_term TEXT;
  v_utm_content TEXT;
  v_opt_in BOOLEAN;
  v_user_agent TEXT;
  v_ip TEXT;
  v_ip_hash TEXT;
  v_lead_id UUID;
  v_rl RECORD;
  v_headers JSONB;
BEGIN
  SELECT destination_business_id, accepts_leads, consent_text_version
    INTO v_dest, v_accepts, v_consent_version
    FROM public.platform_lead_routing
   WHERE id = 'marketing';

  IF NOT FOUND OR v_accepts IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'LEAD_INTAKE_CLOSED'
      USING ERRCODE = 'P0001',
            HINT = 'Public enquiry intake is not accepting submissions.';
  END IF;

  -- Honeypot: a bot fills a field a human never sees. Accept silently and
  -- store nothing, so the bot cannot tell it was filtered.
  v_honeypot := LEFT(TRIM(COALESCE(p_payload->>'company_website', '')), 200);
  IF v_honeypot <> '' THEN
    RETURN jsonb_build_object('ok', TRUE, 'accepted', FALSE);
  END IF;

  v_name := LEFT(TRIM(COALESCE(p_payload->>'full_name', '')), 120);
  v_email := LOWER(LEFT(TRIM(COALESCE(p_payload->>'email', '')), 254));
  v_company := LEFT(TRIM(COALESCE(p_payload->>'company_name', '')), 160);
  v_phone := LEFT(TRIM(COALESCE(p_payload->>'phone', '')), 40);
  v_message := LEFT(TRIM(COALESCE(p_payload->>'message', '')), 4000);
  v_interest := LOWER(LEFT(TRIM(COALESCE(p_payload->>'interested_in', 'other')), 40));
  v_source := LEFT(TRIM(COALESCE(p_payload->>'source', 'website')), 64);
  v_referrer := LEFT(TRIM(COALESCE(p_payload->>'referrer', '')), 500);
  v_landing := LEFT(TRIM(COALESCE(p_payload->>'landing_path', '')), 500);
  v_utm_source := LEFT(TRIM(COALESCE(p_payload->>'utm_source', '')), 200);
  v_utm_medium := LEFT(TRIM(COALESCE(p_payload->>'utm_medium', '')), 200);
  v_utm_campaign := LEFT(TRIM(COALESCE(p_payload->>'utm_campaign', '')), 200);
  v_utm_term := LEFT(TRIM(COALESCE(p_payload->>'utm_term', '')), 200);
  v_utm_content := LEFT(TRIM(COALESCE(p_payload->>'utm_content', '')), 200);
  v_user_agent := LEFT(TRIM(COALESCE(p_payload->>'user_agent', '')), 500);
  v_opt_in := CASE LOWER(COALESCE(p_payload->>'marketing_opt_in', 'false'))
                WHEN 'true' THEN TRUE
                WHEN 't' THEN TRUE
                WHEN '1' THEN TRUE
                WHEN 'yes' THEN TRUE
                ELSE FALSE
              END;

  IF v_name = '' OR v_email = '' THEN
    RAISE EXCEPTION 'LEAD_INVALID' USING ERRCODE = 'P0001',
      HINT = 'A name and an email address are required.';
  END IF;

  IF v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[a-z]{2,}$' THEN
    RAISE EXCEPTION 'LEAD_INVALID_EMAIL' USING ERRCODE = 'P0001',
      HINT = 'The email address is not valid.';
  END IF;

  IF v_interest NOT IN ('crm', 'finance', 'projects', 'hr', 'full', 'other') THEN
    v_interest := 'other';
  END IF;

  IF v_source = '' THEN
    v_source := 'website';
  END IF;

  -- Per-address limit protects a real person from being flooded and blocks
  -- single-address spam. The per-IP limit needs request headers, which exist
  -- behind Supabase PostgREST and are absent in a bare database.
  -- Retention: a counter row is only useful while its window is live. Without
  -- this, every address that ever submitted leaves a permanent row (including
  -- the IP pseudonym), which turns a rate limiter into a long-term visitor log.
  -- It runs here, not in the limiter, so retention does not depend on whether
  -- the request happened to carry an address header.
  DELETE FROM public.auth_rate_limits
   WHERE action IN ('public_lead_email', 'public_lead_ip', 'public_platform_failure')
     AND last_attempted_at < now() - INTERVAL '1 day'
     AND (locked_until IS NULL OR locked_until < now());

  SELECT * INTO v_rl FROM public.consume_public_form_rate_limit('email:' || v_email, 'public_lead_email', 3, 3600, 3600);
  IF NOT v_rl.allowed THEN
    RETURN jsonb_build_object('ok', FALSE, 'error', 'LEAD_RATE_LIMITED', 'retry_after', v_rl.retry_after);
  END IF;

  BEGIN
    v_headers := NULLIF(current_setting('request.headers', TRUE), '')::JSONB;
  EXCEPTION WHEN OTHERS THEN
    v_headers := NULL;
  END;

  IF v_headers IS NOT NULL THEN
    v_ip := NULLIF(TRIM(SPLIT_PART(COALESCE(v_headers->>'x-forwarded-for', ''), ',', 1)), '');
    IF v_ip IS NOT NULL AND v_ip <> '' THEN
      -- Always use Vault-backed HMAC. The helper raises if the key is missing;
      -- never fall back to an enumerable, unkeyed IP digest.
      v_ip_hash := public.public_ip_hmac(v_ip);
      SELECT * INTO v_rl FROM public.consume_public_form_rate_limit('ip:' || v_ip_hash, 'public_lead_ip', 10, 3600, 3600);
      IF NOT v_rl.allowed THEN
        RETURN jsonb_build_object('ok', FALSE, 'error', 'LEAD_RATE_LIMITED', 'retry_after', v_rl.retry_after);
      END IF;
    END IF;
  END IF;

  INSERT INTO public.leads (
    business_id, full_name, company_name, email, phone, message,
    interested_in, source, referrer,
    utm_source, utm_medium, utm_campaign, utm_term, utm_content,
    landing_path, marketing_opt_in, metadata
  ) VALUES (
    v_dest, v_name, NULLIF(v_company, ''), v_email, NULLIF(v_phone, ''), NULLIF(v_message, ''),
    v_interest, v_source, NULLIF(v_referrer, ''),
    NULLIF(v_utm_source, ''), NULLIF(v_utm_medium, ''), NULLIF(v_utm_campaign, ''),
    NULLIF(v_utm_term, ''), NULLIF(v_utm_content, ''),
    NULLIF(v_landing, ''), v_opt_in,
    jsonb_strip_nulls(jsonb_build_object(
      'intake', 'public_form',
      'consent_text_version', v_consent_version,
      'user_agent', NULLIF(v_user_agent, '')
    ))
  )
  RETURNING id INTO v_lead_id;

  IF v_opt_in THEN
    INSERT INTO public.marketing_consent_events (
      email, business_id, lead_id, purpose, status, consent_text_version, source
    ) VALUES (
      v_email, v_dest, v_lead_id, 'marketing_email', 'granted', v_consent_version, v_source
    );
  END IF;

  RETURN jsonb_build_object(
    'ok', TRUE,
    'accepted', TRUE,
    'lead_id', v_lead_id,
    'routed', v_dest IS NOT NULL
  );
EXCEPTION
  WHEN SQLSTATE 'P0001' THEN
    RAISE;
  WHEN OTHERS THEN
    BEGIN
      PERFORM public.log_public_platform_failure('lead_capture', gen_random_uuid());
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;
    RETURN jsonb_build_object('ok', FALSE, 'error', 'LEAD_INTAKE_UNAVAILABLE');
END
$fn$;

REVOKE ALL ON FUNCTION public.submit_public_lead(JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_public_lead(JSONB) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
