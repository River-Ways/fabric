-- Cron-authorization RPC closure. This file deliberately sorts AFTER
-- zzzzzzzzzz_reconcile_998_blanket_function_grant.sql.
--
-- ROOT CAUSE
-- 998_create_all_missing_tables.sql ends with
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
-- and it sorts after every dated migration ('9' sorts after '2'), so a dated
-- migration that creates a service-role-only RPC and revokes client EXECUTE has
-- that revoke reversed: the RPC ends up executable by any signed-in user.
--
-- CONFIRMED on a fresh replay before this file existed: after the full chain,
-- has_function_privilege('authenticated',
--   'public.account_deletion_cron_authorized(text)', 'EXECUTE') was true.
-- Production is clean (false), so the leak existed only in the replayed chain —
-- exactly the "passes in isolation, leaks on a fresh replay" shape the sibling
-- zzzzzzzzzz_reconcile_998_blanket_function_grant.sql describes.
--
-- Why this matters: the RPC is a SECURITY DEFINER secret oracle. It compares a
-- caller-supplied value against the Vault-stored scheduler secret and returns a
-- boolean. Leaving it client-executable turns a 256-bit secret into a
-- guessable-by-API oracle for every authenticated user.

CREATE OR REPLACE FUNCTION public.account_deletion_cron_authorized(p_secret text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $function$
DECLARE expected text;
BEGIN
  IF p_secret IS NULL OR length(p_secret) < 32 OR to_regnamespace('vault') IS NULL THEN RETURN false; END IF;
  EXECUTE $sql$ SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'account_deletion_cron_secret_v2' LIMIT 1 $sql$ INTO expected;
  RETURN expected IS NOT NULL AND p_secret = expected;
END;
$function$;

-- REVOKE ... FROM PUBLIC does NOT remove a grant made directly to a role.
-- 998_create_all_missing_tables.sql grants EXECUTE to `authenticated` explicitly,
-- so PUBLIC-only would leave the secret oracle client-executable on replay.
-- The sibling paystack RPC below already revokes the explicit roles; match it.
REVOKE ALL ON FUNCTION public.account_deletion_cron_authorized(text)
  FROM PUBLIC, anon, authenticated;
DO $grant$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role') THEN
    GRANT EXECUTE ON FUNCTION public.account_deletion_cron_authorized(text) TO service_role;
  END IF;
END
$grant$;

-- Re-assert the revoke for the sibling cron RPC too. 998 leaves it client
-- executable on a fresh replay even though production is clean, and the same
-- secret-oracle argument applies.
DO $paystack$
BEGIN
  IF to_regprocedure('public.paystack_reconcile_cron_authorized(text)') IS NOT NULL THEN
    EXECUTE 'REVOKE EXECUTE ON FUNCTION public.paystack_reconcile_cron_authorized(text) FROM PUBLIC, anon, authenticated';
    EXECUTE 'GRANT EXECUTE ON FUNCTION public.paystack_reconcile_cron_authorized(text) TO service_role';
  END IF;
END
$paystack$;

-- Fail loudly if the blanket grant is ever re-ordered ahead of this closure.
DO $$
BEGIN
    IF to_regprocedure('public.account_deletion_cron_authorized(text)') IS NOT NULL THEN
      -- Negative controls: no client role may execute the secret oracle.
      IF has_function_privilege('authenticated', 'public.account_deletion_cron_authorized(text)', 'EXECUTE') THEN
        RAISE EXCEPTION 'cron auth closure failed: authenticated can execute account_deletion_cron_authorized(text)';
      END IF;
      IF has_function_privilege('anon', 'public.account_deletion_cron_authorized(text)', 'EXECUTE') THEN
        RAISE EXCEPTION 'cron auth closure failed: anon can execute account_deletion_cron_authorized(text)';
      END IF;
      -- Positive control: the intended trusted principal must still be able to execute.
      IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'service_role')
         AND NOT has_function_privilege('service_role', 'public.account_deletion_cron_authorized(text)', 'EXECUTE') THEN
        RAISE EXCEPTION 'cron auth closure failed: service_role cannot execute account_deletion_cron_authorized(text)';
      END IF;
    END IF;
  IF to_regprocedure('public.paystack_reconcile_cron_authorized(text)') IS NOT NULL
     AND has_function_privilege('authenticated', 'public.paystack_reconcile_cron_authorized(text)', 'EXECUTE') THEN
    RAISE EXCEPTION
      'cron auth closure failed: authenticated can execute paystack_reconcile_cron_authorized(text)';
  END IF;
END $$;
