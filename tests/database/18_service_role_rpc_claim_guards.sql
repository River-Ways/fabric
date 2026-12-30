-- Behavioural checks for service-only SECURITY DEFINER RPCs.
-- Run inside a transaction so a service-role claim cannot leave test mutations.
BEGIN;

-- The control-plane roster is provisioned outside the public migration chain.
-- Supply a transaction-local fixture so this test verifies the RPC's service
-- authorization path without requiring or mutating a live River Ways roster.
CREATE SCHEMA IF NOT EXISTS platform;
CREATE TABLE IF NOT EXISTS platform.riverways_admins (
  user_id uuid PRIMARY KEY,
  active boolean NOT NULL DEFAULT true,
  mfa_required boolean NOT NULL DEFAULT false,
  updated_at timestamptz NOT NULL DEFAULT now()
);
REVOKE ALL ON SCHEMA platform FROM PUBLIC, anon, authenticated;
GRANT USAGE ON SCHEMA platform TO service_role;
REVOKE ALL ON TABLE platform.riverways_admins FROM PUBLIC, anon, authenticated;
GRANT ALL ON TABLE platform.riverways_admins TO service_role;

DO $test$
DECLARE
  v_random_user uuid := '00000000-0000-0000-0000-000000000099';
  v_rows integer;
