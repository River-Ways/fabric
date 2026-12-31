-- Platform lead intake and restricted Ops Console read path.
-- Public requests are accepted only through the Edge Function, which applies
-- an IP rate limit and verifies any supplied business membership before write.

CREATE TABLE IF NOT EXISTS public.platform_event_rate_limits (
  key_hash TEXT PRIMARY KEY,
  window_started_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  attempts INTEGER NOT NULL DEFAULT 0,
  locked_until TIMESTAMPTZ,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT platform_event_rate_limits_key_hash_check
    CHECK (key_hash ~ '^[a-f0-9]{64}$'),
  CONSTRAINT platform_event_rate_limits_attempts_check
    CHECK (attempts >= 0)
);

ALTER TABLE public.platform_event_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.platform_event_rate_limits FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE public.platform_event_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.consume_platform_event_rate_limit(p_key_hash TEXT)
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
  FROM public.platform_event_rate_limits
  WHERE key_hash = p_key_hash
  FOR UPDATE;

  IF NOT FOUND THEN
    INSERT INTO public.platform_event_rate_limits (key_hash, window_started_at, attempts)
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
    UPDATE public.platform_event_rate_limits
    SET window_started_at = v_now, attempts = 1, locked_until = NULL, updated_at = v_now
    WHERE key_hash = p_key_hash;
    RETURN QUERY SELECT TRUE, 1, 0;
    RETURN;
  END IF;

  v_attempts := r.attempts + 1;
  IF v_attempts > 5 THEN
    UPDATE public.platform_event_rate_limits
    SET attempts = v_attempts, locked_until = v_now + INTERVAL '15 minutes', updated_at = v_now
    WHERE key_hash = p_key_hash;
    RETURN QUERY SELECT FALSE, v_attempts, 900;
    RETURN;
  END IF;

  UPDATE public.platform_event_rate_limits
  SET attempts = v_attempts, updated_at = v_now
  WHERE key_hash = p_key_hash;
  RETURN QUERY SELECT TRUE, v_attempts, 0;
END;
$function$;

REVOKE ALL ON FUNCTION public.consume_platform_event_rate_limit(TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_platform_event_rate_limit(TEXT) TO service_role;

-- Platform-level leads have business_id NULL. Tenant policies above remain
-- unchanged. Only a Riverways platform administrator may read these rows.
DROP POLICY IF EXISTS leads_platform_admin_select ON public.leads;
CREATE POLICY leads_platform_admin_select
  ON public.leads
  FOR SELECT
  TO authenticated
  USING (business_id IS NULL AND public.is_riverways_admin(auth.uid()));

COMMENT ON POLICY leads_platform_admin_select ON public.leads IS
  'Allows only Riverways platform administrators to read platform-level leads; tenant members remain scoped to their own business.';
