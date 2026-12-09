-- =============================================================================
-- REGRESSION — personal XP is authenticated-only with row ownership and CRUD-only grants
-- =============================================================================
BEGIN;

DO $$
DECLARE
  v_policy_count integer;
BEGIN
  IF has_table_privilege('anon','public.user_xp','SELECT')
     OR has_table_privilege('anon','public.user_xp','INSERT')
     OR has_table_privilege('anon','public.user_xp','UPDATE')
     OR has_table_privilege('anon','public.user_xp','DELETE')
     OR has_table_privilege('anon','public.user_xp','TRUNCATE')
     OR has_table_privilege('anon','public.user_xp','REFERENCES')
     OR has_table_privilege('anon','public.user_xp','TRIGGER') THEN
    RAISE EXCEPTION 'FAIL: anon retains a privilege on personal user_xp state';
  END IF;

  IF has_table_privilege('authenticated','public.user_xp','TRUNCATE')
     OR has_table_privilege('authenticated','public.user_xp','REFERENCES')
     OR has_table_privilege('authenticated','public.user_xp','TRIGGER') THEN
    RAISE EXCEPTION 'FAIL: authenticated retains non-CRUD privileges on user_xp';
  END IF;

  IF NOT (has_table_privilege('authenticated','public.user_xp','SELECT')
      AND has_table_privilege('authenticated','public.user_xp','INSERT')
      AND has_table_privilege('authenticated','public.user_xp','UPDATE')
      AND has_table_privilege('authenticated','public.user_xp','DELETE')) THEN
    RAISE EXCEPTION 'FAIL: authenticated CRUD path was over-revoked on user_xp';
  END IF;

  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname='public' AND tablename='user_xp'
    AND policyname='user_xp_own'
    AND roles = ARRAY['authenticated']::name[]
    AND cmd='ALL'
    AND qual ILIKE '%user_id = auth.uid()%'
    AND with_check ILIKE '%user_id = auth.uid()%';

  IF v_policy_count <> 1 THEN
    RAISE EXCEPTION 'FAIL: user_xp must retain exactly the authenticated self-ownership policy';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='user_xp'
      AND 'public'::name = ANY(roles)
  ) THEN
    RAISE EXCEPTION 'FAIL: user_xp still has a policy granted to PUBLIC';
  END IF;

  RAISE NOTICE 'PASS: user_xp is authenticated-only, CRUD-only and scoped to auth.uid()';
END $$;

ROLLBACK;
