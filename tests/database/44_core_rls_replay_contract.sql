-- Verify that replaying the historical onboarding + RLS repair pair
-- leaves the four core tenant tables in the hardened state.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_bad integer;
  v_table text;
BEGIN
  SELECT count(*) INTO v_bad
  FROM pg_policies
  WHERE schemaname='public'
    AND tablename IN ('businesses','staff','business_branding','user_xp')
    AND policyname IN (
      'Allow all on businesses',
      'Allow all on staff',
      'Allow all on branding',
      'Allow all on user_xp'
    );

  IF v_bad <> 0 THEN
    RAISE EXCEPTION 'permissive Allow all policies remain on core tenant tables (% found)', v_bad;
  END IF;

  IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='businesses' AND policyname='businesses_own_select')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='staff' AND policyname='staff_business_select')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='business_branding' AND policyname='branding_business_select')
     OR NOT EXISTS (SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='user_xp' AND policyname='user_xp_own_select') THEN
    RAISE EXCEPTION 'one or more canonical tenant-select policies are missing after replay';
  END IF;

  FOREACH v_table IN ARRAY ARRAY['businesses','staff','business_branding','user_xp'] LOOP
    IF has_table_privilege('anon', format('public.%I', v_table), 'SELECT')
       OR has_table_privilege('anon', format('public.%I', v_table), 'INSERT')
       OR has_table_privilege('anon', format('public.%I', v_table), 'UPDATE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'DELETE') THEN
      RAISE EXCEPTION 'anon retains direct table privileges on public.%', v_table;
    END IF;
  END LOOP;
END;
$$;
