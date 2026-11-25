-- Repair the account-deletion scheduler authentication.
--
-- The previous schedule sent `Authorization: Bearer <account_deletion_cron_secret>`
-- to a function deployed with --no-verify-jwt. That header is never a valid JWT,
-- so every invocation failed with 401 and no account deletion was ever processed.
--
-- Two defects are fixed here:
--   1. A raw shared secret is no longer presented as a bearer token. The function
--      authenticates the scheduler with a dedicated secret in x-cron-secret.
--   2. The secret no longer travels in an Authorization header on the pg_net path.
--      net.http_request_queue has row security disabled and grants SELECT to
--      PUBLIC, so while a request is still queued every role with net schema
--      USAGE can read its headers. pg_net drains the queue after dispatch, so the
--      window is transient, but a scheduler secret sitting in a readable queue is
--      not an acceptable place for it. The secret now uses a dedicated header.
--
-- Mirrors the working pattern in 20260926223426_paystack_reconcile_cron_schedule.sql.

-- 1. Dedicated scheduler secret, generated and stored in Vault, never committed.
DO $migration$
BEGIN
  IF to_regnamespace('vault') IS NOT NULL THEN
    EXECUTE $vault$
      DO $secret$
      BEGIN
        IF NOT EXISTS (SELECT 1 FROM vault.secrets WHERE name = 'account_deletion_cron_secret_v2') THEN
          PERFORM vault.create_secret(
            encode(gen_random_bytes(32), 'hex'),
            'account_deletion_cron_secret_v2',
            'Avenize account deletion scheduler authentication secret (header-based)'
          );
        END IF;
      END
      $secret$;
    $vault$;
  END IF;
END
$migration$;

-- 2. Reschedule with the header secret, resolved from Vault at execution time.
DO $cron$
BEGIN
  IF to_regnamespace('cron') IS NOT NULL
     AND to_regnamespace('net') IS NOT NULL
     AND to_regnamespace('vault') IS NOT NULL THEN
    BEGIN
      PERFORM cron.unschedule('avenize-account-deletion-processor');
    EXCEPTION WHEN OTHERS THEN NULL;
    END;

    PERFORM cron.schedule(
      'avenize-account-deletion-processor',
      '*/15 * * * *',
      $job$
        SELECT net.http_post(
          url := 'https://kgsgqvatyleetyquffya.supabase.co/functions/v1/process-account-deletions',
          headers := jsonb_build_object(
            'Content-Type','application/json',
            'x-cron-secret', (
              SELECT decrypted_secret
              FROM vault.decrypted_secrets
              WHERE name = 'account_deletion_cron_secret_v2'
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
END
$cron$;

-- 3. The Vault-backed authorization RPC is created in
--    zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_account_deletion_cron_auth_rpc_closure.sql, which sorts after
--    zzzzzzzzzz_reconcile_998_blanket_function_grant.sql. 998 ends with
--    `GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated`, so a
--    dated migration that revokes client EXECUTE has that revoke silently
--    reversed by 998 and the RPC ends up callable by any signed-in user.
