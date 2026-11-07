-- Run after the legacy user_mfa client-access lockdown migration.
BEGIN;

DO $test$
BEGIN
  IF has_table_privilege('anon', 'public.user_mfa', 'SELECT')
     OR has_table_privilege('anon', 'public.user_mfa', 'INSERT')
     OR has_table_privilege('anon', 'public.user_mfa', 'UPDATE')
     OR has_table_privilege('anon', 'public.user_mfa', 'DELETE')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'SELECT')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'INSERT')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'DELETE') THEN
    RAISE EXCEPTION 'TEST FAIL: legacy user_mfa is accessible to client roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class
    WHERE oid = 'public.user_mfa'::regclass
      AND relrowsecurity
      AND relforcerowsecurity
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy user_mfa RLS is not enabled and forced';
  END IF;
END
$test$;

ROLLBACK;
