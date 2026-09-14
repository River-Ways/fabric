-- High-assurance auth throttling: serialize each identifier/action row before
-- evaluating and incrementing the counter. This closes concurrent-request races.
-- The function is also pinned to a safe search_path because it is SECURITY DEFINER.

CREATE OR REPLACE FUNCTION public.check_auth_rate_limit(
  p_identifier TEXT,
  p_action TEXT,
  p_max_attempts INTEGER DEFAULT 5,
  p_window_seconds INTEGER DEFAULT 300,
  p_lockout_seconds INTEGER DEFAULT 900
)
RETURNS TABLE(allowed BOOLEAN, attempts INTEGER, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_record public.auth_rate_limits%ROWTYPE;
  v_now TIMESTAMPTZ := NOW();
  v_retry_after INTEGER := 0;
  v_max_attempts INTEGER := GREATEST(1, LEAST(COALESCE(p_max_attempts, 5), 1000));
  v_window_seconds INTEGER := GREATEST(1, LEAST(COALESCE(p_window_seconds, 300), 86400));
  v_lockout_seconds INTEGER := GREATEST(1, LEAST(COALESCE(p_lockout_seconds, 900), 604800));
BEGIN
  IF NULLIF(BTRIM(p_identifier), '') IS NULL OR NULLIF(BTRIM(p_action), '') IS NULL THEN
    RETURN QUERY SELECT FALSE, 0, 0;
    RETURN;
  END IF;

  INSERT INTO public.auth_rate_limits (identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (LEFT(BTRIM(p_identifier), 320), LEFT(BTRIM(p_action), 120), 1, v_now, NULL)
  ON CONFLICT (identifier, action) DO NOTHING;

  SELECT * INTO v_record
  FROM public.auth_rate_limits
  WHERE identifier = LEFT(BTRIM(p_identifier), 320)
    AND action = LEFT(BTRIM(p_action), 120)
  FOR UPDATE;

  IF v_record.locked_until IS NOT NULL AND v_record.locked_until > v_now THEN
    v_retry_after := GREATEST(0, EXTRACT(EPOCH FROM (v_record.locked_until - v_now))::INTEGER);
    RETURN QUERY SELECT FALSE, v_record.attempts, v_retry_after;
    RETURN;
  END IF;

  IF v_record.last_attempted_at < v_now - make_interval(secs => v_window_seconds) THEN
    UPDATE public.auth_rate_limits
    SET attempts = 1, last_attempted_at = v_now, locked_until = NULL
    WHERE id = v_record.id;
    RETURN QUERY SELECT TRUE, 1, 0;
    RETURN;
  END IF;

  IF v_record.attempts >= v_max_attempts THEN
    UPDATE public.auth_rate_limits
    SET attempts = attempts + 1,
        last_attempted_at = v_now,
        locked_until = v_now + make_interval(secs => v_lockout_seconds)
    WHERE id = v_record.id;
    RETURN QUERY SELECT FALSE, v_record.attempts + 1, v_lockout_seconds;
    RETURN;
  END IF;

  UPDATE public.auth_rate_limits
  SET attempts = attempts + 1, last_attempted_at = v_now
  WHERE id = v_record.id;

  RETURN QUERY SELECT TRUE, v_record.attempts + 1, 0;
END;
$$;

REVOKE ALL ON FUNCTION public.check_auth_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_auth_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER) TO anon, authenticated, service_role;

ALTER FUNCTION public.validate_invite_token(TEXT) SET search_path = public, pg_temp;
ALTER FUNCTION public.check_api_key_usage(UUID) SET search_path = public, pg_temp;
ALTER FUNCTION public.log_security_event(TEXT, UUID, TEXT, TEXT, TEXT, UUID, JSONB, BOOLEAN) SET search_path = public, pg_temp;
ALTER FUNCTION public.cleanup_expired_rate_limits() SET search_path = public, pg_temp;
