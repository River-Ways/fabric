-- Harden auth rate-limit parameters so callers cannot weaken the limiter
-- by supplying extreme thresholds/windows/lockouts.
CREATE OR REPLACE FUNCTION public.check_auth_rate_limit(
  p_identifier text,
  p_action text,
  p_max_attempts integer DEFAULT 5,
  p_window_seconds integer DEFAULT 300,
  p_lockout_seconds integer DEFAULT 900
)
RETURNS TABLE(allowed boolean, attempts integer, retry_after integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  r record;
  n timestamptz := now();
  v_max_attempts integer := least(greatest(coalesce(p_max_attempts,5),1),10);
  v_window_seconds integer := least(greatest(coalesce(p_window_seconds,300),30),3600);
  v_lockout_seconds integer := least(greatest(coalesce(p_lockout_seconds,900),60),86400);
  v_identifier text := left(trim(coalesce(p_identifier,'')),255);
  v_action text := left(trim(coalesce(p_action,'')),100);
BEGIN
  IF v_identifier='' OR v_action='' THEN
    RETURN QUERY SELECT false,0,v_lockout_seconds;
    RETURN;
  END IF;
  SELECT * INTO r FROM public.auth_rate_limits
  WHERE identifier=v_identifier AND action=v_action;
  IF NOT FOUND THEN
    RETURN QUERY SELECT true,0,0;
    RETURN;
  END IF;
  IF r.locked_until IS NOT NULL AND r.locked_until>n THEN
    RETURN QUERY SELECT false,r.attempts,extract(epoch from(r.locked_until-n))::integer;
    RETURN;
  END IF;
  IF r.last_attempted_at < n-(v_window_seconds||' seconds')::interval THEN
    RETURN QUERY SELECT true,0,0;
    RETURN;
  END IF;
  IF r.attempts>=v_max_attempts THEN
    UPDATE public.auth_rate_limits
    SET locked_until=n+(v_lockout_seconds||' seconds')::interval
    WHERE identifier=v_identifier AND action=v_action;
    RETURN QUERY SELECT false,r.attempts,v_lockout_seconds;
    RETURN;
  END IF;
  RETURN QUERY SELECT true,r.attempts,0;
END $$;
REVOKE ALL ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.check_auth_rate_limit(text,text,integer,integer,integer) TO anon, authenticated;
