-- Trusted request-consumption limiter for the custom WebAuthn ceremony.
-- Identifier must be derived by the server from a trusted edge IP header and
-- hashed before persistence. Browser roles cannot call this RPC directly.
CREATE OR REPLACE FUNCTION public.consume_auth_rate_limit(
  p_identifier TEXT,
  p_action TEXT,
  p_max_attempts INTEGER DEFAULT 30,
  p_window_seconds INTEGER DEFAULT 300,
  p_lockout_seconds INTEGER DEFAULT 300
)
RETURNS TABLE(allowed BOOLEAN, attempts INTEGER, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_now TIMESTAMPTZ := clock_timestamp();
  v_identifier TEXT := LEFT(TRIM(COALESCE(p_identifier, '')), 255);
  v_action TEXT := LEFT(LOWER(TRIM(COALESCE(p_action, ''))), 100);
  v_max_attempts INTEGER := LEAST(GREATEST(COALESCE(p_max_attempts, 30), 1), 100);
  v_window_seconds INTEGER := LEAST(GREATEST(COALESCE(p_window_seconds, 300), 30), 3600);
  v_lockout_seconds INTEGER := LEAST(GREATEST(COALESCE(p_lockout_seconds, 300), 30), 86400);
  r RECORD;
BEGIN
  IF v_identifier = '' OR v_action NOT IN ('passkey_challenge', 'passkey_login') THEN
    RETURN QUERY SELECT FALSE, 0, v_lockout_seconds;
    RETURN;
  END IF;

  INSERT INTO public.auth_rate_limits(identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (
    v_identifier,
    v_action,
    1,
    v_now,
    CASE WHEN v_max_attempts <= 1 THEN v_now + (v_lockout_seconds || ' seconds')::INTERVAL ELSE NULL END
  )
  ON CONFLICT (identifier, action) DO UPDATE
  SET attempts = CASE
        WHEN auth_rate_limits.locked_until IS NOT NULL AND auth_rate_limits.locked_until > v_now
          THEN auth_rate_limits.attempts
        WHEN auth_rate_limits.last_attempted_at < v_now - (v_window_seconds || ' seconds')::INTERVAL
          THEN 1
        ELSE auth_rate_limits.attempts + 1
      END,
      last_attempted_at = CASE
        WHEN auth_rate_limits.locked_until IS NOT NULL AND auth_rate_limits.locked_until > v_now
          THEN auth_rate_limits.last_attempted_at
        ELSE v_now
      END,
      locked_until = CASE
        WHEN auth_rate_limits.locked_until IS NOT NULL AND auth_rate_limits.locked_until > v_now
          THEN auth_rate_limits.locked_until
        WHEN auth_rate_limits.last_attempted_at < v_now - (v_window_seconds || ' seconds')::INTERVAL
          THEN NULL
        WHEN auth_rate_limits.attempts + 1 >= v_max_attempts
          THEN v_now + (v_lockout_seconds || ' seconds')::INTERVAL
        ELSE NULL
      END
  RETURNING * INTO r;

  IF r.locked_until IS NOT NULL AND r.locked_until > v_now THEN
    RETURN QUERY SELECT FALSE, r.attempts,
      GREATEST(1, CEIL(EXTRACT(EPOCH FROM (r.locked_until - v_now)))::INTEGER);
  ELSE
    RETURN QUERY SELECT TRUE, r.attempts, 0;
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.consume_auth_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_auth_rate_limit(TEXT, TEXT, INTEGER, INTEGER, INTEGER)
  TO service_role;

NOTIFY pgrst, 'reload schema';
