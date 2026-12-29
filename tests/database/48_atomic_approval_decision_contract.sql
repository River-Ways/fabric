-- Contract-level regression for the atomic approval decision boundary.
-- Authenticated runtime approval journeys are exercised separately in 49_atomic_approval_decision_runtime.sql.
\set ON_ERROR_STOP on
DO $$
DECLARE
  v_proc regprocedure := to_regprocedure('public.decide_approval(uuid,text,text)');
  v_definer boolean;
  v_definition text;
  v_required text;
BEGIN
  IF v_proc IS NULL THEN RAISE EXCEPTION 'decide_approval(uuid,text,text) is missing'; END IF;
  SELECT p.prosecdef INTO v_definer FROM pg_proc p WHERE p.oid = v_proc;
  IF v_definer IS DISTINCT FROM TRUE THEN RAISE EXCEPTION 'decide_approval must be SECURITY DEFINER'; END IF;
  IF has_function_privilege('anon', v_proc, 'EXECUTE') THEN RAISE EXCEPTION 'anon must not execute decide_approval'; END IF;
  IF has_function_privilege('authenticated', v_proc, 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must execute decide_approval';
  END IF;
  v_definition := pg_get_functiondef(v_proc);
  FOREACH v_required IN ARRAY ARRAY[
    'auth.uid()', 'FOR UPDATE', 'can_act_on_approval', 'enforce_approval',
    'can_approve', 'check_separation_of_duties', '''reject''', 'v_actor_count',
    'INSERT INTO public.approval_actions', 'UPDATE public.approvals',
    'emit_business_event', 'approval_step_approved', 'approval_approved', 'approval_rejected',
    'start_approval_protocol_internal', 'handler_start_approval_protocol'
  ] LOOP
    IF position(lower(v_required) IN lower(v_definition)) = 0 THEN
      RAISE EXCEPTION 'decide_approval is missing required contract: %', v_required;
    END IF;
  END LOOP;
  IF position('p_approver_id' IN lower(v_definition)) > 0 THEN
    RAISE EXCEPTION 'decide_approval must not accept a browser-supplied approver ID';
  END IF;
  IF to_regprocedure('public.start_approval_protocol(uuid,uuid,uuid)') IS NULL THEN
    RAISE EXCEPTION 'start_approval_protocol(uuid,uuid,uuid) is missing';
  END IF;
  v_definition := pg_get_functiondef('public.start_approval_protocol(uuid,uuid,uuid)'::regprocedure);
  FOREACH v_required IN ARRAY ARRAY[
    'auth.uid()', 'get_current_staff()', 'p_initiator_id IS DISTINCT FROM v_actor_id',
    'a.status = ''approved'''
  ] LOOP
    IF position(lower(v_required) IN lower(v_definition)) = 0 THEN
      RAISE EXCEPTION 'start_approval_protocol is missing required contract: %', v_required;
    END IF;
  END LOOP;
  IF has_function_privilege('anon', 'public.start_approval_protocol(uuid,uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute start_approval_protocol';
  END IF;
  IF has_function_privilege('authenticated', 'public.start_approval_protocol(uuid,uuid,uuid)', 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must execute start_approval_protocol';
  END IF;
  RAISE NOTICE 'PASS: atomic approval decision and authenticated protocol contracts are present';
END
$$;
