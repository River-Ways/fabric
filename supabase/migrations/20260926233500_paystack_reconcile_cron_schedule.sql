DO $migration$
BEGIN
  IF to_regnamespace('vault') IS NOT NULL THEN
    EXECUTE $vault$
      DO $secret$
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM vault.secrets WHERE name = 'paystack_reconcile_cron_secret') THEN
          PERFORM vault.create_secret(encode(gen_random_bytes(32), 'hex'), 'paystack_reconcile_cron_secret', 'Avenize Paystack reconciliation scheduler authentication secret');
        END IF;
      END
      $secret$;
    $vault$;
  END IF;
END
$migration$;

CREATE OR REPLACE FUNCTION public.paystack_reconcile_cron_authorized(p_secret text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $function$
DECLARE expected text;
BEGIN
  IF p_secret IS NULL OR length(p_secret) < 32 OR to_regnamespace('vault') IS NULL THEN RETURN false; END IF;
  EXECUTE $sql$ SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'paystack_reconcile_cron_secret' LIMIT 1 $sql$ INTO expected;
  RETURN expected IS NOT NULL AND p_secret = expected;
END;
$function$;

REVOKE ALL ON FUNCTION public.paystack_reconcile_cron_authorized(text) FROM PUBLIC;
DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON FUNCTION public.paystack_reconcile_cron_authorized(text) TO service_role;
  END IF;
END
$grant$;

DO $cron$
BEGIN
  IF to_regnamespace('cron') IS NOT NULL AND to_regnamespace('net') IS NOT NULL AND to_regnamespace('vault') IS NOT NULL THEN
    BEGIN PERFORM cron.unschedule('avenize-paystack-reconcile'); EXCEPTION WHEN OTHERS THEN NULL; END;
    PERFORM cron.schedule('avenize-paystack-reconcile','*/5 * * * *',$job$
      SELECT net.http_post(
        url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/paystack-reconcile-cron',
        headers := jsonb_build_object('Content-Type','application/json','x-cron-secret',(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='paystack_reconcile_cron_secret' LIMIT 1)),
        body := jsonb_build_object('source','supabase-cron','scheduled_at',now()),
        timeout_milliseconds := 10000
      ) AS request_id;
    $job$);
  END IF;
END
$cron$;