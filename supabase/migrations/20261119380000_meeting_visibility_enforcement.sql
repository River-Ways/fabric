-- Enforce the canonical meeting visibility modes at the row and media layers.
-- business: tenant members can read meeting metadata.
-- participants: host and listed participants can read meeting metadata.
-- private: only the host can read meeting metadata and meeting material.

CREATE OR REPLACE FUNCTION public.can_access_meeting(p_meeting_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_meeting RECORD;
  v_staff_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_meeting_id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT m.id, m.business_id, m.staff_id, COALESCE(m.visibility, 'business') AS visibility
    INTO v_meeting
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_meeting.id IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_meeting.business_id
  LIMIT 1;

  IF v_staff_id IS NULL THEN
    RETURN FALSE;
  END IF;

  IF v_staff_id = v_meeting.staff_id THEN
    RETURN TRUE;
  END IF;

  IF v_meeting.visibility = 'business' THEN
    RETURN TRUE;
  END IF;

  IF v_meeting.visibility = 'participants' THEN
    RETURN EXISTS (
      SELECT 1 FROM public.meeting_participants mp
      WHERE mp.meeting_id = p_meeting_id
        AND mp.staff_id = v_staff_id
        AND mp.status IN ('invited','joined','left','disconnected')
    );
  END IF;

  RETURN FALSE;
END;
$function$;

REVOKE ALL ON FUNCTION public.can_access_meeting(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_access_meeting(UUID) TO authenticated;


-- Sensitive material remains host/participant-only when metadata is business-visible.
CREATE OR REPLACE FUNCTION public.can_access_meeting_material(p_meeting_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_meeting RECORD;
  v_staff_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_meeting_id IS NULL THEN RETURN FALSE; END IF;
  SELECT m.id, m.business_id, m.staff_id, COALESCE(m.visibility, 'business') AS visibility
    INTO v_meeting FROM public.meetings m WHERE m.id = p_meeting_id;
  IF v_meeting.id IS NULL THEN RETURN FALSE; END IF;
  SELECT s.id INTO v_staff_id FROM public.get_current_staff() s
  WHERE s.business_id = v_meeting.business_id LIMIT 1;
  IF v_staff_id IS NULL THEN RETURN FALSE; END IF;
  IF v_staff_id = v_meeting.staff_id THEN RETURN TRUE; END IF;
  IF v_meeting.visibility = 'private' THEN RETURN FALSE; END IF;
  RETURN EXISTS (
    SELECT 1 FROM public.meeting_participants mp
    WHERE mp.meeting_id = p_meeting_id AND mp.staff_id = v_staff_id
      AND mp.status IN ('invited','joined','left','disconnected')
  );
END;
$function$;
REVOKE ALL ON FUNCTION public.can_access_meeting_material(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_access_meeting_material(UUID) TO authenticated;

DROP POLICY IF EXISTS "Business members can view meetings" ON public.meetings;
CREATE POLICY "Business members can view meetings" ON public.meetings
FOR SELECT TO authenticated
USING (public.can_access_meeting(id));

DROP POLICY IF EXISTS meeting_participants_host_or_self_read ON public.meeting_participants;
CREATE POLICY meeting_participants_host_or_self_read ON public.meeting_participants
FOR SELECT TO authenticated
USING (public.can_access_meeting(meeting_id)
  AND (
    EXISTS (SELECT 1 FROM public.meetings m WHERE m.id = meeting_id
      AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s))
    OR staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    OR user_id = auth.uid()
  ));

DROP POLICY IF EXISTS meeting_participants_guest_token_read ON public.meeting_participants;
CREATE POLICY meeting_participants_guest_token_read ON public.meeting_participants
FOR SELECT TO anon, authenticated
USING (
  guest_token IS NOT NULL
  AND guest_token = current_setting('meeting.guest_token', true)
  AND EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = meeting_participants.meeting_id
      AND COALESCE(m.visibility, 'business') <> 'private'
  )
);

DROP POLICY IF EXISTS meeting_participant_events_host_or_participant_read ON public.meeting_participant_events;
CREATE POLICY meeting_participant_events_host_or_participant_read ON public.meeting_participant_events
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS meeting_media_host_or_participant_read ON public.meeting_media;
CREATE POLICY meeting_media_host_or_participant_read ON public.meeting_media
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS meeting_transcripts_host_or_participant_read ON public.meeting_transcripts;
CREATE POLICY meeting_transcripts_host_or_participant_read ON public.meeting_transcripts
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS transcript_segments_host_or_participant_read ON public.transcript_segments;
CREATE POLICY transcript_segments_host_or_participant_read ON public.transcript_segments
FOR SELECT TO authenticated
USING (EXISTS (
  SELECT 1 FROM public.meeting_transcripts t
  WHERE t.id = transcript_segments.transcript_id
    AND public.can_access_meeting_material(t.meeting_id)
));

DROP POLICY IF EXISTS meeting_summaries_host_or_participant_read ON public.meeting_summaries;
CREATE POLICY meeting_summaries_host_or_participant_read ON public.meeting_summaries
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS "meeting_recordings_participant_read" ON storage.objects;
CREATE POLICY "meeting_recordings_participant_read" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      WHERE mm.storage_path = name
        AND mm.meeting_id::TEXT = split_part(name, '/', 2)
        AND public.can_access_meeting_material(mm.meeting_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.storage_path = name AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s
            WHERE s.business_id = c.business_id AND s.role IN ('owner','admin'))
        )
    )
  )
);

DROP POLICY IF EXISTS "meeting_recordings_participant_insert" ON storage.objects;
CREATE POLICY "meeting_recordings_participant_insert" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      WHERE mm.storage_path = name
        AND mm.meeting_id::TEXT = split_part(name, '/', 2)
        AND public.can_access_meeting_material(mm.meeting_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.storage_path = name AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s
            WHERE s.business_id = c.business_id AND s.role IN ('owner','admin'))
        )
    )
  )
);

DO $verify$
DECLARE
  v_helper TEXT;
  v_material_helper TEXT;
  v_meetings_policy TEXT;
  v_guest_policy TEXT;
BEGIN
  SELECT pg_get_functiondef('public.can_access_meeting(uuid)'::regprocedure) INTO v_helper;
  SELECT pg_get_functiondef('public.can_access_meeting_material(uuid)'::regprocedure) INTO v_material_helper;
  SELECT qual INTO v_meetings_policy FROM pg_policies
  WHERE schemaname='public' AND tablename='meetings'
    AND policyname='Business members can view meetings';
  SELECT qual INTO v_guest_policy FROM pg_policies
  WHERE schemaname='public' AND tablename='meeting_participants'
    AND policyname='meeting_participants_guest_token_read';

  IF position('V_MEETING.VISIBILITY' IN upper(v_helper)) = 0
     OR position('MEETING_PARTICIPANTS' IN upper(v_helper)) = 0
     OR v_meetings_policy IS NULL
     OR v_meetings_policy NOT ILIKE '%can_access_meeting%' THEN
    RAISE EXCEPTION 'Meeting metadata policy does not enforce visibility';
  END IF;
  IF position('V_MEETING.VISIBILITY' IN upper(v_material_helper)) = 0
     OR position('MEETING_PARTICIPANTS' IN upper(v_material_helper)) = 0 THEN
    RAISE EXCEPTION 'Sensitive meeting material is not host/participant scoped';
  END IF;
  IF v_guest_policy IS NULL OR v_guest_policy NOT ILIKE '%visibility%' THEN
    RAISE EXCEPTION 'Guest token policy does not exclude private meetings';
  END IF;
END
$verify$;
