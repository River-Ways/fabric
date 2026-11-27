-- Connection and media-state events are client-reported evidence.
-- A manager must not be able to impersonate another participant's connection.
CREATE OR REPLACE FUNCTION public.record_meeting_participant_event(
  p_meeting_id UUID,
  p_participant_id UUID,
  p_event_type TEXT,
  p_metadata JSONB DEFAULT '{}'::JSONB
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_participant_user_id UUID;
  v_participant_staff_id UUID;
  v_joined_at TIMESTAMPTZ;
  v_left_at TIMESTAMPTZ;
  v_elapsed INT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_event_type NOT IN ('disconnected','connection_restored','muted','unmuted') THEN
    RAISE EXCEPTION 'Unsupported participant event' USING ERRCODE = '22023';
  END IF;

  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT mp.user_id, mp.staff_id, mp.joined_at, mp.left_at
    INTO v_participant_user_id, v_participant_staff_id, v_joined_at, v_left_at
  FROM public.meeting_participants mp
  WHERE mp.id = p_participant_id AND mp.meeting_id = p_meeting_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RETURN FALSE;
  END IF;

  IF NOT (
    (v_participant_user_id IS NOT NULL AND v_participant_user_id = auth.uid())
    OR
    (v_participant_staff_id IS NOT NULL AND v_participant_staff_id = v_staff_id)
  ) THEN
    RAISE EXCEPTION 'Participants can only report their own connection state'
      USING ERRCODE = '42501';
  END IF;

  IF p_event_type = 'disconnected'
     AND v_joined_at IS NOT NULL
     AND v_left_at IS NULL THEN
    v_elapsed := GREATEST(0, EXTRACT(EPOCH FROM (NOW() - v_joined_at))::INT);
    UPDATE public.meeting_participants
    SET status = 'disconnected',
        left_at = NOW(),
        total_seconds = COALESCE(total_seconds,0) + v_elapsed,
        updated_at = NOW()
    WHERE id = p_participant_id;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, occurred_at, metadata
  )
  VALUES (
    p_meeting_id, p_participant_id, p_event_type, NOW(),
    COALESCE(p_metadata,'{}'::JSONB)
  );

  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.record_meeting_participant_event(UUID,UUID,TEXT,JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_meeting_participant_event(UUID,UUID,TEXT,JSONB) TO authenticated;

DO $verify$
DECLARE
  v_definition TEXT;
  v_config TEXT[];
BEGIN
  SELECT pg_get_functiondef(p.oid), p.proconfig
    INTO v_definition, v_config
  FROM pg_proc p
  WHERE p.oid = 'public.record_meeting_participant_event(uuid,uuid,text,jsonb)'::regprocedure;

  IF position('V_PARTICIPANT_USER_ID = AUTH.UID()' IN upper(v_definition)) = 0
     OR position('V_PARTICIPANT_STAFF_ID = V_STAFF_ID' IN upper(v_definition)) = 0
     OR position('FOR UPDATE' IN upper(v_definition)) = 0
     OR position('V_STAFF.ROLE NOT IN' IN upper(v_definition)) > 0 THEN
    RAISE EXCEPTION 'Meeting connection event RPC does not enforce participant self-identity';
  END IF;
  IF NOT ('search_path=pg_catalog, public, auth, extensions, pg_temp' = ANY(COALESCE(v_config, ARRAY[]::TEXT[]))) THEN
    RAISE EXCEPTION 'Meeting connection event RPC search_path is not pinned';
  END IF;
END
$verify$;
