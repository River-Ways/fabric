-- Field visit creation must bind actor and assignee to one explicit business.
DO $test$
DECLARE
  v_definition text;
BEGIN
  IF to_regprocedure('public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: explicit-business create_field_visit signature is missing';
  END IF;
  IF to_regprocedure('public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: legacy ambiguous create_field_visit signature remains callable';
  END IF;

  SELECT pg_get_functiondef(
    'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)'::regprocedure
  ) INTO v_definition;

  IF position('auth.uid()' IN lower(v_definition)) = 0
     OR position('s.business_id = v_business_id' IN lower(v_definition)) = 0
     OR position('s.id = p_assigned_staff_id' IN lower(v_definition)) = 0
     OR position('v_actor_count <> 1' IN lower(v_definition)) = 0
     OR position('coalesce(s.active, true)' IN lower(v_definition)) = 0
     OR position('coalesce(s.is_active, true)' IN lower(v_definition)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: field visit creation is not caller- and business-bound';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: field visit creation grants are not restricted to authenticated users';
  END IF;

  RAISE NOTICE 'PASS: field visit creation requires an active actor and assignee in the selected business';
END
$test$;
