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

-- Private meetings are host-only: do not mint external guest bearer tokens.
CREATE OR REPLACE FUNCTION public.generate_meeting_token(
  p_meeting_id UUID,
  p_guest_email TEXT,
  p_guest_name TEXT DEFAULT NULL
) RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_meeting RECORD;
  v_staff_id UUID;
  v_token TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.id, m.business_id, m.staff_id, COALESCE(m.visibility, 'business') AS visibility
    INTO v_meeting
  FROM public.meetings m
  WHERE m.id = p_meeting_id
  FOR UPDATE;

  IF v_meeting.id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found' USING ERRCODE = 'P0002';
  END IF;
  IF v_meeting.visibility = 'private' THEN
    RAISE EXCEPTION 'Private meetings do not support guest invitations' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_meeting.business_id
  LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_meeting.staff_id THEN
    RAISE EXCEPTION 'Only the meeting host can invite guests' USING ERRCODE = '42501';
  END IF;

  v_token := encode(gen_random_bytes(24), 'hex');
  INSERT INTO public.meeting_participants (
    meeting_id, guest_name, guest_email, guest_token, role, status
  ) VALUES (
    p_meeting_id, COALESCE(p_guest_name, p_guest_email), p_guest_email,
    v_token, 'guest', 'invited'
  );

  INSERT INTO public.meeting_participant_events (meeting_id, participant_id, event_type)
  SELECT p_meeting_id, id, 'invited'
  FROM public.meeting_participants
  WHERE meeting_id = p_meeting_id AND guest_token = v_token;

  RETURN v_token;
END;
$function$;
REVOKE ALL ON FUNCTION public.generate_meeting_token(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_meeting_token(UUID, TEXT, TEXT) TO authenticated;

-- A private meeting has no participant invitations.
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
  IF EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = p_meeting_id AND m.visibility = 'private'
  ) THEN
    RAISE EXCEPTION 'Private meetings do not support participant invitations'
      USING ERRCODE = '42501';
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

DROP POLICY IF EXISTS "Business members can view meetings" ON public.meetings;
DROP POLICY IF EXISTS meetings_select_member ON public.meetings;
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


-- Decisions and action items follow meeting visibility. Business-visible
-- metadata does not expose sensitive meeting decisions to every employee.
DROP POLICY IF EXISTS meeting_decisions_select ON public.meeting_decisions;
CREATE POLICY meeting_decisions_select ON public.meeting_decisions
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS meeting_decisions_insert ON public.meeting_decisions;
CREATE POLICY meeting_decisions_insert ON public.meeting_decisions
FOR INSERT TO authenticated
WITH CHECK (
  public.can_access_meeting(meeting_id)
  AND business_id = (SELECT m.business_id FROM public.meetings m WHERE m.id = meeting_id)
);

DROP POLICY IF EXISTS meeting_decisions_update ON public.meeting_decisions;
CREATE POLICY meeting_decisions_update ON public.meeting_decisions
FOR UPDATE TO authenticated
USING (public.can_access_meeting(meeting_id))
WITH CHECK (
  public.can_access_meeting(meeting_id)
  AND business_id = (SELECT m.business_id FROM public.meetings m WHERE m.id = meeting_id)
);

DROP POLICY IF EXISTS meeting_decisions_delete ON public.meeting_decisions;
CREATE POLICY meeting_decisions_delete ON public.meeting_decisions
FOR DELETE TO authenticated
USING (public.can_access_meeting(meeting_id));

DROP POLICY IF EXISTS meeting_actions_select ON public.meeting_actions;
CREATE POLICY meeting_actions_select ON public.meeting_actions
FOR SELECT TO authenticated
USING (public.can_access_meeting_material(meeting_id));

DROP POLICY IF EXISTS meeting_actions_insert ON public.meeting_actions;
CREATE POLICY meeting_actions_insert ON public.meeting_actions
FOR INSERT TO authenticated
WITH CHECK (
  public.can_access_meeting(meeting_id)
  AND business_id = (SELECT m.business_id FROM public.meetings m WHERE m.id = meeting_id)
);

