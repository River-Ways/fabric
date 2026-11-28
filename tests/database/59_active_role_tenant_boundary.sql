-- clear_active_role must scope owner/admin authority to the target's business.
DO $test$
DECLARE
  v_definition text;
BEGIN
  v_definition := pg_get_functiondef('public.clear_active_role(uuid)'::regprocedure);

  IF position('v_caller.business_id = v_target.business_id' IN v_definition) = 0
     OR position('v_caller.role IN' IN v_definition) = 0
     OR position('v_caller.id <> v_target.id' IN v_definition) = 0
     OR position('SECURITY DEFINER' IN upper(v_definition)) = 0
     OR position('search_path' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'FAIL: clear_active_role lacks same-business owner/admin authorization or pinned SECURITY DEFINER configuration';
  END IF;

  IF NOT has_function_privilege('authenticated', 'public.clear_active_role(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'FAIL: authenticated role-reset RPC access was removed';
  END IF;

  RAISE NOTICE 'PASS: clear_active_role cannot cross business boundaries';
END
$test$;
