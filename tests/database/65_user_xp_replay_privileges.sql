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
     OR has_table_privilege('anon', 'public.user_xp', 'DELETE')
     OR has_table_privilege('anon', 'public.user_xp', 'TRUNCATE')
     OR has_table_privilege('anon', 'public.user_xp', 'REFERENCES')
     OR has_table_privilege('anon', 'public.user_xp', 'TRIGGER') THEN
    RAISE EXCEPTION 'FAIL: anon has direct user_xp privileges';
  END IF;

  IF has_table_privilege('authenticated', 'public.user_xp', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.user_xp', 'REFERENCES')
     OR has_table_privilege('authenticated', 'public.user_xp', 'TRIGGER') THEN
    RAISE EXCEPTION 'FAIL: authenticated has privileges beyond row-scoped CRUD';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies AS p
    CROSS JOIN LATERAL unnest(p.roles) AS r(role_name)
    WHERE p.schemaname = 'public'
      AND p.tablename = 'user_xp'
      AND r.role_name::text IN ('public', 'anon')
  ) THEN
    RAISE EXCEPTION 'FAIL: replay restored a PUBLIC or anon user_xp policy';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND policyname IN (
        'Allow all on user_xp',
        'XP own',
        'Users can view their own XP',
        'Users can update their own XP',
        'Users can insert their own XP',
        'Users can view own XP',
        'Users can update own XP',
        'Users can insert own XP'
      )
  ) THEN
    RAISE EXCEPTION 'FAIL: replay left a legacy user_xp policy in place';
  END IF;

  IF (
    SELECT count(*) FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'user_xp'
  ) <> 4 THEN
    RAISE EXCEPTION 'FAIL: user_xp must have exactly four owner-scoped policies';
  END IF;
END
$test$;
