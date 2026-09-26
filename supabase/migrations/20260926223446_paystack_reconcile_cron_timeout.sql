DO $cron$
BEGIN
  IF to_regnamespace('cron') IS NOT NULL THEN
    BEGIN PERFORM cron.unschedule('avenize-paystack-reconcile'); EXCEPTION WHEN OTHERS THEN NULL; END;
    PERFORM cron.schedule('avenize-paystack-reconcile','*/5 * * * *',$job$
      SELECT net.http_post(
        url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/paystack-reconcile-cron',
        headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='paystack_reconcile_cron_secret' LIMIT 1)),
        body := jsonb_build_object('source','supabase-cron','scheduled_at',now()),
        timeout_milliseconds := 60000
      ) AS request_id;
    $job$);
  END IF;
END
$cron$;