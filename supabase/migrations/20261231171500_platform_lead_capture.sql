-- Platform lead intake and restricted Ops Console read path.
-- Public requests are accepted only through the Edge Function, which applies
-- an IP rate limit and verifies any supplied business membership before write.

CREATE TABLE IF NOT EXISTS public.platform_lead_rate_limits (
  key_hash TEXT PRIMARY KEY,
  window_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT platform_lead_rate_limits_key_hash_check
    CHECK (key_hash ~ '^[a-f0-9]{64}$'),
  CONSTRAINT platform_lead_rate_limits_attempts_check
    CHECK (attempts >= 0)
);

ALTER TABLE public.platform_lead_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.platform_lead_rate_limits FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.platform_lead_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.consume_platform_lead_rate_limit(p_key_hash TEXT)
RETURNS TABLE(allowed BOOLEAN, attempts INTEGER, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  r RECORD;
  v_now TIMESTAMPTZ := NOW();
  v_attempts INTEGER;
BEGIN
  IF p_key_hash IS NULL OR p_key_hash !~ '^[a-f0-9]{64}$' THEN
    RETURN QUERY SELECT FALSE, 0, 900;
    RETURN;
  END IF;

  -- Serialize requests for the same hashed IP, including first-time inserts.
  PERFORM pg_advisory_xact_lock(hashtextextended(p_key_hash, 0));

  SELECT * INTO r
  FROM public.platform_lead_rate_limits
  WHERE key_hash = p_key_hash
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.platform_lead_rate_limits (key_hash, window_started_at, attempts)
    VALUES (p_key_hash, v_now, 1);
    RETURN QUERY SELECT TRUE, 1, 0;
    RETURN;
  END IF;

  IF r.locked_until IS NOT NULL AND r.locked_until > v_now THEN
    RETURN QUERY SELECT FALSE, r.attempts,
      GREATEST(1, CEIL(EXTRACT(EPOCH FROM (r.locked_until - v_now)))::INTEGER);
    RETURN;
  END IF;

  IF r.window_started_at < v_now - INTERVAL '15 minutes' THEN
    UPDATE public.platform_lead_rate_limits
    SET window_started_at = v_now, attempts = 1, locked_until = NULL, updated_at = v_now
    WHERE key_hash = p_key_hash;
    RETURN QUERY SELECT TRUE, 1, 0;
    RETURN;
  END IF;

  v_attempts := r.attempts + 1;
  IF v_attempts > 5 THEN
    UPDATE public.platform_lead_rate_limits
    SET attempts = v_attempts, locked_until = v_now + INTERVAL '15 minutes', updated_at = v_now
    WHERE key_hash = p_key_hash;
    RETURN QUERY SELECT FALSE, v_attempts, 900;
    RETURN;
  END IF;

  UPDATE public.platform_lead_rate_limits
  SET attempts = v_attempts, updated_at = v_now
  WHERE key_hash = p_key_hash;
  RETURN QUERY SELECT TRUE, v_attempts, 0;
END;
$function$;

REVOKE ALL ON FUNCTION public.consume_platform_lead_rate_limit(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_platform_lead_rate_limit(TEXT) TO service_role;

-- Platform-level leads have business_id NULL. Keep them out of tenant CRM
-- reads; only an authenticated Riverways platform administrator can list them.
CREATE OR REPLACE FUNCTION public.list_platform_leads(p_limit INTEGER DEFAULT 100)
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
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
BEGIN
  IF NOT public.is_riverways_admin() THEN
    RAISE EXCEPTION 'Not authorized to view platform leads'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT l.id, l.full_name, l.company_name, l.email, l.phone,
         l.message, l.interested_in, l.source, l.status, l.created_at
  FROM public.leads l
  WHERE l.business_id IS NULL
  ORDER BY l.created_at DESC
  LIMIT LEAST(GREATEST(COALESCE(p_limit, 100), 1), 200);
END;
$function$;

REVOKE ALL ON FUNCTION public.list_platform_leads(INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.list_platform_leads(INTEGER) TO authenticated;

COMMENT ON FUNCTION public.consume_platform_lead_rate_limit(TEXT) IS
  'Atomic fail-closed IP rate limit for the platform-lead Edge Function; service_role only.';
COMMENT ON FUNCTION public.list_platform_leads(INTEGER) IS
  'Lists platform-level leads only after server-side Riverways administrator authorization.';
