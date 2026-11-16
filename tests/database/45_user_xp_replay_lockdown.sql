-- Regression: replaying the legacy migration chain must not expose user_xp
-- to anon or PUBLIC, even though migration 041 contains a world-open policy.

BEGIN;

DO $$
DECLARE
  v_rls boolean;
  v_open_policies integer;
  v_expected integer;
BEGIN
  SELECT c.relrowsecurity
    INTO v_rls
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
   WHERE n.nspname = 'public' AND c.relname = 'user_xp';

  IF v_rls IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'user_xp replay regression: RLS is not enabled';
  END IF;

  SELECT count(*)
    INTO v_open_policies
    FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'user_xp'
     AND permissive = 'PERMISSIVE'
     AND ('public' = ANY(roles) OR 'anon' = ANY(roles))
     AND (
       COALESCE(qual, '') IN ('true', '(true)')
       OR COALESCE(with_check, '') IN ('true', '(true)')
     );

  IF v_open_policies > 0 THEN
    RAISE EXCEPTION 'user_xp replay regression: % world-open anon/PUBLIC policy/policies remain', v_open_policies;
  END IF;

  SELECT count(*)
    INTO v_expected
    FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'user_xp'
     AND policyname IN (
       'user_xp_own_select',
       'user_xp_own_insert',
       'user_xp_own_update',
       'user_xp_own_delete'
     );

  IF v_expected <> 4 THEN
    RAISE EXCEPTION 'user_xp replay regression: expected 4 own-user policies, found %', v_expected;
  END IF;
END $$;

-- Prove the anonymous role cannot read a seeded row, rather than relying only
-- on policy-name inspection. The transaction is rolled back after the probe.
INSERT INTO public.user_xp (user_id, xp)
VALUES ('00000000-0000-4000-8000-000000000042', 4242)
ON CONFLICT (user_id) DO UPDATE SET xp = EXCLUDED.xp;

SET LOCAL ROLE anon;

DO $$
DECLARE
  v_rows integer;
BEGIN
  SELECT count(*) INTO v_rows FROM public.user_xp
   WHERE user_id = '00000000-0000-4000-8000-000000000042';

  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'user_xp replay regression: anon can read % seeded row(s)', v_rows;
  END IF;
END $$;

ROLLBACK;
