-- Replay regression: anon must not regain direct access or a permissive policy.
DO $test$
DECLARE
  v_rls_enabled boolean;
BEGIN
  SELECT c.relrowsecurity INTO v_rls_enabled
  FROM pg_class AS c
  JOIN pg_namespace AS n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname = 'user_xp';

  IF v_rls_enabled IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'FAIL: user_xp RLS is disabled';
  END IF;

  IF has_table_privilege('anon', 'public.user_xp', 'SELECT')
     OR has_table_privilege('anon', 'public.user_xp', 'INSERT')
     OR has_table_privilege('anon', 'public.user_xp', 'UPDATE')
     OR has_table_privilege('anon', 'public.user_xp', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: anon has direct user_xp privileges';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND policyname IN ('Allow all on user_xp', 'XP own')
  ) THEN
    RAISE EXCEPTION 'FAIL: replay restored a legacy permissive user_xp policy';
  END IF;

  IF (
    SELECT count(*) FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND policyname IN (
        'user_xp_own_select',
        'user_xp_own_insert',
        'user_xp_own_update',
        'user_xp_own_delete'
      )
  ) <> 4 THEN
    RAISE EXCEPTION 'FAIL: owner-scoped user_xp policy set is incomplete';
  END IF;
END
$test$;
