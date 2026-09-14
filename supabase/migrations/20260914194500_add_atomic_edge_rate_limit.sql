-- Atomic, database-backed rate limiting for privileged Edge Functions.
-- Uses the existing server-only auth_rate_limits table so the counter is shared
-- across Edge Function instances instead of relying on process-local memory.

CREATE OR REPLACE FUNCTION public.check_edge_rate_limit(
  p_identifier TEXT,
  p_action TEXT,
  p_max_attempts INTEGER DEFAULT 60,
  p_window_seconds INTEGER DEFAULT 60
)
RETURNS TABLE(allowed BOOLEAN, attempts INTEGER, retry_after INTEGER)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_now TIMESTAMPTZ := NOW();
  v_attempts INTEGER;
  v_last TIMESTAMPTZ;
BEGIN
  IF p_identifier IS NULL OR length(trim(p_identifier)) = 0
     OR p_action IS NULL OR length(trim(p_action)) = 0
     OR p_max_attempts < 1 OR p_window_seconds < 1 THEN
    RETURN QUERY SELECT FALSE, 0, p_window_seconds;
    RETURN;
  END IF;

  INSERT INTO public.auth_rate_limits (identifier, action, attempts, last_attempted_at, locked_until)
  VALUES (p_identifier, 'edge:' || p_action, 1, v_now, NULL)
  ON CONFLICT (identifier, action) DO UPDATE
  SET attempts = CASE
      WHEN public.auth_rate_limits.last_attempted_at < v_now - (p_window_seconds || ' seconds')::INTERVAL THEN 1
      ELSE public.auth_rate_limits.attempts + 1
    END,
    last_attempted_at = v_now,
    locked_until = NULL;

  SELECT attempts, last_attempted_at
  INTO v_attempts, v_last
  FROM public.auth_rate_limits
  WHERE identifier = p_identifier AND action = 'edge:' || p_action;

  IF v_attempts > p_max_attempts THEN
    RETURN QUERY SELECT FALSE, v_attempts,
      GREATEST(1, p_window_seconds - EXTRACT(EPOCH FROM (v_now - v_last))::INTEGER);
  ELSE
    RETURN QUERY SELECT TRUE, v_attempts, 0::INTEGER;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.check_edge_rate_limit(TEXT,TEXT,INTEGER,INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.check_edge_rate_limit(TEXT,TEXT,INTEGER,INTEGER) TO service_role;
