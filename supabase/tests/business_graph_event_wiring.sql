-- Business graph event-wiring invariants.
-- Run after 20261107162000_business_graph_event_derivation_repair.sql
-- in a disposable PostgreSQL 17/Supabase rehearsal database.
DO $test$
DECLARE
  v_handler_security_definer BOOLEAN;
  v_registered INTEGER;
BEGIN
  IF to_regprocedure('public.handler_derive_relationships(uuid)') IS NULL THEN
    RAISE EXCEPTION 'relationship derivation handler is missing';
  END IF;

  IF to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'canonical link_entities writer is missing';
  END IF;

  SELECT prosecdef INTO v_handler_security_definer
  FROM pg_proc
  WHERE oid = 'public.handler_derive_relationships(uuid)'::regprocedure;

  IF v_handler_security_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'relationship derivation handler must remain SECURITY DEFINER for event dispatch';
  END IF;

  IF has_function_privilege('authenticated',
    'public.handler_derive_relationships(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated clients must not invoke internal graph event handlers';
  END IF;

  SELECT COUNT(*) INTO v_registered
  FROM public.business_event_handlers
  WHERE handler_fn = 'handler_derive_relationships'
    AND is_active
    AND event_type IN ('DealWon', 'PaymentReceived', 'EmployeeJoined', 'lead_created', 'task_created');

  IF v_registered <> 5 THEN
    RAISE EXCEPTION 'expected five active graph event registrations; found %', v_registered;
  END IF;
END
$test$;
