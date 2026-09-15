CREATE OR REPLACE FUNCTION public.handler_global_business_event(p_event_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, extensions, pg_temp
AS $function$
BEGIN
  -- Canonical event fan-out: keep graph and freshness derived from the same event log.
  PERFORM public.handler_derive_relationships(p_event_id);
  PERFORM public.handler_update_entity_freshness(p_event_id);

  -- Operational intelligence is delegated to the existing handler. It is a no-op
  -- for event types outside its supported signal set.
  PERFORM public.handler_operational_intelligence_event(p_event_id);
END;
$function$;

REVOKE ALL ON FUNCTION public.handler_global_business_event(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.handler_global_business_event(uuid) TO authenticated, service_role;

INSERT INTO public.business_event_handlers (event_type, handler_fn, run_order, is_active)
SELECT ec.event_type, 'handler_global_business_event', 100, true
FROM public.business_os_event_contracts ec
WHERE ec.enabled
  AND NOT EXISTS (
    SELECT 1
    FROM public.business_event_handlers h
    WHERE h.event_type = ec.event_type
      AND h.handler_fn = 'handler_global_business_event'
  );
