-- Regression: replaying the legacy migration chain must not expose user_xp
-- to anon or PUBLIC, even though migration 041 contains a world-open policy.

BEGIN;

DO $$
DECLARE
  v_rls boolean;
  v_open_policies integer;
  v_expected integer;
  v_total integer;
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

  SELECT count(*) INTO v_total
    FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'user_xp';

  IF v_total <> 4 THEN
    RAISE EXCEPTION 'user_xp replay regression: expected exactly 4 policies, found %', v_total;
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND (
        NOT ('authenticated' = ANY(roles))
        OR 'anon' = ANY(roles)
        OR 'public' = ANY(roles)
      )
  ) THEN
    RAISE EXCEPTION 'user_xp replay regression: a policy is not restricted to authenticated';
  END IF;
END $$;

-- Prove the anonymous role cannot read a seeded row, rather than relying only
-- on policy-name inspection. The transaction is rolled back after the probe.
-- ci_shim supplies the minimal auth.users table and required columns.
INSERT INTO auth.users (id, email)
VALUES ('00000000-0000-4000-8000-000000000042', 'rls-replay-probe@example.invalid')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.user_xp (user_id, xp)
VALUES ('00000000-0000-4000-8000-000000000042', 4242)
ON CONFLICT (user_id) DO UPDATE SET xp = EXCLUDED.xp;

SET LOCAL ROLE anon;

DO $$
DECLARE
  v_rows integer;
BEGIN
  BEGIN
    SELECT count(*) INTO v_rows FROM public.user_xp
     WHERE user_id = '00000000-0000-4000-8000-000000000042';

    IF v_rows <> 0 THEN
      RAISE EXCEPTION 'user_xp replay regression: anon can read % seeded row(s)', v_rows;
    END IF;
  EXCEPTION
    -- A table-level privilege denial is also a secure outcome. The policy
    -- catalog assertions above separately prove anon/PUBLIC policies absent.
    WHEN insufficient_privilege THEN
      NULL;
  END;
END $$;


-- The tenant RPC closure must also survive replay: the last definition must
-- be PL/pgSQL and must check business membership before reading tenant rows.
DO $avenize_rpc_definition$
DECLARE
  v_language text;
  v_source text;
BEGIN
  SELECT l.lanname, p.prosrc
    INTO v_language, v_source
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    JOIN pg_language l ON l.oid = p.prolang
   WHERE n.nspname = 'public'
     AND p.proname = 'intelligence_capacity'
     AND pg_get_function_identity_arguments(p.oid) = 'p_business_id uuid';

  IF v_language IS DISTINCT FROM 'plpgsql' THEN
    RAISE EXCEPTION 'intelligence_capacity replay regression: expected plpgsql last definition, got %', v_language;
  END IF;

  IF v_source NOT ILIKE '%is_business_member%' THEN
    RAISE EXCEPTION 'intelligence_capacity replay regression: membership guard is absent';
  END IF;
END $avenize_rpc_definition$;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000000099"}',
  true
);

DO $avenize_rpc_access$
BEGIN
  BEGIN
    PERFORM * FROM public.intelligence_capacity('00000000-0000-4000-8000-000000000088'::uuid);
    RAISE EXCEPTION 'intelligence_capacity replay regression: non-member call was allowed';
  EXCEPTION
    WHEN insufficient_privilege THEN
      NULL;
  END;
END $avenize_rpc_access$;


-- current_metrics is a SECURITY DEFINER reader: a caller-supplied business ID
-- must not reveal KPI rows unless the authenticated user is active staff there.
DO $avenize_current_metrics_access$
DECLARE
  v_rows integer;
BEGIN
  SELECT count(*) INTO v_rows
  FROM public.current_metrics('00000000-0000-4000-8000-000000000088'::uuid);
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'current_metrics replay regression: non-member received % KPI row(s)', v_rows;
  END IF;
END $avenize_current_metrics_access$;

ROLLBACK;
