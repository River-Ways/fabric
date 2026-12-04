-- Customer One: restrict privileged routines to their intended execution roles.
-- Trigger functions are invoked by their triggers; clients must not be able to call
-- them as RPCs. The scheduled escalation job runs as postgres, while trusted
-- server-side callers may use the explicit service_role grant below.

DO $$
DECLARE
  v_function regprocedure;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prorettype = 'trigger'::regtype
  LOOP
    EXECUTE format(
      'REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon, authenticated',
      v_function
    );
  END LOOP;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.run_operational_intelligence_escalations()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.run_operational_intelligence_escalations()
  TO service_role;


-- Meeting privacy, host authority, and tenant write-boundary hardening.
-- Recording is never automatic. The host must explicitly attest that every
-- participant has consented before the recorder can start. A participant
-- joining during a recording pauses it server-side.

ALTER TABLE public.meetings
  ADD COLUMN IF NOT EXISTS recording_started_at timestamptz,
  ADD COLUMN IF NOT EXISTS recording_paused_at timestamptz,
  ADD COLUMN IF NOT EXISTS recording_consent_attested_at timestamptz,
  ADD COLUMN IF NOT EXISTS recording_consent_attested_by uuid;

ALTER TABLE public.meeting_participant_events
  DROP CONSTRAINT IF EXISTS meeting_participant_events_event_type_check;

ALTER TABLE public.meeting_participant_events
  ADD CONSTRAINT meeting_participant_events_event_type_check
  CHECK (event_type IN (
    'join_attempt',
    'joined',
    'left',
    'disconnected',
    'connection_restored',
    'removed',
    'muted',
    'unmuted',
    'camera_on',
    'camera_off',
    'screen_share_started',
    'screen_share_stopped',
    'hand_raised',
    'hand_lowered',
    'recording_consent_attested',
    'recording_started',
    'recording_paused',
    'recording_finalized'
  ));

