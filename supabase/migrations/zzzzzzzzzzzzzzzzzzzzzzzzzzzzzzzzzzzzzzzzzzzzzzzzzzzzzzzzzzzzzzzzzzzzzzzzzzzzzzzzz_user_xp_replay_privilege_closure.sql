-- Reassert the user_xp security boundary after replay-prone legacy migrations.
-- 041 can disable RLS, grant anon broad table rights, and create "Allow all on
-- user_xp". A failed later migration can leave that permissive policy in place.
-- This additive final migration restores the intended owner-only row contract
-- without rewriting historical migration files.

ALTER TABLE public.user_xp ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.user_xp FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.user_xp TO authenticated;

DROP POLICY IF EXISTS "Allow all on user_xp" ON public.user_xp;
DROP POLICY IF EXISTS "XP own" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can view own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can update their own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert own XP" ON public.user_xp;
DROP POLICY IF EXISTS "Users can insert their own XP" ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_select ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_insert ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_update ON public.user_xp;
DROP POLICY IF EXISTS user_xp_own_delete ON public.user_xp;

CREATE POLICY user_xp_own_select
  ON public.user_xp FOR SELECT TO authenticated
  USING (user_id = auth.uid());

CREATE POLICY user_xp_own_insert
  ON public.user_xp FOR INSERT TO authenticated
  WITH CHECK (user_id = auth.uid());

CREATE POLICY user_xp_own_update
  ON public.user_xp FOR UPDATE TO authenticated
  USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

CREATE POLICY user_xp_own_delete
  ON public.user_xp FOR DELETE TO authenticated
  USING (user_id = auth.uid());

DO $verify$
DECLARE
  v_rls_enabled boolean;
BEGIN
  SELECT c.relrowsecurity INTO v_rls_enabled
  FROM pg_class AS c
  JOIN pg_namespace AS n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public' AND c.relname = 'user_xp';

  IF v_rls_enabled IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'user_xp RLS must remain enabled';
  END IF;

  IF has_table_privilege('anon', 'public.user_xp', 'SELECT')
     OR has_table_privilege('anon', 'public.user_xp', 'INSERT')
     OR has_table_privilege('anon', 'public.user_xp', 'UPDATE')
     OR has_table_privilege('anon', 'public.user_xp', 'DELETE') THEN
    RAISE EXCEPTION 'anon must not have direct user_xp table privileges';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.user_xp', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated must retain the user_xp CRUD privileges gated by RLS';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND policyname IN ('Allow all on user_xp', 'XP own')
  ) THEN
    RAISE EXCEPTION 'legacy permissive user_xp policies must be absent';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM pg_policies AS p
    CROSS JOIN LATERAL unnest(p.roles) AS r(role_name)
    WHERE p.schemaname = 'public'
      AND p.tablename = 'user_xp'
      AND r.role_name::text IN ('public', 'anon')
  ) THEN
    RAISE EXCEPTION 'user_xp must not have PUBLIC or anon policies';
  END IF;

  IF (
    SELECT count(*) FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'user_xp'
  ) <> 4 THEN
    RAISE EXCEPTION 'user_xp must have exactly four owner-scoped policies';
  END IF;
END
$verify$;
