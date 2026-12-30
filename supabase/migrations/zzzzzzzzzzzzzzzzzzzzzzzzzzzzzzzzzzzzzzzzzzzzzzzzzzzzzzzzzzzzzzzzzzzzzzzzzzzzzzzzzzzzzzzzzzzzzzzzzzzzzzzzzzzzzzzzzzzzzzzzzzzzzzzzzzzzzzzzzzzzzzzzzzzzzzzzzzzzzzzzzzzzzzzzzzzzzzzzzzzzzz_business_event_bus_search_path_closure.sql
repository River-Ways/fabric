-- Final-order search_path closure for the canonical event bus.
-- Event emission is reached from SECURITY DEFINER triggers with a restricted
-- caller search_path. Pin the event bus functions to a trusted, fixed path and
-- qualify relations so tenant event writes do not fail at runtime.
BEGIN;

CREATE OR REPLACE FUNCTION public.emit_business_event(
  p_business_id uuid,
  p_event_type text,
  p_entity_type text,
  p_entity_id uuid DEFAULT NULL::uuid,
  p_payload jsonb DEFAULT '{}'::jsonb,
  p_related_entities jsonb DEFAULT '[]'::jsonb,
  p_source text DEFAULT 'system'::text,
  p_actor_id uuid DEFAULT NULL::uuid,
  p_capture_mode text DEFAULT NULL::text,
  p_confidence numeric DEFAULT NULL::numeric
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
  v_hash text;
BEGIN
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  -- Retain the existing duplicate membership assertion as defense-in-depth;
  -- it is intentionally not broadened or relaxed in this search-path repair.
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business';
  END IF;

  v_hash := md5(
    coalesce(p_business_id::text, '') || '|' || p_event_type || '|' ||
    coalesce(p_entity_id::text, '') || '|' || p_payload::text
  );

  SELECT e.id
    INTO v_id
  FROM public.business_events AS e
  WHERE e.business_id = p_business_id
    AND e.event_type = p_event_type
    AND coalesce(e.entity_id::text, '') = coalesce(p_entity_id::text, '')
    AND md5(
      coalesce(e.business_id::text, '') || '|' || e.event_type || '|' ||
      coalesce(e.entity_id::text, '') || '|' || e.payload::text
    ) = v_hash
  ORDER BY e.occurred_at DESC
  LIMIT 1;

  IF v_id IS NOT NULL THEN
    RETURN v_id;
  END IF;

  INSERT INTO public.business_events (
    business_id, event_type, entity_type, entity_id, payload,
    related_entities, source, actor_id, capture_mode, confidence
  ) VALUES (
    p_business_id, p_event_type, p_entity_type, p_entity_id, p_payload,
    p_related_entities, p_source, p_actor_id, p_capture_mode, p_confidence
  )
  RETURNING id INTO v_id;

  PERFORM public.process_business_event(v_id);
  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.process_business_event(p_event_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  ev record;
  h record;
  v_err text;
BEGIN
  -- Preserve the established per-event transaction lock and retry contract.
  PERFORM pg_advisory_xact_lock(hashtext('business_event'), hashtext(p_event_id::text));

  SELECT e.* INTO ev
  FROM public.business_events AS e
  WHERE e.id = p_event_id;
  IF NOT FOUND THEN
    RETURN;
  END IF;

  IF ev.processed IS TRUE AND coalesce(ev.processing_error, '') = '' THEN
    RETURN;
  END IF;

  UPDATE public.business_events
     SET processed = false,
         processing_error = NULL
   WHERE id = p_event_id;

  FOR h IN
    SELECT handler.handler_fn
    FROM public.business_event_handlers AS handler
    WHERE handler.event_type = ev.event_type
      AND handler.is_active
    ORDER BY handler.run_order
  LOOP
    BEGIN
      EXECUTE format('SELECT public.%I(%L)', h.handler_fn, p_event_id);
    EXCEPTION WHEN OTHERS THEN
      v_err := SQLERRM;
      UPDATE public.business_events
         SET processing_error = coalesce(processing_error, '') ||
             h.handler_fn || ': ' || v_err || E'\\n'
       WHERE id = p_event_id;
    END;
  END LOOP;

  BEGIN
    PERFORM public.run_workflows_for_business_event(p_event_id);
  EXCEPTION WHEN OTHERS THEN
    v_err := SQLERRM;
    UPDATE public.business_events
       SET processing_error = coalesce(processing_error, '') ||
           'workflow_bridge: ' || v_err || E'\\n'
     WHERE id = p_event_id;
  END;

  UPDATE public.business_events
     SET processed = true,
         processed_at = now()
   WHERE id = p_event_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.handler_update_entity_freshness(p_event_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  ev record;
BEGIN
  SELECT e.* INTO ev
  FROM public.business_events AS e
  WHERE e.id = p_event_id;

  IF NOT FOUND OR ev.entity_id IS NULL THEN
    RETURN;
  END IF;

  INSERT INTO public.entity_freshness (
    business_id, entity_type, entity_id, last_event_type,
    last_event_at, last_event_id
  ) VALUES (
    ev.business_id, ev.entity_type, ev.entity_id, ev.event_type,
    ev.occurred_at, ev.id
  )
  ON CONFLICT (business_id, entity_type, entity_id)
  DO UPDATE SET
    last_event_type = EXCLUDED.last_event_type,
    last_event_at = EXCLUDED.last_event_at,
    last_event_id = EXCLUDED.last_event_id,
    updated_at = now();
END;
$function$;

COMMENT ON FUNCTION public.emit_business_event(uuid,text,text,uuid,jsonb,jsonb,text,uuid,text,numeric) IS
  'Canonical idempotent business event emitter. Fixed trusted search_path; fully qualified event bus relations.';
COMMENT ON FUNCTION public.process_business_event(uuid) IS
  'Canonical event dispatcher. Fixed trusted search_path; fully qualified event bus relations.';
COMMENT ON FUNCTION public.handler_update_entity_freshness(uuid) IS
  'Canonical event freshness handler. Fixed trusted search_path; fully qualified event bus relations.';

COMMIT;
