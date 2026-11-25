-- Provision a dedicated email-service cron credential in Supabase Vault.
-- Edge Function callers present the value in x-cron-secret; the function
-- verifies it through a service-role-only boolean RPC. No service-role key is
-- embedded in cron.job and the secret is never returned or committed.
DO $secret$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.secrets WHERE name = 'email_service_cron_secret'
  ) THEN
    PERFORM vault.create_secret(
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      'email_service_cron_secret',
      'Avenize email-service pg_cron authentication'
    );
  END IF;
END
$secret$;

CREATE OR REPLACE FUNCTION public.verify_email_service_cron_secret(p_secret text)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, vault
AS $function$
  SELECT COALESCE(
    p_secret IS NOT NULL
    AND EXISTS (
      SELECT 1
      FROM vault.decrypted_secrets AS s
      WHERE s.name = 'email_service_cron_secret'
        AND s.decrypted_secret = p_secret
    ),
    false
  );
$function$;

REVOKE ALL ON FUNCTION public.verify_email_service_cron_secret(text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_email_service_cron_secret(text)
  TO service_role;

-- Verify the provisioned value and its role boundary without disclosing it.
DO $verify$
DECLARE
  v_secret text;
BEGIN
  SELECT decrypted_secret INTO v_secret
  FROM vault.decrypted_secrets
  WHERE name = 'email_service_cron_secret'
  LIMIT 1;

  IF v_secret IS NULL OR length(v_secret) < 64 THEN
    RAISE EXCEPTION 'email service cron secret missing or too short';
  END IF;
  IF NOT public.verify_email_service_cron_secret(v_secret) THEN
    RAISE EXCEPTION 'email service cron secret verifier rejected Vault value';
  END IF;
  IF public.verify_email_service_cron_secret('invalid-email-service-cron-secret') THEN
    RAISE EXCEPTION 'email service cron secret verifier accepted an invalid value';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.verify_email_service_cron_secret(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role cannot execute email service cron verifier';
  END IF;
  IF has_function_privilege('anon', 'public.verify_email_service_cron_secret(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.verify_email_service_cron_secret(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'client role can execute email service cron verifier';
  END IF;
END
$verify$;
