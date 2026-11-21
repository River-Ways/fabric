-- Exact-business authorization for timesheet decisions and final approval trigger.
DO $test$
DECLARE
  v_timesheet text;
  v_trigger text;
  v_config text[];
BEGIN
  IF to_regprocedure('public.decide_timesheet(uuid,text,uuid,text,uuid)') IS NULL
     OR to_regprocedure('public.decide_timesheet(uuid,text,uuid,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'TEST FAIL: explicit-business decide_timesheet signature is missing or legacy overload remains';
  END IF;

  SELECT pg_get_functiondef(
    'public.decide_timesheet(uuid,text,uuid,text,uuid)'::regprocedure
  ) INTO v_timesheet;
  SELECT pg_get_functiondef(
    'public.enforce_approval_on_status_change()'::regprocedure
  ) INTO v_trigger;
  SELECT p.proconfig INTO v_config
  FROM pg_proc p
  WHERE p.oid = 'public.enforce_approval_on_status_change()'::regprocedure;

  IF position('p_business_id' IN lower(v_timesheet)) = 0
     OR position('auth.uid()' IN lower(v_timesheet)) = 0
     OR position('s.business_id = v_resolved_business_id' IN lower(v_timesheet)) = 0
     OR position('coalesce(s.active, true)' IN lower(v_timesheet)) = 0
     OR position('coalesce(s.is_active, true)' IN lower(v_timesheet)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: timesheet decision does not bind the actor to the selected business';
  END IF;

  IF position('auth.uid()' IN lower(v_trigger)) = 0
     OR position('new.business_id' IN lower(v_trigger)) = 0
     OR position('public.enforce_approval' IN lower(v_trigger)) = 0
     OR position('new.requester_id' IN lower(v_trigger)) > 0
     OR v_config IS NULL
     OR NOT EXISTS (SELECT 1 FROM unnest(v_config) c WHERE c LIKE 'search_path=%') THEN
    RAISE EXCEPTION 'TEST FAIL: approval trigger is not actor-bound or has no pinned search_path';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_trigger t
    WHERE t.tgrelid = 'public.approvals'::regclass
      AND t.tgname = 'approvals_enforce_gate'
      AND NOT t.tgisinternal
      AND t.tgenabled <> 'D'
  ) THEN
    RAISE EXCEPTION 'TEST FAIL: approvals enforcement trigger is absent or disabled';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: decide_timesheet grants are not authenticated-only';
  END IF;

  RAISE NOTICE 'PASS: timesheet decisions and approval trigger are actor- and business-bound';
END
$test$;
