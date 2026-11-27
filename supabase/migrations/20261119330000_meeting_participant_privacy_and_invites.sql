-- Restrict participant and attendance visibility. Do not expose guest
-- bearer tokens through PostgREST. Use a host-authorized RPC for invitations.
DROP POLICY IF EXISTS meeting_participants_business_read ON public.meeting_participants;
DROP POLICY IF EXISTS meeting_participants_guest_self_read ON public.meeting_participants;
DROP POLICY IF EXISTS meeting_participants_host_or_self_read ON public.meeting_participants;
CREATE POLICY meeting_participants_host_or_self_read ON public.meeting_participants
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_participants.meeting_id
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    )
    OR meeting_participants.staff_id IN (
      SELECT s.id FROM public.get_current_staff() s
    )
    OR meeting_participants.user_id = auth.uid()
  );

DROP POLICY IF EXISTS meeting_participants_guest_token_read ON public.meeting_participants;
CREATE POLICY meeting_participants_guest_token_read ON public.meeting_participants
  FOR SELECT TO anon, authenticated
  USING (
    guest_token IS NOT NULL
    AND guest_token = current_setting('meeting.guest_token', true)
  );

DROP POLICY IF EXISTS meeting_participant_events_business_read ON public.meeting_participant_events;
DROP POLICY IF EXISTS meeting_participant_events_host_or_participant_read ON public.meeting_participant_events;
CREATE POLICY meeting_participant_events_host_or_participant_read ON public.meeting_participant_events
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_participant_events.meeting_id
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    )
    OR EXISTS (
      SELECT 1
      FROM public.meeting_participants mp
      WHERE mp.meeting_id = meeting_participant_events.meeting_id
        AND (
          mp.staff_id IN (SELECT s.id FROM public.get_current_staff() s)
          OR mp.user_id = auth.uid()
        )
    )
  );

-- Remove table-wide SELECT so the bearer token cannot be read by browser roles.
REVOKE SELECT ON TABLE public.meeting_participants FROM PUBLIC, anon, authenticated;
REVOKE SELECT (guest_token) ON TABLE public.meeting_participants FROM PUBLIC, anon, authenticated;
GRANT SELECT (
  id, meeting_id, user_id, staff_id, guest_name, guest_email, role,
  invited_at, joined_at, left_at, total_seconds, status, created_at, updated_at
) ON TABLE public.meeting_participants TO authenticated, anon;

CREATE OR REPLACE FUNCTION public.invite_meeting_participant(
  p_meeting_id UUID,
  p_staff_id UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_target_user_id UUID;
  v_participant_id UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_host_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_host_staff_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = p_meeting_id AND m.staff_id = v_host_staff_id
  ) THEN
    RAISE EXCEPTION 'Only the meeting host can invite participants'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.user_id INTO v_target_user_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.business_id = v_business_id
    AND s.is_active = TRUE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invitee must be an active member of the same business'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.meeting_participants (
    meeting_id, staff_id, user_id, role, status, invited_at
  )
  VALUES (
    p_meeting_id, p_staff_id, v_target_user_id, 'participant', 'invited', NOW()
  )
  ON CONFLICT (meeting_id, staff_id) WHERE staff_id IS NOT NULL
  DO UPDATE SET
    user_id = EXCLUDED.user_id,
    invited_at = NOW(),
    status = CASE
      WHEN public.meeting_participants.status IN ('removed','declined','no_show')
      THEN 'invited'
      ELSE public.meeting_participants.status
    END,
    updated_at = NOW()
  RETURNING id INTO v_participant_id;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, occurred_at, metadata
  )
  VALUES (
    p_meeting_id, v_participant_id, 'invited', NOW(),
    jsonb_build_object('invited_by_staff_id', v_host_staff_id)
  );

  RETURN v_participant_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.invite_meeting_participant(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.invite_meeting_participant(UUID, UUID) TO authenticated;

DO $verify$
DECLARE
  v_def TEXT;
  v_cfg TEXT[];
BEGIN
  IF has_table_privilege('authenticated', 'public.meeting_participants', 'SELECT')
     OR has_table_privilege('anon', 'public.meeting_participants', 'SELECT') THEN
    RAISE EXCEPTION 'Meeting participant table-wide SELECT remains granted';
  END IF;
  IF has_column_privilege('authenticated', 'public.meeting_participants', 'guest_token', 'SELECT')
     OR has_column_privilege('anon', 'public.meeting_participants', 'guest_token', 'SELECT') THEN
    RAISE EXCEPTION 'Meeting guest bearer token remains readable by browser roles';
  END IF;
  SELECT pg_get_functiondef(p.oid), p.proconfig INTO v_def, v_cfg
  FROM pg_proc p
  WHERE p.oid = 'public.invite_meeting_participant(uuid,uuid)'::regprocedure;
  IF position('M.STAFF_ID = V_HOST_STAFF_ID' IN upper(v_def)) = 0
     OR position('S.BUSINESS_ID = V_BUSINESS_ID' IN upper(v_def)) = 0
     OR position('S.IS_ACTIVE = TRUE' IN upper(v_def)) = 0 THEN
    RAISE EXCEPTION 'Meeting invitation RPC lacks host and tenant guards';
  END IF;
  IF NOT ('search_path=pg_catalog, public, auth, extensions, pg_temp' = ANY(COALESCE(v_cfg, ARRAY[]::TEXT[]))) THEN
    RAISE EXCEPTION 'Meeting invitation RPC search_path is not pinned';
  END IF;
END
$verify$;
