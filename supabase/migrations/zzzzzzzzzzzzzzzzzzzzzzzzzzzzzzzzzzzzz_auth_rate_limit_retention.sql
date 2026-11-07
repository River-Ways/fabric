-- Retain only recent rate-limit state. Old rows cannot affect active windows
-- and should not accumulate indefinitely under changing IP/user identifiers.
CREATE INDEX IF NOT EXISTS idx_auth_rate_limits_last_attempted_at
  ON public.auth_rate_limits(last_attempted_at);

CREATE OR REPLACE FUNCTION public.cleanup_auth_rate_limits(p_retention_days integer DEFAULT 7)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_days integer := GREATEST(1, LEAST(COALESCE(p_retention_days, 7), 30));
  v_deleted integer := 0;
BEGIN
  DELETE FROM public.auth_rate_limits
  WHERE last_attempted_at < now() - make_interval(days => v_days)
    AND (locked_until IS NULL OR locked_until < now());
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.cleanup_auth_rate_limits(integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_auth_rate_limits(integer)
  TO service_role;

-- Supabase projects have pg_cron; keep local/CI schema builds portable when it
-- is not installed. Never create duplicate scheduled jobs.
DO $cron$
DECLARE
  v_exists boolean := false;
  v_job_id bigint;
BEGIN
  IF to_regclass('cron.job') IS NOT NULL THEN
    EXECUTE 'SELECT EXISTS (SELECT 1 FROM cron.job WHERE jobname = $1)'
      INTO v_exists USING 'avenize-auth-rate-limit-cleanup';
    IF NOT v_exists THEN
      EXECUTE 'SELECT cron.schedule($1, $2, $3)'
        INTO v_job_id
        USING 'avenize-auth-rate-limit-cleanup',
              '23 * * * *',
              'SELECT public.cleanup_auth_rate_limits(7);';
    END IF;
  END IF;
END
$cron$;