DROP POLICY IF EXISTS meeting_actions_update ON public.meeting_actions;
CREATE POLICY meeting_actions_update ON public.meeting_actions
FOR UPDATE TO authenticated
USING (public.can_access_meeting(meeting_id))
WITH CHECK (
  public.can_access_meeting(meeting_id)
  AND business_id = (SELECT m.business_id FROM public.meetings m WHERE m.id = meeting_id)
);

DROP POLICY IF EXISTS meeting_actions_delete ON public.meeting_actions;
CREATE POLICY meeting_actions_delete ON public.meeting_actions
FOR DELETE TO authenticated
USING (public.can_access_meeting(meeting_id));

-- Meeting chat is also meeting content. Guest chat remains token-scoped and
-- cannot operate on private meetings.
DROP POLICY IF EXISTS meeting_chat_select_participant ON public.meeting_chat_messages;
DROP POLICY IF EXISTS meeting_chat_member_select ON public.meeting_chat_messages;
DROP POLICY IF EXISTS meeting_chat_member_insert ON public.meeting_chat_messages;
DROP POLICY IF EXISTS meeting_chat_member_update ON public.meeting_chat_messages;
DROP POLICY IF EXISTS meeting_chat_member_delete ON public.meeting_chat_messages;
CREATE POLICY meeting_chat_select_participant ON public.meeting_chat_messages
FOR SELECT TO authenticated
USING (
  public.can_access_meeting_material(meeting_id)
  OR (
    guest_token IS NOT NULL
    AND guest_token = current_setting('meeting.guest_token', true)
    AND EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_id AND COALESCE(m.visibility, 'business') <> 'private'
    )
  )
);

DROP POLICY IF EXISTS meeting_chat_insert_member ON public.meeting_chat_messages;
CREATE POLICY meeting_chat_insert_member ON public.meeting_chat_messages
FOR INSERT TO authenticated
WITH CHECK (
  public.can_access_meeting(meeting_id)
  AND business_id = (SELECT m.business_id FROM public.meetings m WHERE m.id = meeting_id)
  AND staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = meeting_chat_messages.business_id)
);

DROP POLICY IF EXISTS meeting_chat_insert_guest ON public.meeting_chat_messages;
CREATE POLICY meeting_chat_insert_guest ON public.meeting_chat_messages
FOR INSERT TO authenticated
WITH CHECK (
  guest_token IS NOT NULL
  AND guest_token = current_setting('meeting.guest_token', true)
  AND EXISTS (
    SELECT 1 FROM public.meetings m
    JOIN public.meeting_participants mp ON mp.meeting_id = m.id
    WHERE m.id = meeting_id
      AND COALESCE(m.visibility, 'business') <> 'private'
      AND mp.guest_token = meeting_chat_messages.guest_token
      AND mp.status IN ('invited','joined','left')
  )
);

