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

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'business_event_handlers'
      AND indexname = 'business_event_handlers_event_type_handler_fn_key'
      AND indexdef ILIKE 'CREATE UNIQUE INDEX%'
  ) THEN
    RAISE EXCEPTION 'business_event_handlers uniqueness invariant is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.business_relationships(uuid,text,uuid,integer)'::regprocedure
      AND prosecdef
      AND pg_get_functiondef(oid) ILIKE '%assert_business_access%'
      AND pg_get_functiondef(oid) ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'business_relationships must remain SECURITY DEFINER with tenant membership guards';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.graph_overview(uuid)'::regprocedure
      AND prosecdef
      AND pg_get_functiondef(oid) ILIKE '%assert_business_access%'
      AND pg_get_functiondef(oid) ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'graph_overview must remain SECURITY DEFINER with tenant membership guards';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.business_search(text,text[],integer)'::regprocedure
      AND prosecdef
      AND pg_get_functiondef(oid) ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'business_search must remain SECURITY DEFINER with active staff membership scoping';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE oid = 'public.business_relationships_bidirectional(uuid,text,uuid,integer)'::regprocedure
      AND NOT prosecdef
      AND pg_get_functiondef(oid) ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'bidirectional graph traversal must remain SECURITY INVOKER and require active membership';
  END IF;

  IF has_function_privilege('anon',
    'public.business_relationships_bidirectional(uuid,text,uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon must not execute bidirectional graph traversal';
  END IF;

  IF NOT has_function_privilege('authenticated',
    'public.business_relationships_bidirectional(uuid,text,uuid,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'authenticated members must execute bidirectional graph traversal under RLS';
  END IF;
END
$test$;
