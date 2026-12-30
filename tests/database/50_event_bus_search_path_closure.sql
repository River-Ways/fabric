-- The event bus is called from SECURITY DEFINER triggers that may run with
-- an empty caller search_path. Its own entry points must therefore be fixed
-- and schema-qualified rather than inheriting the trigger's restricted path.
DO $$
DECLARE
  v_signature text;
  v_oid oid;
  v_config text[];
  v_def text;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'public.emit_business_event(uuid,text,text,uuid,jsonb,jsonb,text,uuid,text,numeric)',
    'public.process_business_event(uuid)',
    'public.handler_update_entity_freshness(uuid)'
  ] LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Event bus function missing: %', v_signature;
    END IF;

    SELECT p.proconfig, pg_get_functiondef(p.oid)
      INTO v_config, v_def
    FROM pg_proc AS p
    WHERE p.oid = v_oid;

    IF v_config IS NULL OR NOT ('search_path=""' = ANY(v_config)) THEN
      RAISE EXCEPTION 'Event bus function must pin an empty search_path: % (%).',
        v_signature, coalesce(array_to_string(v_config, ','), '<unset>');
    END IF;

    IF v_signature LIKE '%emit_business_event%' AND (
      position('public.business_events' in v_def) = 0
      OR position('public.process_business_event' in v_def) = 0
    ) THEN
      RAISE EXCEPTION 'Event emitter must qualify event table and dispatcher';
    ELSIF v_signature LIKE '%process_business_event%' AND (
      position('public.business_events' in v_def) = 0
      OR position('public.business_event_handlers' in v_def) = 0
      OR position('public.%I' in v_def) = 0
      OR position('pg_advisory_xact_lock' in v_def) = 0
      OR position('public.run_workflows_for_business_event' in v_def) = 0
    ) THEN
      RAISE EXCEPTION 'Event dispatcher must preserve its lock, handler dispatch and workflow bridge';
    ELSIF v_signature LIKE '%handler_update_entity_freshness%' AND (
      position('public.business_events' in v_def) = 0
      OR position('public.entity_freshness' in v_def) = 0
    ) THEN
      RAISE EXCEPTION 'Freshness handler must qualify event/freshness relations';
    END IF;
  END LOOP;
END;
$$;

SELECT 'PASS: event bus entry points pin empty search_path and qualify relations' AS result;