CREATE OR REPLACE FUNCTION public.send_meeting_chat_guest(
  p_meeting_id UUID,
  p_guest_token TEXT,
  p_body TEXT
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_guest_name TEXT;
  v_id UUID;
BEGIN
  IF p_body IS NULL OR length(trim(p_body)) = 0 THEN
    RAISE EXCEPTION 'Message body is required';
  END IF;
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id
    AND COALESCE(m.visibility, 'business') <> 'private';
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting not found or guest access is not permitted' USING ERRCODE = '42501';
  END IF;
  SELECT p.guest_name INTO v_guest_name
  FROM public.meeting_participants p
  WHERE p.meeting_id = p_meeting_id
    AND p.guest_token = p_guest_token
    AND p.status IN ('invited','joined','left')
  LIMIT 1;
  IF v_guest_name IS NULL THEN
    RAISE EXCEPTION 'Invalid guest token' USING ERRCODE = '42501';
  END IF;
  PERFORM set_config('meeting.guest_token', p_guest_token, true);
  INSERT INTO public.meeting_chat_messages
    (meeting_id, business_id, guest_token, guest_name, body)
  VALUES (p_meeting_id, v_business_id, p_guest_token, v_guest_name, trim(p_body))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.send_meeting_chat_guest(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_meeting_chat_guest(UUID, TEXT, TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.send_meeting_chat(
  p_meeting_id UUID,
  p_body TEXT
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_staff_id UUID;
  v_id UUID;
BEGIN
  IF p_body IS NULL OR length(trim(p_body)) = 0 THEN
    RAISE EXCEPTION 'Message body is required';
  END IF;
  SELECT m.business_id INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;
  IF v_business_id IS NULL OR NOT public.can_access_meeting(p_meeting_id) THEN
    RAISE EXCEPTION 'Not authorized to chat in this meeting' USING ERRCODE = '42501';
  END IF;
  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized to chat in this meeting' USING ERRCODE = '42501';
  END IF;
  INSERT INTO public.meeting_chat_messages
    (meeting_id, business_id, staff_id, body)
  VALUES (p_meeting_id, v_business_id, v_staff_id, trim(p_body))
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.send_meeting_chat(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.send_meeting_chat(UUID, TEXT) TO authenticated;



-- The separate meeting-captures bucket also uses the meeting visibility boundary.
DROP POLICY IF EXISTS meeting_capture_objects_select ON storage.objects;
CREATE POLICY meeting_capture_objects_select ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id='meeting-captures'
  AND name ~ '^[0-9a-fA-F-]{36}/'
  AND EXISTS (
    SELECT 1 FROM public.meeting_captures mc
    WHERE mc.storage_path = name
      AND mc.meeting_id::TEXT = split_part(name, '/', 1)
      AND (
        mc.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = mc.business_id)
        OR EXISTS (SELECT 1 FROM public.get_current_staff() s
          WHERE s.business_id = mc.business_id AND s.role IN ('owner','admin'))
        OR public.can_access_meeting_material(mc.meeting_id)
      )
  )
);

DROP POLICY IF EXISTS meeting_capture_objects_insert ON storage.objects;
CREATE POLICY meeting_capture_objects_insert ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id='meeting-captures'
  AND name ~ '^[0-9a-fA-F-]{36}/'
  AND EXISTS (
    SELECT 1 FROM public.meeting_captures mc
    WHERE mc.storage_path = name
      AND mc.meeting_id::TEXT = split_part(name, '/', 1)
      AND mc.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = mc.business_id)
  )
);

DROP POLICY IF EXISTS meeting_capture_objects_delete ON storage.objects;
CREATE POLICY meeting_capture_objects_delete ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id='meeting-captures'
  AND name ~ '^[0-9a-fA-F-]{36}/'
  AND EXISTS (
    SELECT 1 FROM public.meeting_captures mc
    WHERE mc.storage_path = name
      AND mc.meeting_id::TEXT = split_part(name, '/', 1)
      AND (
        mc.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = mc.business_id)
        OR EXISTS (SELECT 1 FROM public.get_current_staff() s
          WHERE s.business_id = mc.business_id AND s.role IN ('owner','admin'))
      )
  )
);

-- Realtime signaling and presence must obey the same visibility boundary.
DO $realtime$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_namespace n JOIN pg_class c ON c.relnamespace=n.oid
    WHERE n.nspname='realtime' AND c.relname='messages'
  ) THEN
    EXECUTE 'DROP POLICY IF EXISTS native_meeting_realtime_select ON realtime.messages';
    EXECUTE $policy$
      CREATE POLICY native_meeting_realtime_select ON realtime.messages
      FOR SELECT TO authenticated
      USING (
        extension IN ('broadcast','presence')
        AND realtime.topic() ~ '^meeting:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}
        AND public.can_access_meeting(split_part(realtime.topic(), ':', 2)::UUID)
      )
    $policy$;
    EXECUTE 'DROP POLICY IF EXISTS native_meeting_realtime_insert ON realtime.messages';
    EXECUTE $policy$
      CREATE POLICY native_meeting_realtime_insert ON realtime.messages
      FOR INSERT TO authenticated
      WITH CHECK (
        extension IN ('broadcast','presence')
        AND realtime.topic() ~ '^meeting:[0-9a-fA-F-]{36}$'
        AND public.can_access_meeting(split_part(realtime.topic(), ':', 2)::UUID)
      )
    $policy$;
  END IF;
