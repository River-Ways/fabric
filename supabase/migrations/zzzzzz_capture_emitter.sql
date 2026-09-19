-- Restore user-initiated capture without reopening the blanket emitter.
--
-- THE DEFECT
-- zz_rpc_tenant_guards_closure revoked EXECUTE on public.emit_business_event
-- from PUBLIC, authenticated and anon, leaving only service_role. That was the
-- right instinct — emit_business_event is SECURITY DEFINER and runs the
-- downstream handlers, so leaving it open to every authenticated caller let any
-- member write business records through process_business_event without touching
-- RLS. But it also cut off the one legitimate caller class: the user's own
-- capture. mobile/src/lib/businessOS.ts raiseEvent() and the two web wrappers
-- (src/lib/businessOS.ts, src/lib/platform/businessEvents.ts) all call it
-- directly, so mobile Capture — the flagship "tell Avenize what happened"
-- screen — cannot record anything. Verified against the live project:
-- POST /rest/v1/rpc/emit_business_event returns 42501 permission denied.
--
-- THE FIX
-- A separate, client-shaped entry point rather than re-granting the raw emitter.
-- record_business_capture() derives what a client must never choose for itself:
--   * the caller's business membership is checked (the authorization boundary);
--   * source is forced to 'staff' — a client cannot claim 'system',
--     'automation', 'integration' or 'ai_gateway';
--   * actor_id is forced to auth.uid() — a client cannot attribute its capture
--     to another person;
--   * an entity_id that is not a UUID becomes NULL instead of raising, because
--     capture parses free text and its extracted ids are not always UUIDs.
-- emit_business_event itself stays revoked, so the only path a browser has to
-- the event bus is one where the actor and the source are server-derived.
--
-- The emitted event still fans out to the handlers that make capture useful
-- (record propagation, relationship derivation, freshness) — that propagation is
-- the feature, and it is now scoped to a member acting as themselves on their
-- own business.

CREATE OR REPLACE FUNCTION public.record_business_capture(
  p_business_id      UUID,
  p_event_type       TEXT,
  p_entity_type      TEXT,
  p_entity_id        TEXT  DEFAULT NULL,
  p_payload          JSONB DEFAULT '{}'::jsonb,
  p_related_entities JSONB DEFAULT '[]'::jsonb,
  p_capture_mode     TEXT  DEFAULT NULL,
  p_confidence       NUMERIC DEFAULT NULL
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_actor   UUID := auth.uid();
  v_entity  UUID;
  v_event   UUID;
BEGIN
  IF v_actor IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '42501';
  END IF;

  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'A business is required' USING ERRCODE = '22004';
  END IF;

  IF p_event_type IS NULL OR btrim(p_event_type) = '' THEN
    RAISE EXCEPTION 'An event type is required' USING ERRCODE = '22004';
  END IF;

  -- The authorization boundary: the caller must belong to the business they are
  -- recording against. This is what stops a member of one business writing
  -- events — and therefore records — into another.
  IF NOT EXISTS (
    SELECT 1 FROM public.get_current_staff() cs
    WHERE cs.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized for this business' USING ERRCODE = '42501';
  END IF;

  -- Capture parses free text, so an extracted id is frequently absent or not a
  -- UUID. Treat anything unparseable as "no entity yet" rather than failing the
  -- user's capture on a formatting detail.
  v_entity := CASE
    WHEN p_entity_id IS NULL OR btrim(p_entity_id) = '' THEN NULL
    WHEN p_entity_id ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      THEN p_entity_id::UUID
    ELSE NULL
  END;

  -- The event bus stores the actor and source for later attribution, so they are
  -- decided here rather than accepted from the caller.
  v_event := public.emit_business_event(
    p_business_id,
    p_event_type,
    COALESCE(NULLIF(btrim(COALESCE(p_entity_type, '')), ''), 'unknown'),
    v_entity,
    COALESCE(p_payload, '{}'::jsonb)
      || jsonb_build_object('_captured_by', v_actor::TEXT),
    COALESCE(p_related_entities, '[]'::jsonb),
    'staff',
    v_actor,
    p_capture_mode,
    p_confidence
  );

  RETURN v_event;
END;
$function$;

DO $do$
BEGIN
  EXECUTE 'REVOKE ALL ON FUNCTION public.record_business_capture(UUID, TEXT, TEXT, TEXT, JSONB, JSONB, TEXT, NUMERIC) FROM PUBLIC';
  EXECUTE 'REVOKE ALL ON FUNCTION public.record_business_capture(UUID, TEXT, TEXT, TEXT, JSONB, JSONB, TEXT, NUMERIC) FROM anon';
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.record_business_capture(UUID, TEXT, TEXT, TEXT, JSONB, JSONB, TEXT, NUMERIC) TO authenticated';
EXCEPTION WHEN undefined_function THEN NULL;
END
$do$;

COMMENT ON FUNCTION public.record_business_capture(UUID, TEXT, TEXT, TEXT, JSONB, JSONB, TEXT, NUMERIC) IS
  'Client entry point for user-initiated capture. Verifies business membership, then forces source=staff and actor_id=auth.uid() before delegating to emit_business_event. emit_business_event itself remains revoked from authenticated; this is the only client path to the event bus.';