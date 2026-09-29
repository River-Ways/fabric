-- Schedule the service-role account deletion processor through pg_cron/pg_net.
-- The authentication secret is stored in Supabase Vault and is never committed.
DO $$
BEGIN
  BEGIN
    PERFORM cron.unschedule('avenize-account-deletion-processor');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron')
     AND EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_net') THEN
    PERFORM cron.schedule(
      'avenize-account-deletion-processor',
      '*/15 * * * *',
      $job$
        SELECT net.http_post(
          url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/process-account-deletions',
          headers := jsonb_build_object(
            'Content-Type','application/json',
            'Authorization', 'Bearer ' || (
              SELECT decrypted_secret
              FROM vault.decrypted_secrets
              WHERE name = 'account_deletion_cron_secret'
              LIMIT 1
            )
          ),
          body := jsonb_build_object(
            'source','supabase-cron',
            'scheduled_at',now()
          ),
          timeout_milliseconds := 60000
        );
      $job$
    );
  END IF;
END $$;