END
$realtime$;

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
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meetings'
      AND policyname='meetings_select_member'
  ) THEN
    RAISE EXCEPTION 'Legacy business-wide meeting read policy remains active';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_decisions'
      AND policyname='meeting_decisions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_actions'
      AND policyname='meeting_actions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_chat_messages'
      AND policyname='meeting_chat_select_participant'
      AND qual ILIKE '%can_access_meeting_material%'
  ) THEN
    RAISE EXCEPTION 'Meeting decisions, actions, or chat bypass visibility';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meetings'
      AND policyname IN ('meetings_select_member')
  ) OR EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_chat_messages'
      AND policyname IN ('meeting_chat_member_select','meeting_chat_member_insert')
  ) THEN
    RAISE EXCEPTION 'Legacy broad meeting or chat policies remain active';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname='meeting_capture_objects_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) THEN
    RAISE EXCEPTION 'Native meeting capture storage is not visibility scoped';
  END IF;
  IF v_guest_policy IS NULL OR v_guest_policy NOT ILIKE '%visibility%' THEN
    RAISE EXCEPTION 'Guest token policy does not exclude private meetings';
  END IF;
END
$verify$;

        AND public.can_access_meeting(split_part(realtime.topic(), ':', 2)::UUID)
      )
    $policy$;
    EXECUTE 'DROP POLICY IF EXISTS native_meeting_realtime_insert ON realtime.messages';
    EXECUTE $policy$
      CREATE POLICY native_meeting_realtime_insert ON realtime.messages
      FOR INSERT TO authenticated
      WITH CHECK (
        extension IN ('broadcast','presence')
        AND realtime.topic() ~ '^meeting:[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89aAbB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}
        AND public.can_access_meeting(split_part(realtime.topic(), ':', 2)::UUID)
      )
    $policy$;
  END IF;
END
$realtime$;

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
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meetings'
      AND policyname='meetings_select_member'
  ) THEN
    RAISE EXCEPTION 'Legacy business-wide meeting read policy remains active';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_decisions'
      AND policyname='meeting_decisions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_actions'
      AND policyname='meeting_actions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_chat_messages'
      AND policyname='meeting_chat_select_participant'
      AND qual ILIKE '%can_access_meeting_material%'
  ) THEN
    RAISE EXCEPTION 'Meeting decisions, actions, or chat bypass visibility';
  END IF;
  IF v_guest_policy IS NULL OR v_guest_policy NOT ILIKE '%visibility%' THEN
    RAISE EXCEPTION 'Guest token policy does not exclude private meetings';
  END IF;
END
$verify$;

        AND public.can_access_meeting(split_part(realtime.topic(), ':', 2)::UUID)
      )
    $policy$;
  END IF;
END
$realtime$;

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
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meetings'
      AND policyname='meetings_select_member'
  ) THEN
    RAISE EXCEPTION 'Legacy business-wide meeting read policy remains active';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_decisions'
      AND policyname='meeting_decisions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_actions'
      AND policyname='meeting_actions_select'
      AND qual ILIKE '%can_access_meeting_material%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='public' AND tablename='meeting_chat_messages'
      AND policyname='meeting_chat_select_participant'
      AND qual ILIKE '%can_access_meeting_material%'
  ) THEN
    RAISE EXCEPTION 'Meeting decisions, actions, or chat bypass visibility';
  END IF;
  IF v_guest_policy IS NULL OR v_guest_policy NOT ILIKE '%visibility%' THEN
    RAISE EXCEPTION 'Guest token policy does not exclude private meetings';
  END IF;
END
$verify$;
