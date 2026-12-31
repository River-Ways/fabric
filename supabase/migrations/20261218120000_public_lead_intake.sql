-- ============================================================================
-- PUBLIC MARKETING LEAD INTAKE
--
-- The public enquiry form inserted directly into public.leads as `anon`.
-- Production has since revoked anon INSERT and requires a non-null
-- business_id, so every public submission fails and no enquiry is stored.
-- Direct public inserts were also unsafe: the caller chose the tenant, there
-- was no abuse control, and marketing consent was not auditable.
--
-- This migration makes the public path a single server-side entry point:
--   * submit_public_lead()      - the only public writer, validated + limited
--   * platform_lead_routing     - destination resolved server-side
--   * marketing_consent_events  - auditable grant record with text version
--   * platform_marketing_leads()- platform-admin read path for unrouted leads
--
-- CLIENT IP ADDRESSES ARE PSEUDONYMOUS, NOT ANONYMOUS
-- The limiter needs a stable key per source address, so the address is reduced
-- to a digest before it is stored. A digest of an IPv4 address is reversible by
-- enumeration (the space is ~4.3 billion), so it is personal data that must be
-- handled as such:
--   * keyed when `app.settings.ip_hash_key` is configured (HMAC-SHA256);
--   * never copied onto the lead record, so it cannot follow the enquiry into a
--     tenant workspace or an export;
--   * purged once its window has passed (rows older than a day are deleted by
--     the limiter itself), so the table holds no long-term visitor log;
--   * readable by no client role - auth_rate_limits is RLS-deny-all and the
--     limiter is revoked from anon and authenticated.
--
-- Idempotent: safe to re-apply.
-- ============================================================================


-- 1. Reconcile lead columns the canonical schema declares but a live
--    hand-built table may lack (migration 041 defines the utm_* trio).
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS utm_source TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS utm_medium TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS utm_campaign TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS utm_term TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS utm_content TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS landing_path TEXT;
ALTER TABLE public.leads ADD COLUMN IF NOT EXISTS marketing_opt_in BOOLEAN NOT NULL DEFAULT FALSE;

-- 2. Routing configuration. One row, written by the service role only.
--    destination_business_id NULL means "platform inbox" (platform admins).
CREATE TABLE IF NOT EXISTS public.platform_lead_routing (
  id TEXT PRIMARY KEY,
  destination_business_id UUID REFERENCES public.businesses(id) ON DELETE SET NULL,
  accepts_leads BOOLEAN NOT NULL DEFAULT TRUE,
  consent_text_version TEXT NOT NULL DEFAULT '2026-12-18',
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT platform_lead_routing_singleton CHECK (id = 'marketing')
);

INSERT INTO public.platform_lead_routing (id) VALUES ('marketing')
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.platform_lead_routing ENABLE ROW LEVEL SECURITY;

DO $routing$
BEGIN
  -- No client role may read or write routing: destination selection is a
  -- server decision, and a readable config invites tenant-targeting attempts.
  EXECUTE 'REVOKE ALL ON TABLE public.platform_lead_routing FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.platform_lead_routing FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.platform_lead_routing FROM authenticated';
  END IF;
END
$routing$;

