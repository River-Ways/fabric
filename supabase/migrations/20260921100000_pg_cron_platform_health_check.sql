-- ============================================================================
-- Move the platform health check off GitHub Actions and into pg_cron.
--
-- WHY: platform-ops-cron.yml ran on `*/5 * * * *` — 288 billed Actions runs per
-- day, every day, forever. On a private repo the included allowance is 2,000
-- minutes/month, so this single workflow modelled to roughly 9x the entire
-- quota and is the main reason Actions stopped allocating runners (every
-- workflow dying in ~3s with runner_id 0 and zero steps).
--
-- The work itself is trivial: POST to the platform-health-check edge function.
-- Supabase already runs its scheduled work through pg_cron + pg_net (051, 052,
-- 073, and the avenize-* jobs in 092/096), and `avenize-platform-alerts`
-- already evaluates every 3 minutes. Keeping a duplicate 5-minute health ping
-- on a metered CI system is pure waste.
--
-- This migration registers the same check as a pg_cron job so it keeps running
-- — more frequently than before, at no Actions cost. The GitHub workflow is
-- reduced to hourly as a backstop; see .github/workflows/platform-ops-cron.yml.
--
-- Guarded so a database without pg_cron/pg_net (bare Postgres in CI) no-ops,
-- matching the established pattern in 051/092/096.
-- ============================================================================
\set ON_ERROR_STOP on

-- The project URL and cron secret are supplied as database settings by the
-- deploy environment. Absent settings mean the job cannot authenticate, so it
-- returns without firing rather than erroring every five minutes.
CREATE OR REPLACE FUNCTION public.run_platform_health_check()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_url     TEXT;
  v_secret  TEXT;
BEGIN
  v_url := COALESCE(current_setting('app.avenize_supabase_url', true), '');
  v_secret := COALESCE(current_setting('app.avenize_health_cron_secret', true), '');

  IF v_url = '' OR v_secret = '' THEN
    RETURN;
  END IF;

  PERFORM net.http_post(
    url := v_url || '/functions/v1/platform-health-check',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', v_secret
    ),
    body := jsonb_build_object('source', 'pg_cron', 'fired_at', now()),
    timeout_milliseconds := 10000
  );
END;
$fn$;

REVOKE ALL ON FUNCTION public.run_platform_health_check() FROM PUBLIC;

DO $guard$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron')
     AND EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_net') THEN

    -- Unschedule first so re-running this migration is idempotent.
    BEGIN
      PERFORM cron.unschedule('avenize-platform-health-check');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;

    PERFORM cron.schedule(
      'avenize-platform-health-check',
      '*/5 * * * *',
      $job$SELECT public.run_platform_health_check();$job$
    );
    RAISE NOTICE 'pg_cron: avenize-platform-health-check scheduled every 5 minutes.';
  ELSE
    RAISE NOTICE 'pg_cron/pg_net unavailable; skipping platform health check schedule.';
  END IF;
EXCEPTION WHEN OTHERS THEN
  RAISE NOTICE 'pg_cron scheduling skipped: %', SQLERRM;
END;
$guard$;