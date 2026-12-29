-- Contract-level regression for the atomic approval decision boundary.
-- Authenticated runtime approval journeys are exercised separately in 49_atomic_approval_decision_runtime.sql.
\set ON_ERROR_STOP on
DO $$
DECLARE
  v_proc regprocedure := to_regprocedure('public.decide_approval(uuid,text,text)');
  v_definer boolean;
  v_definition text;
  v_protocol_definition text;
  v_handler_definition text;
  v_internal regprocedure := to_regprocedure('public.start_approval_protocol_internal(uuid,uuid,uuid,uuid)');
  v_handler regprocedure := to_regprocedure('public.handler_start_approval_protocol(uuid)');
  v_retry_worker regprocedure := to_regprocedure('public.retry_failed_approval_events(integer)');
  v_retry_definition text;
  v_required text;
  v_cron_scheduled boolean;
BEGIN
  IF v_proc IS NULL THEN RAISE EXCEPTION 'decide_approval(uuid,text,text) is missing'; END IF;
  IF has_table_privilege('authenticated', 'public.approval_actions', 'INSERT')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'DELETE')
     OR has_table_privilege('authenticated', 'public.approval_actions', 'TRUNCATE') THEN
    RAISE EXCEPTION 'authenticated must not mutate approval_actions outside decide_approval';
  END IF;
  IF has_table_privilege('authenticated', 'public.approval_actions', 'SELECT') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'authenticated must retain RLS-filtered approval_actions reads';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'approval_actions'
      AND cmd IN ('INSERT', 'UPDATE', 'ALL')
  ) THEN
    RAISE EXCEPTION 'approval_actions must not expose direct client write policies';
  END IF;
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
    'emit_business_event', 'approval_step_approved', 'approval_approved', 'approval_rejected'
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
    'start_approval_protocol_internal', 'approval_approved'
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

  IF v_internal IS NULL OR v_handler IS NULL THEN
    RAISE EXCEPTION 'internal protocol or event handler function is missing';
  END IF;
  SELECT prosecdef INTO v_definer FROM pg_proc WHERE oid = v_internal;
  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'start_approval_protocol_internal must be SECURITY DEFINER';
  END IF;
  SELECT prosecdef INTO v_definer FROM pg_proc WHERE oid = v_handler;
  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'handler_start_approval_protocol must be SECURITY DEFINER';
  END IF;
  IF has_function_privilege('authenticated', v_internal, 'EXECUTE')
     OR has_function_privilege('anon', v_internal, 'EXECUTE')
     OR has_function_privilege('service_role', v_internal, 'EXECUTE') THEN
    RAISE EXCEPTION 'internal protocol starter must not be executable by API roles';
  END IF;
  IF has_function_privilege('authenticated', v_handler, 'EXECUTE')
     OR has_function_privilege('anon', v_handler, 'EXECUTE')
     OR has_function_privilege('service_role', v_handler, 'EXECUTE') THEN
    RAISE EXCEPTION 'protocol event handler must not be executable by API roles';
  END IF;

  v_protocol_definition := pg_get_functiondef(v_internal);
  FOREACH v_required IN ARRAY ARRAY[
    'pg_advisory_xact_lock', 'be.event_type = ''approval_approved''',
    'a.status = ''approved''', 'aa.action = ''approve''',
    'approval_action_id', 'approval_event_id', 'advance_action_step'
  ] LOOP
    IF position(lower(v_required) IN lower(v_protocol_definition)) = 0 THEN
      RAISE EXCEPTION 'internal protocol starter is missing required contract: %', v_required;
    END IF;
  END LOOP;

  v_handler_definition := pg_get_functiondef(v_handler);
  FOREACH v_required IN ARRAY ARRAY[
    'approval_approved', 'approval_id', 'start_approval_protocol_internal'
  ] LOOP
    IF position(lower(v_required) IN lower(v_handler_definition)) = 0 THEN
      RAISE EXCEPTION 'protocol event handler is missing required contract: %', v_required;
    END IF;
  END LOOP;

  IF NOT EXISTS (
    SELECT 1 FROM public.business_event_handlers
    WHERE event_type = 'approval_approved'
      AND handler_fn = 'handler_start_approval_protocol'
      AND is_active IS TRUE
      AND run_order = 20
  ) THEN
    RAISE EXCEPTION 'final approval event is not wired to the protocol handler';
  END IF;

  IF v_retry_worker IS NULL THEN
    RAISE EXCEPTION 'bounded approval-event retry worker is missing';
  END IF;
  SELECT prosecdef INTO v_definer FROM pg_proc WHERE oid = v_retry_worker;
  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'approval-event retry worker must be SECURITY DEFINER';
  END IF;
  IF has_function_privilege('anon', v_retry_worker, 'EXECUTE')
     OR has_function_privilege('authenticated', v_retry_worker, 'EXECUTE') THEN
    RAISE EXCEPTION 'approval-event retry worker must not be executable by browser roles';
  END IF;
  IF has_function_privilege('service_role', v_retry_worker, 'EXECUTE') IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'service_role must execute the approval-event retry worker';
  END IF;
  v_retry_definition := pg_get_functiondef(v_retry_worker);
  FOREACH v_required IN ARRAY ARRAY[
    'approval_step_approved', 'approval_approved', 'approval_rejected',
    'next_retry_at', 'dead_lettered', 'pg_advisory_xact_lock', 'FOR UPDATE',
    'process_business_event'
  ] LOOP
    IF position(lower(v_required) IN lower(v_retry_definition)) = 0 THEN
      RAISE EXCEPTION 'approval-event retry worker is missing required contract: %', v_required;
    END IF;
  END LOOP;

  IF position('pg_advisory_xact_lock' IN lower(v_retry_definition)) = 0
     OR position('for update' IN lower(v_retry_definition)) = 0
     OR position('pg_advisory_xact_lock' IN lower(v_retry_definition))
        >= position('for update' IN lower(v_retry_definition)) THEN
    RAISE EXCEPTION 'approval-event retry worker must acquire the event advisory lock before the row lock';
  END IF;

  -- pg_cron is optional in isolated CI databases. Use dynamic SQL so a
  -- missing cron schema is not parsed as a hard relation dependency.
  IF to_regclass('cron.job') IS NOT NULL THEN
    BEGIN
      EXECUTE $query$
        SELECT EXISTS (
          SELECT 1 FROM cron.job
          WHERE jobname = 'avenize-failed-approval-events'
            AND schedule = '*/5 * * * *'
            AND command ILIKE '%retry_failed_approval_events%'
        )
      $query$ INTO v_cron_scheduled;
    EXCEPTION
      WHEN undefined_table OR insufficient_privilege THEN
        v_cron_scheduled := NULL;
    END;
    IF v_cron_scheduled IS FALSE THEN
      RAISE EXCEPTION 'approval-event retry worker is not scheduled every five minutes';
    END IF;
  END IF;

  RAISE NOTICE 'PASS: atomic decision, event-driven protocol and bounded retry privilege contracts are present';
END
$$;
