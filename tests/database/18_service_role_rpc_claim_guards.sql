-- Behavioural checks for service-only SECURITY DEFINER RPCs.
-- Run inside a transaction so a service-role claim cannot leave test mutations.
BEGIN;

DO $test$
DECLARE
  v_random_user uuid := '00000000-0000-0000-0000-000000000099';
  v_customer_user uuid := '00000000-0000-0000-0000-000000000096';
  v_admin_email text := 'avenize-cert-1234567890@example.com';
  v_rows integer;
  v_mfa_required boolean;
  v_is_admin boolean;
  v_status jsonb;
BEGIN
  -- Disposable auth identity is transaction-scoped and rolled back at the end.
  INSERT INTO auth.users (id, email, encrypted_password, created_at)
  VALUES (v_random_user, v_admin_email, '', now())
  ON CONFLICT (id) DO NOTHING;
  INSERT INTO auth.users (id, email, encrypted_password, created_at)
  VALUES (v_customer_user, 'customer-probe@example.invalid', '', now())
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
  BEGIN
    PERFORM public.control_plane_set_riverways_admin(v_customer_user, true);
    RAISE EXCEPTION 'control-plane bridge promoted a non-disposable customer identity';
  EXCEPTION WHEN SQLSTATE '42501' THEN NULL;
  END;

  PERFORM public.control_plane_set_riverways_admin(v_random_user, true);
  SELECT mfa_required INTO v_mfa_required
    FROM public.riverways_admins
   WHERE lower(email) = lower(v_admin_email) AND added_by = 'control-plane';
  IF v_mfa_required IS NOT TRUE THEN
    RAISE EXCEPTION 'River Ways platform-admin roster must require MFA';
  END IF;

  PERFORM set_config('request.jwt.claim.sub', v_random_user::text, false);
  PERFORM set_config('request.jwt.claim.email', v_admin_email, false);
  PERFORM set_config('request.jwt.claims',
    json_build_object('role','authenticated','sub',v_random_user::text,'email',v_admin_email,'aal','aal1')::text,false);
  SELECT public.riverways_admin_access_status() INTO v_status;
  IF v_status->>'is_admin_member' IS DISTINCT FROM 'true'
     OR v_status->>'mfa_required' IS DISTINCT FROM 'true'
     OR v_status->>'aal' IS DISTINCT FROM 'aal1' THEN
    RAISE EXCEPTION 'MFA setup status must identify the authorized admin without granting access';
  END IF;
  SELECT public.is_riverways_admin() INTO v_is_admin;
  IF v_is_admin IS NOT FALSE THEN
    RAISE EXCEPTION 'River Ways admin gate accepted password-only aal1';
  END IF;

  PERFORM set_config('request.jwt.claims',
    json_build_object('role','authenticated','sub',v_random_user::text,'email',v_admin_email,'aal','aal2')::text,false);
  SELECT public.riverways_admin_access_status() INTO v_status;
  IF v_status->>'is_admin_member' IS DISTINCT FROM 'true'
     OR v_status->>'mfa_required' IS DISTINCT FROM 'true'
     OR v_status->>'aal' IS DISTINCT FROM 'aal2' THEN
    RAISE EXCEPTION 'MFA setup status did not report the verified aal2 session';
  END IF;
  SELECT public.is_riverways_admin() INTO v_is_admin;
  IF v_is_admin IS NOT TRUE THEN
    RAISE EXCEPTION 'River Ways admin gate rejected MFA-verified aal2';
  END IF;

  PERFORM set_config('request.jwt.claims', json_build_object('role','service_role')::text, false);
  PERFORM public.control_plane_set_riverways_admin(v_random_user, false);
  SELECT count(*) INTO v_rows FROM public.riverways_admins
   WHERE lower(email)=lower(v_admin_email) AND added_by='control-plane';
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'disposable admin roster entry was not removed';
  END IF;

  IF has_table_privilege('anon','public.riverways_admins','SELECT')
     OR has_table_privilege('authenticated','public.riverways_admins','SELECT')
     OR has_table_privilege('service_role','public.riverways_admins','SELECT')
     OR has_table_privilege('service_role','public.riverways_admins','INSERT')
     OR has_table_privilege('service_role','public.riverways_admins','UPDATE')
     OR has_table_privilege('service_role','public.riverways_admins','DELETE') THEN
    RAISE EXCEPTION 'River Ways roster must not be directly accessible to API roles';
  END IF;

  IF has_function_privilege('anon','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR has_function_privilege('authenticated','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.control_plane_set_riverways_admin(uuid,boolean)','EXECUTE')
     OR has_function_privilege('anon','public.is_riverways_admin()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.is_riverways_admin()','EXECUTE')
     OR has_function_privilege('anon','public.riverways_admin_access_status()','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.riverways_admin_access_status()','EXECUTE') THEN
    RAISE EXCEPTION 'River Ways admin RPC grants violate the service-role/MFA contract';
  END IF;

  IF NOT has_function_privilege('service_role','public.claim_account_deletion_requests(integer)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.finalize_account_deletion(uuid,boolean,text)','EXECUTE') THEN
    RAISE EXCEPTION 'service_role lost EXECUTE access to its internal RPCs';
  END IF;
END;
$test$;

ROLLBACK;
