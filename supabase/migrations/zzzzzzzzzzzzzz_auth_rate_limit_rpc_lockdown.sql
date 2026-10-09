-- Final security closure: browser-supplied email/thresholds must not write or
-- trigger account lockouts. These RPCs run SECURITY DEFINER and public
-- callers could otherwise lock a victim out by naming their email.
--
-- They remain callable only by service_role for trusted internal operations.
-- Supabase Auth native throttling is used for browser login/signup/password reset
-- until a trusted server-side, IP-aware rate limiter is implemented.
REVOKE EXECUTE ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.record_auth_failure(text,text,integer,integer,integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_auth_failure(text,text,integer,integer,integer)
  TO service_role;

REVOKE EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.reset_auth_rate_limit(text,text)
  TO service_role;

-- Despite the historical "read-only" contract, the previous check function
-- updated locked_until when a caller chose a low p_max_attempts. Make it
-- genuinely read-only so even trusted internal checks cannot create lockouts.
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
AS $function$
DECLARE
  r RECORD;
  v_now TIMESTAMPTZ := NOW();
  v_max_attempts INTEGER := LEAST(GREATEST(COALESCE(p_max_attempts, 5), 1), 10);
  v_window_seconds INTEGER := LEAST(GREATEST(COALESCE(p_window_seconds, 300), 30), 3600);
  v_lockout_seconds INTEGER := LEAST(GREATEST(COALESCE(p_lockout_seconds, 900), 60), 86400);
  v_identifier TEXT := LEFT(TRIM(COALESCE(p_identifier, '')), 255);
  v_action TEXT := LEFT(LOWER(TRIM(COALESCE(p_action, ''))), 100);
BEGIN
  IF v_identifier = '' OR v_action NOT IN ('login', 'signup', 'password_reset', 'passkey_login') THEN
    RETURN QUERY SELECT FALSE, 0, v_lockout_seconds;
    RETURN;
  END IF;

  SELECT * INTO r
  FROM public.auth_rate_limits
  WHERE identifier = v_identifier AND action = v_action;

  IF NOT FOUND THEN
    RETURN QUERY SELECT TRUE, 0, 0;
    RETURN;
  END IF;

  IF r.locked_until IS NOT NULL AND r.locked_until > v_now THEN
    RETURN QUERY SELECT FALSE, r.attempts,
      GREATEST(1, EXTRACT(EPOCH FROM (r.locked_until - v_now))::INTEGER);
    RETURN;
  END IF;

  IF r.last_attempted_at < v_now - (v_window_seconds || ' seconds')::INTERVAL THEN
    RETURN QUERY SELECT TRUE, 0, 0;
    RETURN;
  END IF;

  IF r.attempts >= v_max_attempts THEN
    -- No UPDATE here: a check operation must never create/extend a lockout.
    RETURN QUERY SELECT FALSE, r.attempts, v_lockout_seconds;
    RETURN;
  END IF;

  RETURN QUERY SELECT TRUE, r.attempts, 0;
END;
$function$;