-- 3. Marketing consent ledger.
--    Capture metadata alone is not a consent record: this table holds the
--    grant event, the consent text version and its source.
CREATE TABLE IF NOT EXISTS public.marketing_consent_events (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  email TEXT NOT NULL,
  business_id UUID REFERENCES public.businesses(id) ON DELETE SET NULL,
  lead_id UUID REFERENCES public.leads(id) ON DELETE SET NULL,
  purpose TEXT NOT NULL DEFAULT 'marketing_email',
  status TEXT NOT NULL CHECK (status IN ('granted', 'withdrawn')),
  consent_text_version TEXT NOT NULL,
  source TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_marketing_consent_email
  ON public.marketing_consent_events (email, created_at DESC);

ALTER TABLE public.marketing_consent_events ENABLE ROW LEVEL SECURITY;

DO $consent$
BEGIN
  EXECUTE 'REVOKE ALL ON TABLE public.marketing_consent_events FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.marketing_consent_events FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.marketing_consent_events FROM authenticated';
    EXECUTE 'GRANT SELECT ON TABLE public.marketing_consent_events TO authenticated';
  END IF;

  -- Members read consent records for their own business only.
  IF to_regprocedure('public.get_current_staff()') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS marketing_consent_events_business_select ON public.marketing_consent_events';
    EXECUTE 'CREATE POLICY marketing_consent_events_business_select
               ON public.marketing_consent_events FOR SELECT TO authenticated
               USING (business_id IN (SELECT business_id FROM public.get_current_staff()))';
  END IF;
END
$consent$;

-- 4. Purpose-specific rate limiter.
--    Reuses auth_rate_limits but is NOT the passkey limiter: that one accepts
--    only its own two actions and is service-role only.
CREATE OR REPLACE FUNCTION public.consume_public_form_rate_limit(
  p_identifier TEXT,
  p_action TEXT,
  p_max_attempts INTEGER DEFAULT 5,
  p_window_seconds INTEGER DEFAULT 3600,
  p_lockout_seconds INTEGER DEFAULT 3600
)
RETURNS TABLE(allowed BOOLEAN, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_now TIMESTAMPTZ := clock_timestamp();
  v_identifier TEXT := LEFT(TRIM(COALESCE(p_identifier, '')), 255);
  v_action TEXT := LOWER(TRIM(COALESCE(p_action, '')));
  v_max INTEGER := LEAST(GREATEST(COALESCE(p_max_attempts, 5), 1), 100);
  v_window INTEGER := LEAST(GREATEST(COALESCE(p_window_seconds, 3600), 60), 86400);
  v_lockout INTEGER := LEAST(GREATEST(COALESCE(p_lockout_seconds, 3600), 60), 86400);
  r RECORD;
BEGIN
  IF v_identifier = '' OR v_action NOT IN ('public_lead_email', 'public_lead_ip', 'public_platform_failure') THEN
    RETURN QUERY SELECT FALSE, v_lockout;
    RETURN;
  END IF;

  INSERT INTO public.auth_rate_limits(identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (v_identifier, v_action, 1, v_now, NULL)
  ON CONFLICT (identifier, action) DO UPDATE
  SET attempts = CASE
        WHEN auth_rate_limits.locked_until IS NOT NULL AND auth_rate_limits.locked_until > v_now
          THEN auth_rate_limits.attempts
        WHEN auth_rate_limits.last_attempted_at < v_now - (v_window || ' seconds')::INTERVAL
          THEN 1
        ELSE auth_rate_limits.attempts + 1
      END,
      last_attempted_at = v_now,
      locked_until = CASE
        WHEN auth_rate_limits.locked_until IS NOT NULL AND auth_rate_limits.locked_until > v_now
          THEN auth_rate_limits.locked_until
        WHEN auth_rate_limits.last_attempted_at < v_now - (v_window || ' seconds')::INTERVAL
          THEN NULL
        WHEN auth_rate_limits.attempts + 1 > v_max
          THEN v_now + (v_lockout || ' seconds')::INTERVAL
        ELSE NULL
      END
  RETURNING attempts, locked_until INTO r;

  IF r.locked_until IS NOT NULL AND r.locked_until > v_now THEN
    RETURN QUERY SELECT FALSE, GREATEST(1, CEIL(EXTRACT(EPOCH FROM (r.locked_until - v_now)))::INTEGER);
  ELSE
    RETURN QUERY SELECT TRUE, 0;
  END IF;
END
$fn$;

DO $rl_grants$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.consume_public_form_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER) FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.consume_public_form_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER) FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.consume_public_form_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER) FROM authenticated';
  END IF;
END
$rl_grants$;

-- 4a. Narrow public failure telemetry for signup and lead-capture outages.
--     No caller-supplied message, email, stack, tenant, or arbitrary source.
--     Only two fixed event names are accepted; the IP digest is rate-limited
--     and never written to the error event or lead record.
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
  v_ip_key TEXT;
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
  v_ip_key := NULLIF(current_setting('app.settings.ip_hash_key', TRUE), '');
  IF v_ip_key IS NOT NULL THEN
    v_ip_hash := ENCODE(HMAC(v_ip, v_ip_key, 'sha256'), 'hex');
  ELSE
    v_ip_hash := MD5(v_ip);
  END IF;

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

DO $public_failure_grants$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.log_public_platform_failure(TEXT, UUID) FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.log_public_platform_failure(TEXT, UUID) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.log_public_platform_failure(TEXT, UUID) TO authenticated';
  END IF;
END
$public_failure_grants$;

