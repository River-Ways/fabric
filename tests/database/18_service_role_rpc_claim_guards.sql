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

DO $test$
DECLARE
  v_random_user uuid := '00000000-0000-0000-0000-000000000099';
  v_rows integer;
  v_operator_row jsonb;
  v_function_def text;
  v_trigger_info text;
BEGIN
  -- Anonymous JWT must be denied by the function body, not merely by grants.
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);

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
    PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
    RAISE EXCEPTION 'anonymous caller reached River Ways platform-admin bridge';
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
    true
  );
  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
    RAISE EXCEPTION 'authenticated customer caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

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
    true
  );
  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
    RAISE EXCEPTION 'subject-only caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  SELECT count(*) INTO v_rows
  FROM public.refresh_business_metrics('00000000-0000-0000-0000-000000000098');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'subject-only non-member caller received KPI refresh rows';
  END IF;

  -- Explicit service_role JWT must pass the function-level guard.
  -- Any data updates from the claim function are rolled back at the end.
  PERFORM set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, true);

  PERFORM * FROM public.claim_account_deletion_requests(1);
  PERFORM public.finalize_account_deletion(
    v_random_user, false, 'authorization regression test');
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  SELECT to_jsonb(roster) INTO v_operator_row
    FROM platform.riverways_admins AS roster
   WHERE user_id = v_random_user;
  IF COALESCE((v_operator_row->>'active')::boolean, false) IS NOT TRUE
     OR COALESCE((v_operator_row->>'mfa_required')::boolean, false) IS NOT TRUE THEN
    SELECT pg_get_functiondef(
      'public.control_plane_set_riverways_admin(uuid,boolean)'::regprocedure
    ) INTO v_function_def;
    SELECT string_agg(
      format('%s: %s', trigger_row.tgname, pg_get_triggerdef(trigger_row.oid)),
      E'\\n'
    ) INTO v_trigger_info
      FROM pg_trigger AS trigger_row
     WHERE trigger_row.tgrelid = 'platform.riverways_admins'::regclass
       AND NOT trigger_row.tgisinternal;
    RAISE EXCEPTION
      'control-plane MFA persistence regression; row=%, jwt_role=%, current_user=%, effective_function=%, table_triggers=%',
      COALESCE(v_operator_row::text, '<missing>'), auth.jwt()->>'role', current_user,
      v_function_def, COALESCE(v_trigger_info, '<none>');
  END IF;

  -- Simulate a legacy roster row whose MFA flag was false. Reactivation must
  -- upgrade it rather than merely setting active=true.
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  UPDATE platform.riverways_admins
     SET mfa_required = false
   WHERE user_id = v_random_user;
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  IF NOT EXISTS (
    SELECT 1 FROM platform.riverways_admins
     WHERE user_id = v_random_user AND active IS TRUE AND mfa_required IS TRUE
  ) THEN
    RAISE EXCEPTION 'control-plane bridge did not restore MFA for a reactivated operator';
  END IF;
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);

  IF NOT has_function_privilege(
      'service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost EXECUTE access to its internal RPCs';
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
  INSERT INTO platform.riverways_admins(user_id, active, mfa_required)
  VALUES (v_random_user, true, true)
  ON CONFLICT (user_id) DO UPDATE SET active = true, mfa_required = true;

  -- MFA-required platform operators are denied at AAL1 and admitted only at
  -- AAL2. This mirrors the protected production roster's MFA requirement.
  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_random_user, 'aal', 'aal1')::text,
    true
  );
  IF public.is_riverways_admin() IS NOT FALSE
     OR public.is_platform_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'MFA-required River Ways roster member passed platform-admin gate at AAL1';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object('role', 'authenticated', 'sub', v_random_user, 'aal', 'aal2')::text,
    true
  );
  IF public.is_riverways_admin() IS NOT TRUE THEN
    RAISE EXCEPTION 'active MFA-verified protected River Ways roster member was not recognized';
  END IF;
  IF public.is_platform_admin() IS NOT TRUE THEN
    RAISE EXCEPTION 'active MFA-verified protected River Ways roster member was not recognized as platform admin';
  END IF;

  UPDATE platform.riverways_admins SET active = false WHERE user_id = v_random_user;
  IF public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'inactive protected River Ways roster member retained operator access';
  END IF;
  IF public.is_platform_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'inactive River Ways roster member retained platform-admin access';
  END IF;

  PERFORM set_config(
    'request.jwt.claims',
    json_build_object(
      'role', 'authenticated',
      'sub', '00000000-0000-0000-0000-000000000095'
    )::text,
    true
  );
  IF public.is_riverways_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'ordinary customer was recognized as a River Ways operator';
  END IF;
  IF public.is_platform_admin() IS NOT FALSE THEN
    RAISE EXCEPTION 'ordinary customer was recognized as platform admin';
  END IF;

  IF has_function_privilege('anon', 'public.is_riverways_admin()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.is_platform_admin()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anonymous role must not execute the platform-admin authority helper';
  END IF;
  IF NOT has_function_privilege('service_role', 'public.is_riverways_admin()', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.is_platform_admin()', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost platform-admin helper execution access';
  END IF;
END;
$test$;

ROLLBACK;