CREATE OR REPLACE FUNCTION public.start_meeting_recording(
  p_meeting_id uuid,
  p_consent_confirmed boolean
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_host_participant_id uuid;
  v_participant_snapshot jsonb;
  v_updated integer;
BEGIN
  IF p_consent_confirmed IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Recording requires explicit confirmation that all participants have consented';
  END IF;

  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() s
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required to record a meeting';
  END IF;

  SELECT mp.id
    INTO v_host_participant_id
  FROM public.meeting_participants mp
  JOIN public.meetings m ON m.id = mp.meeting_id
  WHERE mp.meeting_id = p_meeting_id
    AND mp.staff_id = v_staff_id
    AND mp.role = 'host'
    AND mp.status = 'joined'
    AND m.business_id = v_business_id
  LIMIT 1;

  IF v_host_participant_id IS NULL THEN
    RAISE EXCEPTION 'Only the joined meeting host can start a recording';
  END IF;

  SELECT COALESCE(
    jsonb_agg(jsonb_build_object(
      'participant_id', mp.id,
      'staff_id', mp.staff_id,
      'user_id', mp.user_id,
      'guest_name', mp.guest_name,
      'role', mp.role
    ) ORDER BY mp.created_at),
    '[]'::jsonb
  )
  INTO v_participant_snapshot
  FROM public.meeting_participants mp
  WHERE mp.meeting_id = p_meeting_id
    AND mp.status = 'joined';

  IF jsonb_array_length(v_participant_snapshot) = 0 THEN
    RAISE EXCEPTION 'At least one joined participant is required before recording';
  END IF;

  UPDATE public.meetings
  SET recording_status = 'recording',
      recording_started_at = now(),
      recording_paused_at = NULL,
      recording_consent_attested_at = now(),
      recording_consent_attested_by = v_staff_id
  WHERE id = p_meeting_id
    AND business_id = v_business_id
    AND status NOT IN ('completed', 'cancelled')
    AND recording_status IN ('none', 'requested', 'paused', 'available', 'failed');

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Meeting is not in a state that can be recorded';
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES
    (
      p_meeting_id,
      v_host_participant_id,
      'recording_consent_attested',
      jsonb_build_object(
        'attested_by_staff_id', v_staff_id,
        'attested_at', now(),
        'participant_snapshot', v_participant_snapshot,
        'attestation', 'host_confirmed_all_participants_consented'
      )
    ),
    (
      p_meeting_id,
      v_host_participant_id,
      'recording_started',
      jsonb_build_object('started_at', now())
    );

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.stop_meeting_recording(p_meeting_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_host_participant_id uuid;
BEGIN
  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() s
  LIMIT 1;

  SELECT mp.id
    INTO v_host_participant_id
  FROM public.meeting_participants mp
  JOIN public.meetings m ON m.id = mp.meeting_id
  WHERE mp.meeting_id = p_meeting_id
    AND mp.staff_id = v_staff_id
    AND mp.role = 'host'
    AND mp.status IN ('joined', 'left')
    AND m.business_id = v_business_id
  LIMIT 1;

  IF v_host_participant_id IS NULL THEN
    RAISE EXCEPTION 'Only the meeting host can stop a recording';
  END IF;

  UPDATE public.meetings
  SET recording_status = 'paused',
      recording_paused_at = now()
  WHERE id = p_meeting_id
    AND business_id = v_business_id
    AND recording_status IN ('recording', 'paused');

  IF NOT FOUND THEN
    RETURN true;
  END IF;

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  VALUES (
    p_meeting_id,
    v_host_participant_id,
    'recording_paused',
    jsonb_build_object('paused_at', now(), 'reason', 'host_stopped_recording')
  );

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.pause_meeting_recording_on_participant_join()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_host_participant_id uuid;
BEGIN
  IF NEW.status = 'joined'
     AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'joined') THEN
    UPDATE public.meetings
    SET recording_status = 'paused',
        recording_paused_at = now()
    WHERE id = NEW.meeting_id
      AND recording_status = 'recording';

    IF FOUND THEN
      SELECT id INTO v_host_participant_id
      FROM public.meeting_participants
      WHERE meeting_id = NEW.meeting_id
        AND role = 'host'
      ORDER BY created_at
      LIMIT 1;

      IF v_host_participant_id IS NOT NULL THEN
        INSERT INTO public.meeting_participant_events (
          meeting_id, participant_id, event_type, metadata
        )
        VALUES (
          NEW.meeting_id,
          v_host_participant_id,
          'recording_paused',
          jsonb_build_object(
            'paused_at', now(),
            'reason', 'participant_joined',
            'joining_participant_id', NEW.id
          )
        );
      END IF;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_pause_meeting_recording_on_participant_join
  ON public.meeting_participants;

CREATE TRIGGER trg_pause_meeting_recording_on_participant_join
AFTER INSERT OR UPDATE OF status
ON public.meeting_participants
FOR EACH ROW
EXECUTE FUNCTION public.pause_meeting_recording_on_participant_join();

CREATE OR REPLACE FUNCTION public.reject_unverified_meeting_guest()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF NEW.role = 'guest' THEN
    RAISE EXCEPTION 'External guest joining is disabled until secure per-invite tokens and consent are available';
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_reject_unverified_meeting_guest
  ON public.meeting_participants;

CREATE TRIGGER trg_reject_unverified_meeting_guest
BEFORE INSERT OR UPDATE OF role
ON public.meeting_participants
FOR EACH ROW
EXECUTE FUNCTION public.reject_unverified_meeting_guest();

CREATE OR REPLACE FUNCTION public.start_meeting(p_meeting_id uuid)
RETURNS TABLE(live boolean)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
BEGIN
  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() s
  LIMIT 1;

  IF NOT EXISTS (
    SELECT 1
    FROM public.meeting_participants mp
    JOIN public.meetings m ON m.id = mp.meeting_id
    WHERE mp.meeting_id = p_meeting_id
      AND mp.staff_id = v_staff_id
      AND mp.role = 'host'
      AND mp.status IN ('joined', 'invited')
      AND m.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Only the meeting host can start this meeting';
  END IF;

  UPDATE public.meetings
  SET status = 'live',
      started_at = COALESCE(started_at, now())
  WHERE id = p_meeting_id
    AND business_id = v_business_id
    AND status NOT IN ('completed', 'cancelled');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Meeting not found or cannot be started';
  END IF;

  RETURN QUERY SELECT true;
END;
$$;

CREATE OR REPLACE FUNCTION public.end_meeting(p_meeting_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_host_participant_id uuid;
  v_now timestamptz := now();
BEGIN
  SELECT s.id, s.business_id
    INTO v_staff_id, v_business_id
  FROM public.get_current_staff() s
  LIMIT 1;

  SELECT mp.id
    INTO v_host_participant_id
  FROM public.meeting_participants mp
  JOIN public.meetings m ON m.id = mp.meeting_id
  WHERE mp.meeting_id = p_meeting_id
    AND mp.staff_id = v_staff_id
    AND mp.role = 'host'
    AND mp.status IN ('joined', 'invited')
    AND m.business_id = v_business_id
  LIMIT 1;

  IF v_host_participant_id IS NULL THEN
    RAISE EXCEPTION 'Only the meeting host can end this meeting';
  END IF;

  UPDATE public.meetings
  SET status = 'completed',
      ended_at = COALESCE(ended_at, v_now),
      duration_seconds = CASE
        WHEN started_at IS NOT NULL
          THEN GREATEST(0, EXTRACT(EPOCH FROM (v_now - started_at))::integer)
        ELSE duration_seconds
      END,
      recording_status = CASE
        WHEN recording_status = 'recording' THEN 'paused'
        ELSE recording_status
      END,
      recording_paused_at = CASE
        WHEN recording_status = 'recording' THEN v_now
        ELSE recording_paused_at
      END
  WHERE id = p_meeting_id
    AND business_id = v_business_id;

  IF NOT FOUND THEN
    RETURN false;
  END IF;

  UPDATE public.meeting_participants
  SET status = 'left',
      left_at = COALESCE(left_at, v_now)
  WHERE meeting_id = p_meeting_id
    AND status = 'joined';

  INSERT INTO public.meeting_participant_events (
    meeting_id, participant_id, event_type, metadata
  )
  SELECT p_meeting_id, mp.id, 'left',
         jsonb_build_object('reason', 'host_ended_meeting', 'ended_at', v_now)
  FROM public.meeting_participants mp
  WHERE mp.meeting_id = p_meeting_id
    AND mp.id <> v_host_participant_id;

  RETURN true;
END;
$$;

CREATE OR REPLACE FUNCTION public.create_recording_upload_path(
  p_meeting_id uuid DEFAULT NULL,
  p_capture_id uuid DEFAULT NULL,
  p_media_type text DEFAULT 'recording'
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_role text;
  v_status text;
  v_started_at timestamptz;
  v_path text;
  v_capture_staff_id uuid;
  v_capture_business_id uuid;
BEGIN
  SELECT s.id, s.business_id, s.role
    INTO v_staff_id, v_business_id, v_role
  FROM public.get_current_staff() s
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required';
  END IF;

  IF p_meeting_id IS NOT NULL AND p_capture_id IS NOT NULL THEN
    RAISE EXCEPTION 'Provide either a meeting id or a capture id, not both';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.recording_status, m.recording_started_at
      INTO v_status, v_started_at
    FROM public.meetings m
    WHERE m.id = p_meeting_id
      AND m.business_id = v_business_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Meeting not found in the active business';
    END IF;

    IF NOT EXISTS (
      SELECT 1
      FROM public.meeting_participants mp
      WHERE mp.meeting_id = p_meeting_id
        AND mp.staff_id = v_staff_id
        AND mp.role = 'host'
        AND mp.status IN ('joined', 'left')
    ) THEN
      RAISE EXCEPTION 'Only the meeting host can create a recording upload path';
    END IF;

    IF v_status NOT IN ('recording', 'paused') OR v_started_at IS NULL THEN
      RAISE EXCEPTION 'Recording must be explicitly started before an upload path is created';
    END IF;

    IF p_media_type NOT IN ('recording', 'audio', 'video') THEN
      RAISE EXCEPTION 'Unsupported meeting media type';
    END IF;

    v_path := 'meetings/' || p_meeting_id::text || '/' ||
      to_char(now(), 'YYYYMMDDHH24MISS') || '-' || gen_random_uuid()::text;

    INSERT INTO public.meeting_media (
      meeting_id, storage_path, media_type, processing_status
    )
    VALUES (
      p_meeting_id, v_path, p_media_type, 'pending'
    );

    RETURN v_path;
  END IF;

  IF p_capture_id IS NOT NULL THEN
    SELECT c.staff_id, c.business_id
      INTO v_capture_staff_id, v_capture_business_id
    FROM public.meeting_captures c
    WHERE c.id = p_capture_id;

    IF NOT FOUND OR v_capture_business_id <> v_business_id THEN
      RAISE EXCEPTION 'Capture not found in the active business';
    END IF;

    IF v_capture_staff_id <> v_staff_id
       AND v_role NOT IN ('owner', 'admin', 'manager') THEN
      RAISE EXCEPTION 'Only the capture owner or a business manager can create its upload path';
    END IF;

    RETURN 'captures/' || p_capture_id::text || '/' || gen_random_uuid()::text;
  END IF;

  RAISE EXCEPTION 'A meeting id or capture id is required';
END;
$$;

CREATE OR REPLACE FUNCTION public.finalize_recording(
  p_storage_path text,
  p_duration_seconds integer DEFAULT NULL,
  p_size_bytes bigint DEFAULT NULL,
  p_meeting_id uuid DEFAULT NULL,
  p_capture_id uuid DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_role text;
  v_host_participant_id uuid;
  v_rows integer;
BEGIN
  SELECT s.id, s.business_id, s.role
    INTO v_staff_id, v_business_id, v_role
  FROM public.get_current_staff() s
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RETURN false;
  END IF;

  IF p_meeting_id IS NOT NULL AND p_capture_id IS NOT NULL THEN
    RETURN false;
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT mp.id
      INTO v_host_participant_id
    FROM public.meeting_participants mp
    JOIN public.meetings m ON m.id = mp.meeting_id
    WHERE mp.meeting_id = p_meeting_id
      AND mp.staff_id = v_staff_id
      AND mp.role = 'host'
      AND mp.status IN ('joined', 'left')
      AND m.business_id = v_business_id
    LIMIT 1;

    IF v_host_participant_id IS NULL THEN
      RAISE EXCEPTION 'Only the meeting host can finalize a recording';
    END IF;

    UPDATE public.meeting_media
    SET processing_status = 'available',
        duration_seconds = GREATEST(COALESCE(p_duration_seconds, 0), 0),
        size_bytes = GREATEST(COALESCE(p_size_bytes, 0), 0),
        updated_at = now()
    WHERE meeting_id = p_meeting_id
      AND storage_path = p_storage_path
      AND processing_status IN ('pending', 'processing');

    GET DIAGNOSTICS v_rows = ROW_COUNT;
    IF v_rows <> 1 THEN
      RETURN false;
    END IF;

    UPDATE public.meetings
    SET recording_status = 'available'
    WHERE id = p_meeting_id
      AND business_id = v_business_id;

    INSERT INTO public.meeting_participant_events (
      meeting_id, participant_id, event_type, metadata
    )
    VALUES (
      p_meeting_id,
      v_host_participant_id,
      'recording_finalized',
      jsonb_build_object(
        'storage_path', p_storage_path,
        'duration_seconds', p_duration_seconds,
        'size_bytes', p_size_bytes,
        'finalized_at', now()
      )
    );

    RETURN true;
  END IF;

  IF p_capture_id IS NOT NULL THEN
    UPDATE public.meeting_captures
    SET storage_path = p_storage_path,
        size_bytes = GREATEST(COALESCE(p_size_bytes, 0), 0),
        duration_seconds = GREATEST(COALESCE(p_duration_seconds, 0), 0)
    WHERE id = p_capture_id
      AND business_id = v_business_id
      AND (staff_id = v_staff_id OR v_role IN ('owner', 'admin', 'manager'));

    GET DIAGNOSTICS v_rows = ROW_COUNT;
    RETURN v_rows = 1;
  END IF;

  RETURN false;
END;
$$;

CREATE OR REPLACE FUNCTION public.invite_meeting_participant(
  p_meeting_id uuid,
  p_staff_id uuid
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_business_id uuid;
  v_role text;
  v_invitee_user_id uuid;
BEGIN
  SELECT s.id, s.business_id, s.role
    INTO v_staff_id, v_business_id, v_role
  FROM public.get_current_staff() s
  LIMIT 1;

  IF v_staff_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'An active staff membership is required';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM public.meetings m
    WHERE m.id = p_meeting_id
      AND m.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Meeting not found in the active business';
  END IF;

  IF v_role NOT IN ('owner', 'admin', 'manager')
     AND NOT EXISTS (
       SELECT 1
       FROM public.meeting_participants mp
       WHERE mp.meeting_id = p_meeting_id
         AND mp.staff_id = v_staff_id
         AND mp.role = 'host'
     ) THEN
    RAISE EXCEPTION 'Only the meeting host or a business manager can invite participants';
  END IF;

  SELECT s.user_id
    INTO v_invitee_user_id
  FROM public.staff s
  WHERE s.id = p_staff_id
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, s.active, true) = true
  LIMIT 1;

  IF v_invitee_user_id IS NULL THEN
    RAISE EXCEPTION 'Invitee must be an active staff member in the same business';
  END IF;

  INSERT INTO public.meeting_participants (
    meeting_id, staff_id, user_id, role, status
  )
  VALUES (
    p_meeting_id, p_staff_id, v_invitee_user_id, 'participant', 'invited'
  )
  ON CONFLICT (meeting_id, staff_id)
  DO UPDATE SET
    user_id = EXCLUDED.user_id,
    status = CASE
      WHEN public.meeting_participants.status = 'joined' THEN 'joined'
      ELSE 'invited'
    END,
    left_at = NULL;

  RETURN true;
END;
$$;

-- A meeting host, not any business member, owns the lifecycle controls.
-- The host participant row is created by create_meeting and retained by join_meeting.
DROP POLICY IF EXISTS "Business members can delete meetings" ON public.meetings;
DROP POLICY IF EXISTS "Business members can insert meetings" ON public.meetings;
DROP POLICY IF EXISTS "Business members can update meetings" ON public.meetings;
DROP POLICY IF EXISTS meetings_delete_member ON public.meetings;
DROP POLICY IF EXISTS meetings_insert_member ON public.meetings;
DROP POLICY IF EXISTS meetings_update_member ON public.meetings;

CREATE POLICY meetings_update_creator_or_manager
ON public.meetings
FOR UPDATE
TO authenticated
USING (
  business_id IN (SELECT s.business_id FROM public.get_current_staff() s)
  AND (
    staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    OR created_by IN (SELECT s.id FROM public.get_current_staff() s)
    OR EXISTS (
      SELECT 1 FROM public.get_current_staff() s
      WHERE s.business_id = meetings.business_id
        AND s.role IN ('owner', 'admin', 'manager')
    )
  )
)
WITH CHECK (
  business_id IN (SELECT s.business_id FROM public.get_current_staff() s)
  AND (
    staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    OR created_by IN (SELECT s.id FROM public.get_current_staff() s)
    OR EXISTS (
      SELECT 1 FROM public.get_current_staff() s
      WHERE s.business_id = meetings.business_id
        AND s.role IN ('owner', 'admin', 'manager')
    )
  )
);

CREATE POLICY meetings_delete_creator_or_manager
ON public.meetings
FOR DELETE
TO authenticated
USING (
  business_id IN (SELECT s.business_id FROM public.get_current_staff() s)
  AND (
    staff_id IN (SELECT s.id FROM public.get_current_staff() s)
    OR created_by IN (SELECT s.id FROM public.get_current_staff() s)
    OR EXISTS (
      SELECT 1 FROM public.get_current_staff() s
      WHERE s.business_id = meetings.business_id
        AND s.role IN ('owner', 'admin', 'manager')
    )
  )
);

-- Participant, event, and media writes are performed through the audited RPCs.
DROP POLICY IF EXISTS meeting_participants_host_insert ON public.meeting_participants;
DROP POLICY IF EXISTS meeting_participants_host_update ON public.meeting_participants;
DROP POLICY IF EXISTS meeting_participants_host_delete ON public.meeting_participants;
DROP POLICY IF EXISTS meeting_participant_events_host_insert ON public.meeting_participant_events;
DROP POLICY IF EXISTS meeting_media_host_write ON public.meeting_media;

-- Keep the business-scoped owner policies for captures; remove older broad
-- policies that allowed any staff member to modify another person's captures.
DROP POLICY IF EXISTS meeting_captures_insert ON public.meeting_captures;
DROP POLICY IF EXISTS meeting_captures_update ON public.meeting_captures;
DROP POLICY IF EXISTS meeting_captures_delete ON public.meeting_captures;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.meetings
  FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON TABLE public.meetings TO authenticated;
GRANT UPDATE (title, description, date, start_time, end_time, location, agenda, notes, updated_at)
  ON TABLE public.meetings TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_participants
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.meeting_participants TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_participant_events
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.meeting_participant_events TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_media
  FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.meeting_media TO authenticated;

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.meeting_captures TO authenticated;

-- Explicitly restrict RPC entrypoints to authenticated users and trusted services.
REVOKE EXECUTE ON FUNCTION public.start_meeting(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.end_meeting(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.create_recording_upload_path(uuid, uuid, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.finalize_recording(text, integer, bigint, uuid, uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.join_meeting(uuid, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.leave_meeting(uuid, uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.record_meeting_participant_event(uuid, uuid, text, jsonb) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.start_meeting(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.end_meeting(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(uuid, uuid, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.finalize_recording(text, integer, bigint, uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.join_meeting(uuid, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.leave_meeting(uuid, uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.record_meeting_participant_event(uuid, uuid, text, jsonb) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.start_meeting_recording(uuid, boolean) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.stop_meeting_recording(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.invite_meeting_participant(uuid, uuid) TO authenticated, service_role;

REVOKE EXECUTE ON FUNCTION public.start_meeting_recording(uuid, boolean) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.stop_meeting_recording(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.invite_meeting_participant(uuid, uuid) FROM PUBLIC, anon;

-- Storage uploads for recordings must correspond to a pre-authorized host
-- recording row. Reading remains business-scoped; deletion is manager-only.
DROP POLICY IF EXISTS "meeting-recordings_business_write" ON storage.objects;
DROP POLICY IF EXISTS "meeting-recordings_business_update" ON storage.objects;
DROP POLICY IF EXISTS "meeting-recordings_business_delete" ON storage.objects;

CREATE POLICY "meeting-recordings_host_upload"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'meeting-recordings'
  AND EXISTS (
    SELECT 1
    FROM public.meeting_media mm
    JOIN public.meetings m ON m.id = mm.meeting_id
    JOIN public.meeting_participants mp ON mp.meeting_id = m.id
    JOIN public.get_current_staff() s ON s.id = mp.staff_id
    WHERE mm.storage_path = storage.objects.name
      AND m.id = split_part(storage.objects.name, '/', 2)::uuid
      AND m.business_id = s.business_id
      AND mp.role = 'host'
      AND mp.status IN ('joined', 'left')
      AND m.recording_status IN ('recording', 'paused')
      AND m.recording_started_at IS NOT NULL
  )
);

CREATE POLICY "meeting-recordings_manager_delete"
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND EXISTS (
    SELECT 1
    FROM public.meetings m
    JOIN public.get_current_staff() s ON s.business_id = m.business_id
    WHERE m.id = split_part(storage.objects.name, '/', 2)::uuid
      AND s.role IN ('owner', 'admin', 'manager')
  )
);

DROP POLICY IF EXISTS "meeting-captures_business_delete" ON storage.objects;
CREATE POLICY "meeting-captures_owner_delete"
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'meeting-captures'
  AND EXISTS (
    SELECT 1
    FROM public.meeting_captures c
    JOIN public.get_current_staff() s ON s.id = c.staff_id
    WHERE c.storage_path = storage.objects.name
      AND c.business_id = s.business_id
  )
);

-- A new participant joining pauses an active recording; the host must attest
-- again before resuming. The app subscribes to these two tables.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'meetings'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.meetings;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'meeting_participants'
  ) THEN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.meeting_participants;
  END IF;
END;
$$;

-- Trigger functions are internal-only; the trigger itself retains its owner rights.
REVOKE EXECUTE ON FUNCTION public.pause_meeting_recording_on_participant_join()
  FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.reject_unverified_meeting_guest()
  FROM PUBLIC, anon, authenticated;


-- Consolidate the legacy 8-argument and governance 9-argument create_meeting
-- overloads. The 9-argument version keeps the optional board committee field
-- while preserving the compliance date/time writes. With the 8-argument
-- overload removed, older clients may omit p_board_committee_id safely.
CREATE OR REPLACE FUNCTION public.create_meeting(
  p_business_id uuid,
  p_title text,
  p_scheduled_start timestamptz DEFAULT NULL,
  p_scheduled_end timestamptz DEFAULT NULL,
  p_meeting_type text DEFAULT 'internal',
  p_visibility text DEFAULT 'business',
  p_description text DEFAULT NULL,
  p_created_by uuid DEFAULT NULL,
  p_board_committee_id uuid DEFAULT NULL
) RETURNS TABLE(meeting_id uuid, join_token text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff_id uuid;
  v_meeting_id uuid;
  v_token text;
BEGIN
  IF p_business_id IS NULL OR NULLIF(p_title, '') IS NULL THEN
    RAISE EXCEPTION 'business_id and title are required.' USING ERRCODE = '22023';
  END IF;

  SELECT cs.id INTO v_staff_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = p_business_id
  LIMIT 1;

  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not a member of this business.' USING ERRCODE = '42501';
  END IF;

  IF p_board_committee_id IS NOT NULL
     AND NOT EXISTS (
       SELECT 1
       FROM public.board_committees bc
       WHERE bc.id = p_board_committee_id
         AND bc.business_id = p_business_id
         AND bc.is_active
     ) THEN
    RAISE EXCEPTION 'Committee not found in this business.' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.meetings (
    business_id,
    staff_id,
    created_by,
    title,
    description,
    meeting_type,
    scheduled_start,
    scheduled_end,
    visibility,
    status,
    board_committee_id,
    date,
    start_time,
    end_time
  ) VALUES (
    p_business_id,
    COALESCE(p_created_by, v_staff_id),
    COALESCE(p_created_by, v_staff_id),
    p_title,
    p_description,
    COALESCE(p_meeting_type, 'internal'),
    p_scheduled_start,
    p_scheduled_end,
    COALESCE(p_visibility, 'business'),
    'scheduled',
    p_board_committee_id,
    COALESCE(p_scheduled_start, NOW())::date,
    COALESCE(p_scheduled_start, NOW())::time,
    COALESCE(p_scheduled_end, COALESCE(p_scheduled_start, NOW()) + INTERVAL '1 hour')::time
  ) RETURNING id INTO v_meeting_id;

  v_token := encode(gen_random_bytes(24), 'hex');

  INSERT INTO public.meeting_participants (
    meeting_id, staff_id, user_id, role, status
  ) VALUES (
    v_meeting_id, v_staff_id, auth.uid(), 'host', 'invited'
  );

  PERFORM public.emit_business_event(
    p_business_id := p_business_id,
    p_event_type := 'meeting_created',
    p_entity_type := 'meeting',
    p_entity_id := v_meeting_id,
    p_payload := jsonb_build_object(
      'meeting_id', v_meeting_id,
      'title', p_title,
      'meeting_type', COALESCE(p_meeting_type, 'internal'),
      'board_committee_id', p_board_committee_id,
      'governance', true
    ),
    p_actor_id := COALESCE(p_created_by, v_staff_id),
    p_source := 'system'
  );

  RETURN QUERY SELECT v_meeting_id, v_token;
END;
$$;

DROP FUNCTION IF EXISTS public.create_meeting(
  uuid, text, timestamptz, timestamptz, text, text, text, uuid
);

REVOKE ALL ON FUNCTION public.create_meeting(
  uuid, text, timestamptz, timestamptz, text, text, text, uuid, uuid
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_meeting(
  uuid, text, timestamptz, timestamptz, text, text, text, uuid, uuid
) TO authenticated;

COMMENT ON FUNCTION public.create_meeting(
  uuid, text, timestamptz, timestamptz, text, text, text, uuid, uuid
) IS 'Create a meeting for an authenticated business member; optional board committee is validated against the same business. Older callers may omit the final committee argument.';
