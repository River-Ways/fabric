\\set ON_ERROR_STOP on

DO $test$
DECLARE
  v_secret text;
BEGIN
  SELECT decrypted_secret INTO v_secret
  FROM vault.decrypted_secrets
  WHERE name = 'email_service_cron_secret'
  LIMIT 1;

  IF v_secret IS NULL OR length(v_secret) < 64 THEN
    RAISE EXCEPTION 'dedicated email cron secret was not provisioned in Vault';
  END IF;
  IF NOT public.verify_email_service_cron_secret(v_secret) THEN
    RAISE EXCEPTION 'valid Vault secret did not verify';
  END IF;
  IF public.verify_email_service_cron_secret('invalid-email-service-cron-secret') THEN
    RAISE EXCEPTION 'invalid secret was accepted';
  END IF;
  IF has_function_privilege('anon', 'public.verify_email_service_cron_secret(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.verify_email_service_cron_secret(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'client role can execute the verifier';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.verify_email_service_cron_secret(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role cannot execute the verifier';
  END IF;
END
$test$;

SELECT 'EMAIL SERVICE VAULT CRON VERIFIER PASS' AS result;