BEGIN
  -- Anonymous JWT must be denied by the function body, not merely by grants.
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, false);
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'anonymous caller was recognized as platform admin';
  END IF;

  BEGIN
    PERFORM * FROM public.claim_account_deletion_requests(1);
    RAISE EXCEPTION 'anonymous caller claimed account-deletion work';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.finalize_account_deletion(
      '00000000-0000-0000-0000-000000000099', false, 'authorization regression test');
    RAISE EXCEPTION 'anonymous caller finalized account deletion';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, false);
    RAISE EXCEPTION 'anonymous caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- An authenticated business session must not provision platform operators.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_random_user)::text,
    false
  );
  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
    RAISE EXCEPTION 'authenticated caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  -- KPI refresh must also reject anonymous and non-member browser contexts.
  SELECT count(*) INTO v_rows
  FROM public.refresh_business_metrics('00000000-0000-0000-0000-000000000098');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'anonymous caller received KPI refresh rows';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', '00000000-0000-0000-0000-000000000097'
    )::text,
    false
  );
  SELECT count(*) INTO v_rows
  FROM public.refresh_business_metrics('00000000-0000-0000-0000-000000000098');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'non-member authenticated caller received KPI refresh rows';
  END IF;

  -- Subject-only JWT (no role claim) must also be denied. SQL comparison
  -- against a missing role returns NULL, so this catches the historical
  -- three-valued-logic bypass in SECURITY DEFINER authorization.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('sub', '00000000-0000-0000-0000-000000000096')::text,
    false
  );
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'subject-only JWT was recognized as platform admin';
  END IF;
  SELECT count(*) INTO v_rows
  FROM public.refresh_business_metrics('00000000-0000-0000-0000-000000000098');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'subject-only non-member caller received KPI refresh rows';
  END IF;

  -- Explicit service_role JWT must pass the function-level guard.
  -- Any data updates from the claim function are rolled back at the end.
  PERFORM set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);

  PERFORM * FROM public.claim_account_deletion_requests(1);
  PERFORM public.finalize_account_deletion(
    v_random_user, false, 'authorization regression test');
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  IF NOT EXISTS (
    SELECT 1 FROM platform.riverways_admins
     WHERE user_id = v_random_user AND active IS TRUE AND mfa_required IS TRUE
  ) THEN
    RAISE EXCEPTION 'service-role bridge did not provision an active MFA-required roster entry';
  END IF;

  -- The bridge must also support explicit deactivation; preserve the baseline
  -- service-role negative transition assertion from the tenant-authorization suite.
  PERFORM public.control_plane_set_riverways_admin(v_random_user, false);
  IF EXISTS (
    SELECT 1 FROM platform.riverways_admins
     WHERE user_id = v_random_user AND active IS TRUE
  ) THEN
    RAISE EXCEPTION 'service-role bridge did not deactivate the platform-admin roster entry';
  END IF;

  IF NOT has_function_privilege(
      'service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost EXECUTE access to its internal RPCs';
  END IF;

  IF has_table_privilege('authenticated', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('anon', 'platform.riverways_admins', 'SELECT') THEN
    RAISE EXCEPTION 'browser roles must not read the River Ways platform roster directly';
  END IF;

  -- Browser roles may use canonical onboarding/subsidiary RPCs, but must not
  -- reach legacy bootstrap or backend SSO identity provisioning.
  IF NOT has_function_privilege(
      'authenticated', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE')
     OR has_function_privilege(
      'anon', 'public.create_business_and_owner(text,text,text,text)', 'EXECUTE')
     OR NOT has_function_privilege(
      'authenticated', 'public.create_subsidiary(text,text,uuid,text,text,text)', 'EXECUTE')
     OR has_function_privilege(
      'anon', 'public.create_subsidiary(text,text,uuid,text,text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Canonical onboarding/subsidiary RPC grants are not correctly scoped';
  END IF;

  IF NOT has_function_privilege(
      'authenticated', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE')
     OR has_function_privilege(
      'anon', 'public.create_invite(text,text,text,uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'create_invite must be callable only by authenticated business members';
  END IF;

  IF has_function_privilege(
      'authenticated', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
     OR has_function_privilege(
      'anon', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE')
     OR has_function_privilege(
      'service_role', 'public.bootstrap_business(text,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Superseded bootstrap_business must not remain executable';
  END IF;

  IF has_function_privilege(
      'authenticated', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE')
     OR has_function_privilege(
      'anon', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.provision_sso_user(uuid,text,text,text,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'provision_sso_user must be service_role-only';
  END IF;

  -- Platform administration must resolve exclusively through the active
  -- River Ways roster, never the legacy email allowlist.
  INSERT INTO platform.riverways_admins(user_id, active)
  VALUES (v_random_user, true)
  ON CONFLICT (user_id) DO UPDATE SET active = true;

  -- A Supabase anonymous Auth user uses the authenticated Postgres role.
  -- Even if its UUID appears in the platform roster, is_anonymous=true denies it.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', v_random_user,
      'aal', 'aal2',
      'is_anonymous', true
    )::text,
    false
  );
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE
     OR public.is_riverways_admin(v_random_user) IS NOT FALSE THEN
    RAISE EXCEPTION 'anonymous Auth user with active AAL2 roster membership was recognized as platform admin';
  END IF;

  -- An active roster row is insufficient without server-verified AAL2.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_random_user, 'aal', 'aal1', 'is_anonymous', false)::text,
    false
  );
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE
     OR public.is_riverways_admin(v_random_user) IS NOT FALSE THEN
    RAISE EXCEPTION 'AAL1 caller with active roster membership was recognized as platform admin';
  END IF;

  -- The same active roster member is authorized only after native MFA assurance.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_random_user, 'aal', 'aal2', 'is_anonymous', false)::text,
    false
  );
  IF public.is_platform_admin() IS NOT TRUE OR public.is_riverways_admin() IS NOT TRUE
     OR public.is_riverways_admin(v_random_user) IS NOT TRUE THEN
    RAISE EXCEPTION 'active River Ways roster member was not recognized by both platform-admin gates';
  END IF;
  IF public.is_riverways_admin('00000000-0000-0000-0000-000000000098') IS NOT FALSE THEN
    RAISE EXCEPTION 'UUID overload exposed another user platform-admin membership';
  END IF;
  IF (SELECT pronargdefaults FROM pg_proc WHERE oid='public.is_riverways_admin(uuid)'::regprocedure) <> 1 THEN
    RAISE EXCEPTION 'UUID overload must retain exactly one legacy default argument';
  END IF;

  UPDATE platform.riverways_admins SET active = false WHERE user_id = v_random_user;
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'inactive River Ways roster member retained platform-admin access';
  END IF;

  INSERT INTO auth.users (id, email)
  VALUES ('00000000-0000-0000-0000-000000000095', 'legacy-platform-admin@riverways.test')
  ON CONFLICT (id) DO UPDATE SET email = EXCLUDED.email;
  INSERT INTO public.platform_admins (email)
  VALUES ('legacy-platform-admin@riverways.test')
  ON CONFLICT (email) DO NOTHING;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', '00000000-0000-0000-0000-000000000095',
      'aal', 'aal2',
      'is_anonymous', false
    )::text,
    false
  );
  IF public.is_platform_admin() IS NOT FALSE OR public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'legacy email allowlist must not grant platform-admin access';
  END IF;

  IF has_function_privilege('anon', 'public.is_platform_admin()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.is_riverways_admin(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous role must not execute either platform-admin authority helper';
  END IF;
  IF NOT has_function_privilege('authenticated', 'public.is_platform_admin()', 'EXECUTE')
     OR NOT has_function_privilege('authenticated', 'public.is_riverways_admin(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated role must be able to evaluate its own platform-admin status';
  END IF;
  IF has_function_privilege('service_role', 'public.is_platform_admin()', 'EXECUTE')
     OR has_function_privilege('service_role', 'public.is_riverways_admin(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must not invoke browser-session platform-admin helpers directly';
  END IF;
END;
$test$;

ROLLBACK;
