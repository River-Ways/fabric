-- Shared membership resolvers must fail closed on either inactive or NULL flag.
BEGIN;
DO $shared_membership_helpers$
DECLARE v_def text;
BEGIN
 SELECT pg_get_functiondef('public.get_current_staff()'::regprocedure) INTO v_def;
 IF position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0
   OR position('COALESCE(s.is_active' IN v_def)>0
   OR position('COALESCE(s.active' IN v_def)>0
   OR position('SET search_path' IN v_def)=0 THEN
   RAISE EXCEPTION 'TEST FAIL: get_current_staff is not strict and pinned';
 END IF;
 SELECT pg_get_functiondef('public.get_current_accessible_businesses()'::regprocedure) INTO v_def;
 IF position('s.is_active IS TRUE' IN v_def)=0
   OR position('s.active IS TRUE' IN v_def)=0
   OR position('SET search_path' IN v_def)=0 THEN
   RAISE EXCEPTION 'TEST FAIL: direct membership resolver is not strict and pinned';
 END IF;
 IF NOT has_function_privilege('authenticated','public.get_current_staff()','EXECUTE')
   OR has_function_privilege('anon','public.get_current_staff()','EXECUTE')
   OR NOT has_function_privilege('authenticated','public.get_current_accessible_businesses()','EXECUTE')
   OR has_function_privilege('anon','public.get_current_accessible_businesses()','EXECUTE') THEN
   RAISE EXCEPTION 'TEST FAIL: membership helper grants are not restricted';
 END IF;
 RAISE NOTICE 'PASS: shared membership resolvers require both active flags';
END;
$shared_membership_helpers$;
ROLLBACK;
