-- Behavioural checks for service-only SECURITY DEFINER RPCs.
-- Run inside a transaction so a service-role claim cannot leave test mutations.
BEGIN;

DO $test$
DECLARE
  v_random_user uuid := '00000000-0000-0000-0000-000000000099';
  v_rows integer;
  v_admin_active boolean;
  v_mfa_required boolean;
BEGIN
  -- Disposable auth identity is transaction-scoped and rolled back at the end.
  INSERT INTO auth.users (id, aud, role, email, encrypted_password, created_at, updated_at)
  VALUES (v_random_user, 'authenticated', 'authenticated',
          'riverways-admin-probe@example.invalid', '', now(), now())
  ON CONFLICT (id) DO NOTHING;

  -- Anonymous JWT must be denied by the function body, not merely by grants.
  PERFORM set_config('request.jwt.claims', json_build_object('role', 'anon')::text, false);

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

  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
    RAISE EXCEPTION 'authenticated caller reached River Ways platform-admin bridge';
  EXCEPTION WHEN SQLSTATE '42501' THEN
    NULL;
  END;

  SELECT count(*) INTO v_rows
  FROM public.refresh_business_metrics('00000000-0000-0000-0000-000000000098');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'non-member authenticated caller received KPI refresh rows';
  END IF;

  -- Explicit service_role JWT must pass the function-level guard.
  -- Any data updates from the claim function are rolled back at the end.
  PERFORM set_config(
    'request.jwt.claims', json_build_object('role', 'service_role')::text, false);

  PERFORM * FROM public.claim_account_deletion_requests(1);
  PERFORM public.finalize_account_deletion(
    v_random_user, false, 'authorization regression test');
  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  SELECT active, mfa_required INTO v_admin_active, v_mfa_required
    FROM platform.riverways_admins WHERE user_id = v_random_user;
  IF v_admin_active IS NOT TRUE OR v_mfa_required IS NOT TRUE THEN
    RAISE EXCEPTION 'platform-admin provisioning must require MFA';
  END IF;

  PERFORM public.control_plane_set_riverways_admin(v_random_user, false);
  SELECT active, mfa_required INTO v_admin_active, v_mfa_required
    FROM platform.riverways_admins WHERE user_id = v_random_user;
  IF v_admin_active IS NOT FALSE OR v_mfa_required IS NOT TRUE THEN
    RAISE EXCEPTION 'platform-admin deactivation must preserve MFA requirement';
  END IF;

  IF has_schema_privilege('anon', 'platform', 'USAGE')
     OR has_schema_privilege('authenticated', 'platform', 'USAGE')
     OR has_table_privilege('anon', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('authenticated', 'platform.riverways_admins', 'SELECT')
     OR has_table_privilege('service_role', 'platform.riverways_admins', 'SELECT') THEN
    RAISE EXCEPTION 'platform-admin roster must not be directly readable by API roles';
  END IF;

  IF NOT has_function_privilege(
      'service_role', 'public.claim_account_deletion_requests(integer)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.finalize_account_deletion(uuid,boolean,text)', 'EXECUTE')
     OR NOT has_function_privilege(
      'service_role', 'public.control_plane_set_riverways_admin(uuid,boolean)', 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost EXECUTE access to its internal RPCs';
  END IF;
END;
$test$;

ROLLBACK;