COMMENT ON FUNCTION public.log_public_platform_failure(TEXT, UUID) IS
  'Rate-limited, PII-free public failure telemetry for the fixed signup and lead_capture events only.';

-- 5. The only public writer.
--    The browser supplies an enquiry: never a tenant, never a rate-limit
--    verdict, never a consent state.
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
  v_ip_key TEXT;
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
      -- Keyed when a key is configured. An unkeyed digest of an IPv4 address is
      -- pseudonymous, not anonymous: the address space is small enough to
      -- enumerate, so the digest is reversible by anyone holding it.
      v_ip_key := NULLIF(current_setting('app.settings.ip_hash_key', TRUE), '');
      IF v_ip_key IS NOT NULL THEN
        v_ip_hash := ENCODE(HMAC(v_ip, v_ip_key, 'sha256'), 'hex');
      ELSE
        v_ip_hash := MD5(v_ip);
      END IF;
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

-- 6. Platform inbox for unrouted enquiries. A lead nobody can read is a lost
--    customer, so the platform-admin read path is part of the intake.
CREATE OR REPLACE FUNCTION public.platform_marketing_leads(
  p_days INTEGER DEFAULT 30,
  p_limit INTEGER DEFAULT 200
)
RETURNS TABLE(
  id UUID,
  full_name TEXT,
  company_name TEXT,
  email TEXT,
  phone TEXT,
  message TEXT,
  interested_in TEXT,
  source TEXT,
  status TEXT,
  marketing_opt_in BOOLEAN,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_days INTEGER := LEAST(GREATEST(COALESCE(p_days, 30), 1), 365);
  v_limit INTEGER := LEAST(GREATEST(COALESCE(p_limit, 200), 1), 1000);
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RETURN;
  END IF;

  RETURN QUERY
    SELECT l.id, l.full_name, l.company_name, l.email, l.phone, l.message,
           l.interested_in, l.source, l.status, l.marketing_opt_in, l.created_at
      FROM public.leads l
     WHERE l.business_id IS NULL
       AND l.created_at > NOW() - (v_days || ' days')::INTERVAL
     ORDER BY l.created_at DESC
     LIMIT v_limit;
END
$fn$;

DO $inbox_grants$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.platform_marketing_leads(INTEGER, INTEGER) FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.platform_marketing_leads(INTEGER, INTEGER) FROM anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.platform_marketing_leads(INTEGER, INTEGER) TO authenticated';
  END IF;
  -- Ops tooling and edge functions call the inbox as the service role.
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.platform_marketing_leads(INTEGER, INTEGER) TO service_role';
  END IF;
END
$inbox_grants$;

-- 7. Canonical leads policies.
--    The old public policy let any caller write any row. The public path is
--    now the RPC above; direct inserts are business-scoped only.
DROP POLICY IF EXISTS "leads_public_insert" ON public.leads;

DROP POLICY IF EXISTS leads_public_submit_scoped ON public.leads;
CREATE POLICY leads_public_submit_scoped
  ON public.leads FOR INSERT TO authenticated
  WITH CHECK (
    business_id IS NOT NULL
    AND business_id IN (SELECT business_id FROM public.get_current_staff())
  );

DO $anon$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'REVOKE INSERT, UPDATE, DELETE ON TABLE public.leads FROM anon';
    EXECUTE 'REVOKE SELECT ON TABLE public.leads FROM anon';
  END IF;
END
$anon$;

DO $admin_policy$
BEGIN
  IF to_regprocedure('public.is_riverways_admin()') IS NOT NULL
     OR to_regprocedure('public.is_riverways_admin(uuid)') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS leads_platform_admin_select ON public.leads';
    EXECUTE 'CREATE POLICY leads_platform_admin_select
               ON public.leads FOR SELECT TO authenticated
               USING (business_id IS NULL AND public.is_riverways_admin())';
  END IF;
END
$admin_policy$;

-- 8. Public entry point grants.
DO $submit_grants$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.submit_public_lead(JSONB) FROM PUBLIC';
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.submit_public_lead(JSONB) TO anon';
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.submit_public_lead(JSONB) TO authenticated';
  END IF;
  -- A logged-in visitor may also use the public form; service tooling and the
  -- ops console may submit on behalf of an operator.
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.submit_public_lead(JSONB) TO service_role';
    EXECUTE 'GRANT INSERT ON TABLE public.leads TO authenticated';
  END IF;
END
$submit_grants$;

NOTIFY pgrst, 'reload schema';
