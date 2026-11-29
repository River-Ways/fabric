-- Regression: the account-deletion scheduler must authenticate with a dedicated
-- header secret validated against Vault, never by presenting a raw shared secret
-- as a bearer token, and never by exposing the secret to client roles.
--
-- Historical defect: the pg_cron job sent
--   Authorization: Bearer <account_deletion_cron_secret>
-- to a function deployed with --no-verify-jwt. That value is not a valid JWT, so
-- every invocation returned 401 and no account deletion was ever processed.
DO $$
DECLARE
  v_job_command TEXT;
  v_expected_missing BOOLEAN;
BEGIN
  -- 1. The authorization RPC must exist and be reachable by the trusted role.
  IF to_regprocedure('public.account_deletion_cron_authorized(text)') IS NULL THEN
    RAISE EXCEPTION 'FAIL: account_deletion_cron_authorized(text) is missing';
  END IF;

  IF has_function_privilege('anon', 'public.account_deletion_cron_authorized(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.account_deletion_cron_authorized(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: a client role can execute account_deletion_cron_authorized';
  END IF;

  IF NOT has_function_privilege('service_role', 'public.account_deletion_cron_authorized(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: service_role lost EXECUTE on account_deletion_cron_authorized';
  END IF;

  -- 2. Fail closed. A missing, empty or short secret must never authorize.
  IF public.account_deletion_cron_authorized(NULL) IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: a NULL secret was not rejected';
  END IF;
  IF public.account_deletion_cron_authorized('') IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: an empty secret was not rejected';
  END IF;
  IF public.account_deletion_cron_authorized('short') IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: a below-minimum-length secret was not rejected';
  END IF;

  -- 3. When Vault is absent (CI shim), authorization must fail closed rather
  --    than fall open.
  SELECT to_regnamespace('vault') IS NULL INTO v_expected_missing;
  IF v_expected_missing THEN
    IF public.account_deletion_cron_authorized(repeat('a', 64)) IS NOT FALSE THEN
      RAISE EXCEPTION 'FAIL: authorized without Vault present (fail-open)';
    END IF;
  END IF;

  -- 4. The scheduled job, where pg_cron exists, must send the dedicated header
  --    and must NOT present a raw secret as a bearer token.
  IF to_regnamespace('cron') IS NOT NULL THEN
    SELECT command INTO v_job_command
    FROM cron.job WHERE jobname = 'avenize-account-deletion-processor';

    IF v_job_command IS NULL THEN
      RAISE EXCEPTION 'FAIL: avenize-account-deletion-processor is not scheduled';
    END IF;
    IF position('x-cron-secret' IN v_job_command) = 0 THEN
      RAISE EXCEPTION 'FAIL: the scheduler does not send x-cron-secret';
    END IF;
    IF position('Authorization' IN v_job_command) > 0 THEN
      RAISE EXCEPTION 'FAIL: the scheduler still sends an Authorization header';
    END IF;
    IF position('account_deletion_cron_secret_v2' IN v_job_command) = 0 THEN
      RAISE EXCEPTION 'FAIL: the scheduler does not resolve the Vault-backed secret';
    END IF;
  END IF;

  RAISE NOTICE 'PASS: account-deletion scheduler authenticates via Vault-backed header secret and fails closed';
END;
$$;
