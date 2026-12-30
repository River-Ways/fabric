\set ON_ERROR_STOP on

-- Public booking's only anonymous entry points are three narrow SECURITY
-- DEFINER RPCs. Anonymous table privileges and legacy policies stay closed.
DO $$
DECLARE
  v_table text;
  v_signature text;
  v_oid oid;
  v_definition text;
  v_function pg_catalog.pg_proc%ROWTYPE;
  v_has_privilege boolean;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    RAISE EXCEPTION 'anon role is required for public booking security test';
  END IF;

  IF (public.get_public_booking_page(NULL)->'business') IS DISTINCT FROM 'null'::jsonb
     OR (public.get_public_booking_page('')->'business') IS DISTINCT FROM 'null'::jsonb THEN
    RAISE EXCEPTION 'generic /book route inferred a tenant without an explicit slug';
  END IF;

  FOREACH v_table IN ARRAY ARRAY[
    'appointments', 'businesses', 'clients', 'services', 'staff'
  ] LOOP
    IF has_table_privilege('anon', format('public.%I', v_table), 'SELECT')
       OR has_table_privilege('anon', format('public.%I', v_table), 'INSERT')
       OR has_table_privilege('anon', format('public.%I', v_table), 'UPDATE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'DELETE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'TRUNCATE')
       OR has_table_privilege('anon', format('public.%I', v_table), 'REFERENCES')
       OR has_table_privilege('anon', format('public.%I', v_table), 'TRIGGER') THEN
      RAISE EXCEPTION 'anon retains direct table privileges on public.%', v_table;
    END IF;
  END LOOP;

  IF EXISTS (
    SELECT 1 FROM pg_policy
    WHERE polname IN (
      'clients_public_insert',
      'clients_public_update',
      'appointments_public_insert',
      'appointments_public_select_by_ref'
    )
  ) THEN
    RAISE EXCEPTION 'legacy anonymous public-booking policy remains installed';
  END IF;

  IF has_table_privilege('anon', 'public.user_xp', 'SELECT')
     OR has_table_privilege('anon', 'public.user_xp', 'INSERT')
     OR has_table_privilege('anon', 'public.user_xp', 'UPDATE')
     OR has_table_privilege('anon', 'public.user_xp', 'DELETE')
     OR has_table_privilege('anon', 'public.user_xp', 'TRUNCATE')
     OR has_table_privilege('anon', 'public.user_xp', 'REFERENCES')
     OR has_table_privilege('anon', 'public.user_xp', 'TRIGGER') THEN
    RAISE EXCEPTION 'anon retains direct privileges on user-owned gamification state';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.user_xp', 'SELECT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'INSERT')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'UPDATE')
     OR NOT has_table_privilege('authenticated', 'public.user_xp', 'DELETE') THEN
    RAISE EXCEPTION 'authenticated gamification access was not preserved';
  END IF;

  FOREACH v_table IN ARRAY ARRAY['business_branding', 'businesses', 'staff', 'user_xp'] LOOP
    IF has_table_privilege('authenticated', format('public.%I', v_table), 'TRUNCATE')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'REFERENCES')
       OR has_table_privilege('authenticated', format('public.%I', v_table), 'TRIGGER') THEN
      RAISE EXCEPTION 'authenticated retains non-CRUD table privileges on public.%', v_table;
    END IF;
  END LOOP;

  -- PostgreSQL 17 adds MAINTAIN; PostgreSQL 15 CI must remain compatible.
  IF current_setting('server_version_num')::integer >= 170000 THEN
    FOREACH v_table IN ARRAY ARRAY['appointments', 'businesses', 'clients', 'services', 'staff', 'user_xp'] LOOP
      EXECUTE format('SELECT has_table_privilege(%L, %L, %L)',
        'anon', format('public.%I', v_table), 'MAINTAIN') INTO v_has_privilege;
      IF v_has_privilege THEN
        RAISE EXCEPTION 'anon retains MAINTAIN on public.%', v_table;
      END IF;
    END LOOP;

    FOREACH v_table IN ARRAY ARRAY['business_branding', 'businesses', 'staff', 'user_xp'] LOOP
      EXECUTE format('SELECT has_table_privilege(%L, %L, %L)',
        'authenticated', format('public.%I', v_table), 'MAINTAIN') INTO v_has_privilege;
      IF v_has_privilege THEN
        RAISE EXCEPTION 'authenticated retains MAINTAIN on public.%', v_table;
      END IF;
    END LOOP;
  END IF;

  -- PostgreSQL 17 adds MAINTAIN to table ACLs. REVOKE ALL on the
  -- anonymous surface must remove it too, without making the PG15 test parse fail.
  IF current_setting('server_version_num')::integer >= 170000 THEN
    FOREACH v_table IN ARRAY ARRAY['appointments', 'businesses', 'clients', 'services', 'staff', 'user_xp'] LOOP
      EXECUTE format('SELECT has_table_privilege(%L, %L, %L)',
        'anon', format('public.%I', v_table), 'MAINTAIN') INTO v_has_privilege;
      IF v_has_privilege THEN
        RAISE EXCEPTION 'anon retains MAINTAIN on public.%', v_table;
      END IF;
    END LOOP;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_xp'
      AND policyname = 'user_xp_own'
      AND cmd = 'ALL'
      AND roles @> ARRAY['authenticated']::name[]
      AND qual ILIKE '%user_id%'
      AND qual ILIKE '%auth.uid%'
      AND with_check ILIKE '%user_id%'
      AND with_check ILIKE '%auth.uid%'
  ) THEN
    RAISE EXCEPTION 'authenticated user_xp owner policy is missing or not scoped to auth.uid()';
  END IF;

  FOREACH v_signature IN ARRAY ARRAY[
    'public.convert_currency(numeric,text,text)',
    'public.get_exchange_rate(text,text)'
  ] LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'expected currency helper is missing: %', v_signature;
    END IF;
    IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon retains EXECUTE on authenticated currency helper: %', v_signature;
    END IF;
    IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'authenticated/service_role currency helper grants were not preserved: %', v_signature;
    END IF;
    SELECT * INTO v_function FROM pg_proc WHERE oid = v_oid;
    IF NOT (COALESCE(v_function.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=""']::text[]) THEN
      RAISE EXCEPTION 'currency helper does not pin an empty search_path: %', v_signature;
    END IF;
    IF EXISTS (
      SELECT 1 FROM pg_proc p
      CROSS JOIN LATERAL aclexplode(COALESCE(p.proacl, acldefault('f', p.proowner))) acl
      WHERE p.oid = v_oid AND acl.grantee = 0 AND acl.privilege_type = 'EXECUTE'
    ) THEN
      RAISE EXCEPTION 'PUBLIC retains EXECUTE on currency helper: %', v_signature;
    END IF;
  END LOOP;

  FOREACH v_signature IN ARRAY ARRAY[
    'public.get_public_booking_page(text)',
    'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)',
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'
  ] LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'required public booking RPC is missing: %', v_signature;
    END IF;

    IF NOT has_function_privilege('anon', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'anon cannot execute intended public booking RPC: %', v_signature;
    END IF;

    IF EXISTS (
      SELECT 1
      FROM pg_proc p
      CROSS JOIN LATERAL aclexplode(
        COALESCE(p.proacl, acldefault('f', p.proowner))
      ) acl
      WHERE p.oid = v_oid
        AND acl.grantee = 0
        AND acl.privilege_type = 'EXECUTE'
    ) THEN
      RAISE EXCEPTION 'PUBLIC retains EXECUTE on public booking RPC: %', v_signature;
    END IF;

    SELECT * INTO v_function FROM pg_proc WHERE oid = v_oid;
    IF NOT (COALESCE(v_function.proconfig, ARRAY[]::text[]) @> ARRAY['search_path=""']::text[]) THEN
      RAISE EXCEPTION 'public booking RPC does not pin an empty search_path: %', v_signature;
    END IF;
  END LOOP;

  SELECT pg_get_functiondef(
    'public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure
  ) INTO v_definition;
  IF v_definition NOT ILIKE '%staff member not available%'
     OR v_definition NOT ILIKE '%pg_advisory_xact_lock%' THEN
    RAISE EXCEPTION 'booking writer does not enforce staff tenant ownership and serialize slot checks';
  END IF;

  IF v_definition ILIKE '%DO UPDATE SET business_name%'
     OR v_definition NOT ILIKE '%ON CONFLICT (business_id, email) DO NOTHING%'
     OR v_definition NOT ILIKE '%appointment start time must be in the future%' THEN
    RAISE EXCEPTION 'public booking writer can overwrite client profile data or accept a past appointment';
  END IF;

  IF pg_get_function_result(
    'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
  ) NOT ILIKE '%start_time%end_time%'
  OR pg_get_function_result(
    'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
  ) ILIKE '%client_id%'
  OR pg_get_function_result(
    'public.get_public_booking_availability(text,uuid,timestamptz,timestamptz,uuid)'::regprocedure
  ) ILIKE '%booking_reference%' THEN
    RAISE EXCEPTION 'availability RPC result is not a minimal time-window projection';
  END IF;
END;
$$;

SELECT 'PASS: public booking is RPC-scoped; anonymous table access and excess authenticated structural privileges are closed; authenticated XP CRUD, helper grants and search paths are preserved.' AS result;
