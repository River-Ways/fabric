-- GovernanceHub uses this RPC to initialize the AI role architecture.
-- It must remain callable by an owner/admin, but not by anon or a non-member.
DO $ads_gate_seed_ai_roles_privileges$
DECLARE
  v_oid oid := to_regprocedure('public.seed_ai_roles(uuid)');
  v_def text;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'seed_ai_roles(uuid) is missing';
  END IF;
  IF has_function_privilege('anon', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute seed_ai_roles';
  END IF;
  IF NOT has_function_privilege('authenticated', v_oid, 'EXECUTE')
     OR NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'seed_ai_roles grants are incorrect';
  END IF;

  SELECT pg_get_functiondef(v_oid) INTO v_def;
  IF position('has_business_role' IN v_def) = 0
     OR position('owner' IN v_def) = 0
     OR position('admin' IN v_def) = 0
     OR position('search_path' IN v_def) = 0 THEN
    RAISE EXCEPTION 'seed_ai_roles is missing its tenant-admin/search_path guard';
  END IF;
END
$ads_gate_seed_ai_roles_privileges$;

-- A non-member authenticated user must be rejected before any insert occurs.
DO $ads_gate_seed_ai_roles_nonmember$
BEGIN
  PERFORM set_config(
    'request.jwt.claims',
    '{"role":"authenticated","sub":"00000000-0000-0000-0000-000000000001"}',
    true
  );
  IF auth.role() <> 'authenticated'
     OR auth.uid() IS DISTINCT FROM '00000000-0000-0000-0000-000000000001'::uuid THEN
    RAISE EXCEPTION 'CI auth shim did not resolve authenticated JWT claims';
  END IF;
  BEGIN
    PERFORM public.seed_ai_roles('00000000-0000-0000-0000-000000000099'::uuid);
    RAISE EXCEPTION 'non-member was able to seed AI roles';
  EXCEPTION
    WHEN SQLSTATE '42501' THEN
      NULL;
  END;
END
$ads_gate_seed_ai_roles_nonmember$;

-- Trusted service_role can use the server path; NULL business id should reach
-- the table's NOT NULL constraint rather than the caller-role guard.
DO $ads_gate_seed_ai_roles_service$
BEGIN
  PERFORM set_config('request.jwt.claims', '{"role":"service_role"}', true);
  IF auth.role() <> 'service_role' THEN
    RAISE EXCEPTION 'CI auth.role() shim ignored the service_role JWT claim';
  END IF;
  BEGIN
    PERFORM public.seed_ai_roles(NULL);
    RAISE EXCEPTION 'expected NULL business id to fail the table constraint';
  EXCEPTION
    WHEN SQLSTATE '23502' THEN
      NULL;
  END;
END
$ads_gate_seed_ai_roles_service$;
