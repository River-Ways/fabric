-- Harden the internal event emitter against actor spoofing even if an
-- EXECUTE grant is accidentally widened in a future migration.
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
SET search_path = public, extensions, auth, pg_temp
AS $function$
DECLARE
  v_id uuid;
  v_hash text;
BEGIN
  IF NOT public.is_business_member(p_business_id) THEN
    RAISE EXCEPTION 'Unauthorized: not a member of this business'
      USING ERRCODE = '42501';
  END IF;

  -- Browser-originated direct calls are not the supported capture interface.
  -- The authenticated wrapper must derive both source and actor from the session.
  -- Trigger-originated events may have a NULL actor, but cannot name another user.
  IF COALESCE(auth.role(), '') = 'authenticated' THEN
    IF pg_trigger_depth() = 0 THEN
      IF p_source IS DISTINCT FROM 'staff'
         OR p_actor_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Authenticated event actor/source must match the session'
          USING ERRCODE = '42501';
      END IF;
    ELSIF p_actor_id IS NOT NULL
       AND p_actor_id IS DISTINCT FROM auth.uid() THEN
      RAISE EXCEPTION 'Trigger event actor must match the session'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  v_hash := md5(
    COALESCE(p_business_id::text, '') || '|' || p_event_type || '|' ||
    COALESCE(p_entity_id::text, '') || '|' || p_payload::text
  );

  SELECT id INTO v_id
  FROM public.business_events
  WHERE business_id = p_business_id
    AND event_type = p_event_type
    AND COALESCE(entity_id::text, '') = COALESCE(p_entity_id::text, '')
    AND md5(
      COALESCE(business_id::text, '') || '|' || event_type || '|' ||
      COALESCE(entity_id::text, '') || '|' || payload::text
    ) = v_hash
  ORDER BY occurred_at DESC
  LIMIT 1;

  IF v_id IS NOT NULL THEN
    RETURN v_id;
  END IF;

  INSERT INTO public.business_events (
    business_id, event_type, entity_type, entity_id, payload,
    related_entities, source, actor_id, capture_mode, confidence
  ) VALUES (
    p_business_id, p_event_type, p_entity_type, p_entity_id,
    COALESCE(p_payload, '{}'::jsonb),
    COALESCE(p_related_entities, '[]'::jsonb),
    p_source, p_actor_id, p_capture_mode, p_confidence
  ) RETURNING id INTO v_id;

  -- Internal fan-out remains inside the SECURITY DEFINER boundary.
  PERFORM public.process_business_event(v_id);
  RETURN v_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.emit_business_event(uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.emit_business_event(uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric)
  TO service_role;

COMMENT ON FUNCTION public.emit_business_event(uuid, text, text, uuid, jsonb, jsonb, text, uuid, text, numeric) IS
  'Internal SECURITY DEFINER event writer. Authenticated capture must use record_business_capture; direct authenticated actor/source values are session-checked. Trigger events may use NULL actor; service-role automation remains trusted.';
