-- Periodic recovery for ambiguous/stale email_events claims.
--
-- The insert trigger handles prompt delivery; this job is the recovery path
-- described by email-service for process action. It is installed idempotently.
-- Until the operator configures email_service_cron_secret in Vault, it is
-- deliberately inert (returns NULL instead of issuing unauthenticated HTTP).
-- The same secret must be configured as EMAIL_SERVICE_CRON_SECRET on the
-- deployed email-service Edge Function. No secret is generated or committed.
DO $schedule$
BEGIN
  IF to_regnamespace('cron') IS NOT NULL
     AND to_regnamespace('net') IS NOT NULL
     AND to_regnamespace('vault') IS NOT NULL THEN
    BEGIN
      PERFORM cron.unschedule('avenize-email-service-recovery');
    EXCEPTION WHEN OTHERS THEN
      NULL;
    END;

    PERFORM cron.schedule(
      'avenize-email-service-recovery',
      '*/5 * * * *',
      $job$
        SELECT CASE
          WHEN EXISTS (
            SELECT 1
            FROM vault.decrypted_secrets
            WHERE name = 'email_service_cron_secret'
              AND NULLIF(decrypted_secret, '') IS NOT NULL
          )
          THEN net.http_post(
            url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/email-service',
            headers := jsonb_build_object(
              'Content-Type', 'application/json',
              'x-cron-secret', (
                SELECT decrypted_secret
                FROM vault.decrypted_secrets
                WHERE name = 'email_service_cron_secret'
                LIMIT 1
              )
            ),
            body := jsonb_build_object(
              'action', 'process',
              'limit', 25,
              'source', 'supabase-cron',
              'scheduled_at', now()
            ),
            timeout_milliseconds := 15000
          )
        END;
      $job$
    );
  ELSE
    RAISE NOTICE 'Email recovery schedule skipped: cron, net, and vault are required';
  END IF;
END
$schedule$;
