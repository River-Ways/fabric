-- Retire the legacy browser-verified MFA store.
-- Native Supabase Auth MFA is now the only supported factor store. The live
-- user_mfa table was verified empty and has no remaining app/function callers.
-- Keep the table for schema compatibility, but remove client access to the
-- plaintext TOTP secret and legacy backup-code hashes.

REVOKE ALL PRIVILEGES ON TABLE public.user_mfa
  FROM PUBLIC, anon, authenticated;

ALTER TABLE public.user_mfa ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_mfa FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "MFA own" ON public.user_mfa;
DROP POLICY IF EXISTS "user_mfa_own" ON public.user_mfa;

DO $assert$
BEGIN
  IF has_table_privilege('anon', 'public.user_mfa', 'SELECT')
     OR has_table_privilege('anon', 'public.user_mfa', 'INSERT')
     OR has_table_privilege('anon', 'public.user_mfa', 'UPDATE')
     OR has_table_privilege('anon', 'public.user_mfa', 'DELETE')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'SELECT')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'INSERT')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.user_mfa', 'DELETE') THEN
    RAISE EXCEPTION 'Legacy user_mfa remains accessible to client roles';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_class
    WHERE oid = 'public.user_mfa'::regclass
      AND relrowsecurity
      AND relforcerowsecurity
  ) THEN
    RAISE EXCEPTION 'Legacy user_mfa lost its RLS defense-in-depth settings';
  END IF;
END
$assert$;
