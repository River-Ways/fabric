-- Regression contracts for multi-business requisition and field-visit actor resolution.
BEGIN;

DO $requisition_contract$
DECLARE
  v_definition text;
  v_old_count integer;
  v_new_count integer;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_requisition(text,uuid,text,numeric,jsonb,text,date,text,uuid)'::regprocedure
  ) INTO v_definition;

  SELECT count(*) INTO v_old_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'create_requisition'
    AND p.pronargs = 8;

  SELECT count(*) INTO v_new_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname = 'create_requisition'
    AND p.pronargs = 9;

  IF v_old_count <> 0 OR v_new_count <> 1
     OR position('s.business_id = p_business_id' IN v_definition) = 0
     OR position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.is_active IS TRUE' IN v_definition) = 0
     OR position('p_business_id uuid' IN v_definition) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: create_requisition must require one explicit business-scoped RPC signature';
  END IF;
END
$requisition_contract$;

DO $field_visit_contract$
DECLARE
  v_definition text;
  v_assignee_lookup integer;
  v_actor_lookup integer;
  v_business_scope integer;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_field_visit(uuid,text,text,text,numeric,numeric,numeric,timestamptz,text)'::regprocedure
  ) INTO v_definition;

  v_assignee_lookup := position(
    'WHERE s.id = p_assigned_staff_id' IN v_definition
  );
  v_actor_lookup := position(
    'FROM public.staff s' IN v_definition
  );
  v_business_scope := position(
    's.business_id = v_assignee.business_id' IN v_definition
  );

  IF v_assignee_lookup = 0 OR v_actor_lookup = 0 OR v_business_scope = 0
     OR v_assignee_lookup >= v_actor_lookup
     OR position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.is_active IS TRUE' IN v_definition) = 0
     OR position('s.active IS TRUE' IN v_definition) = 0
     OR position('v_staff.role IS NULL' IN v_definition) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: create_field_visit must resolve assignee tenant before caller authority';
  END IF;

  RAISE NOTICE
    'PASS: requisition and field-visit RPCs resolve the actor within the target business';
END
$field_visit_contract$;

ROLLBACK;
