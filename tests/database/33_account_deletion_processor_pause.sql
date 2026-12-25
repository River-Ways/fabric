-- Verify the legacy account deletion processor is not scheduled or user-callable.
BEGIN;

DO $test$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    IF EXISTS (
      SELECT 1 FROM cron.job
      WHERE active
        AND (
          jobname = 'avenize-account-deletion-processor'
          OR command ILIKE '%/functions/v1/process-account-deletions%'
        )
    ) THEN
      RAISE EXCEPTION 'TEST FAIL: automatic account deletion cron job is still active';
    END IF;
  END IF;

  IF has_function_privilege('anon', 'public.claim_account_deletion_requests(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon can claim account deletion requests';
  END IF;
  IF has_function_privilege('authenticated', 'public.claim_account_deletion_requests(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated can claim account deletion requests';
  END IF;
  IF has_function_privilege('anon', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon can finalize account deletion requests';
  END IF;
  IF has_function_privilege('authenticated', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated can finalize account deletion requests';
  END IF;
END
$test$;

ROLLBACK;
