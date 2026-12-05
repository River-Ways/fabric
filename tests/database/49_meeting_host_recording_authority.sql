\set ON_ERROR_STOP on
BEGIN;

INSERT INTO auth.users (id, email)
VALUES
  ('49000000-0000-4000-8000-000000000001', 'meeting-owner@avenize.test'),
  ('49000000-0000-4000-8000-000000000002', 'meeting-member@avenize.test'),
  ('49000000-0000-4000-8000-000000000003', 'meeting-joiner@avenize.test')
ON CONFLICT (id) DO NOTHING;

UPDATE auth.users
SET email_confirmed_at = now()
WHERE id IN (
  '49000000-0000-4000-8000-000000000001',
  '49000000-0000-4000-8000-000000000002',
  '49000000-0000-4000-8000-000000000003'
);

CREATE TEMP TABLE meeting_privacy_fixture (
  business_id uuid NOT NULL,
  owner_staff_id uuid NOT NULL,
  member_staff_id uuid,
  joiner_staff_id uuid,
  meeting_id uuid,
  recording_path text
);
GRANT SELECT, INSERT, UPDATE ON meeting_privacy_fixture TO authenticated;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
SET LOCAL ROLE authenticated;

INSERT INTO meeting_privacy_fixture (business_id, owner_staff_id)
SELECT p_business_id, p_staff_id
FROM public.create_business_and_owner(
  'Meeting Privacy Test Business',
  'services',
  'Meeting Privacy Owner',
  'Owner'
);

RESET ROLE;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, active, is_active
)
SELECT
  '49000000-0000-4000-8000-000000000011',
  business_id,
  '49000000-0000-4000-8000-000000000002',
  'Meeting Privacy Member',
  'Meeting Privacy Member',
  'meeting-member@avenize.test',
  'staff',
  true,
  true
FROM meeting_privacy_fixture;

INSERT INTO public.staff (
  id, business_id, user_id, name, full_name, email, role, active, is_active
)
SELECT
  '49000000-0000-4000-8000-000000000012',
  business_id,
  '49000000-0000-4000-8000-000000000003',
  'Meeting Privacy Joiner',
  'Meeting Privacy Joiner',
  'meeting-joiner@avenize.test',
  'staff',
  true,
  true
FROM meeting_privacy_fixture;

UPDATE meeting_privacy_fixture
SET member_staff_id = '49000000-0000-4000-8000-000000000011',
    joiner_staff_id = '49000000-0000-4000-8000-000000000012';

-- Create and join the meeting as its owner.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

WITH created_meeting AS (
  SELECT created.meeting_id
  FROM meeting_privacy_fixture f
  CROSS JOIN LATERAL public.create_meeting(
    p_business_id => f.business_id,
    p_title => 'Meeting Host Authority Test',
    p_scheduled_start => now(),
    p_scheduled_end => now() + interval '30 minutes',
    p_meeting_type => 'internal',
    p_visibility => 'business',
    p_description => 'Ephemeral database security test',
    p_created_by => f.owner_staff_id
  ) AS created
)
UPDATE meeting_privacy_fixture f
SET meeting_id = created_meeting.meeting_id
FROM created_meeting;

SELECT public.join_meeting(meeting_id, NULL)
FROM meeting_privacy_fixture;

SELECT public.invite_meeting_participant(meeting_id, member_staff_id)
FROM meeting_privacy_fixture;

-- The invited member joins as themselves.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
SELECT public.join_meeting(meeting_id, NULL)
FROM meeting_privacy_fixture;

-- Non-hosts cannot start/end meetings, start/stop recordings, invite, or create/finalize recordings.
DO $member_authority_assertions$
DECLARE
  v_meeting_id uuid;
  v_joiner_id uuid;
  v_rows integer;
  v_denied boolean;
BEGIN
  SELECT meeting_id, joiner_staff_id INTO v_meeting_id, v_joiner_id
  FROM meeting_privacy_fixture;

  v_denied := false;
  BEGIN
    PERFORM public.start_meeting(v_meeting_id);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host started the meeting'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.end_meeting(v_meeting_id);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host ended the meeting'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.start_meeting_recording(v_meeting_id, true);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the joined meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host started a recording'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.invite_meeting_participant(v_meeting_id, v_joiner_id);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host or a business manager%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host invited a meeting participant'; END IF;

  UPDATE public.meetings
  SET title = 'Unauthorized member title change'
  WHERE id = v_meeting_id;
  GET DIAGNOSTICS v_rows = ROW_COUNT;
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'A non-host changed meeting details through direct table update';
  END IF;

  v_denied := false;
  BEGIN
    PERFORM public.create_recording_upload_path(v_meeting_id, NULL, 'recording');
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host created a recording upload path'; END IF;

  v_denied := false;
  BEGIN
    PERFORM public.finalize_recording('meetings/invalid/path', 10, 100, v_meeting_id, NULL);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'A non-host finalized a recording'; END IF;
END;
$member_authority_assertions$;

-- The host cannot start without explicitly attesting that all participants consented.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

DO $consent_attestation_assertion$
DECLARE
  v_meeting_id uuid;
  v_denied boolean := false;
BEGIN
  SELECT meeting_id INTO v_meeting_id FROM meeting_privacy_fixture;
  BEGIN
    PERFORM public.start_meeting_recording(v_meeting_id, false);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Recording requires explicit confirmation%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Recording started without an explicit consent attestation'; END IF;
END;
$consent_attestation_assertion$;

SELECT public.start_meeting_recording(meeting_id, true)
FROM meeting_privacy_fixture;

-- A new participant joining during recording must pause it server-side.
SELECT public.invite_meeting_participant(meeting_id, joiner_staff_id)
FROM meeting_privacy_fixture;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000003","role":"authenticated"}',
  true
);
SELECT public.join_meeting(meeting_id, NULL)
FROM meeting_privacy_fixture;

DO $pause_assertion$
DECLARE
  v_meeting_id uuid;
  v_status text;
BEGIN
  SELECT meeting_id INTO v_meeting_id FROM meeting_privacy_fixture;
  SELECT recording_status INTO v_status FROM public.meetings WHERE id = v_meeting_id;
  IF v_status IS DISTINCT FROM 'paused' THEN
    RAISE EXCEPTION 'A participant joining during recording must pause it; got %', v_status;
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_participant_events
    WHERE meeting_id = v_meeting_id
      AND event_type = 'recording_paused'
      AND metadata->>'reason' = 'participant_joined'
  ) THEN
    RAISE EXCEPTION 'Participant-join recording pause was not audit logged';
  END IF;
END;
$pause_assertion$;

-- The host can stop, create a meeting-scoped path, and finalize it. The path
-- intentionally does not contain business_id; finalization must use exact DB ownership.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
SELECT public.stop_meeting_recording(meeting_id)
FROM meeting_privacy_fixture;

UPDATE meeting_privacy_fixture f
SET recording_path = public.create_recording_upload_path(f.meeting_id, NULL, 'recording');

DO $path_assertion$
DECLARE
  v_business_id uuid;
  v_meeting_id uuid;
  v_path text;
BEGIN
  SELECT business_id, meeting_id, recording_path
    INTO v_business_id, v_meeting_id, v_path
  FROM meeting_privacy_fixture;

  IF v_path IS NULL OR position(v_business_id::text IN v_path) > 0 THEN
    RAISE EXCEPTION 'Recording path format unexpectedly contains business id or is empty: %', v_path;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_media
    WHERE meeting_id = v_meeting_id
      AND storage_path = v_path
      AND processing_status = 'pending'
  ) THEN
    RAISE EXCEPTION 'Recording upload path did not create its pending media record';
  END IF;
END;
$path_assertion$;

SELECT public.finalize_recording(recording_path, 60, 2048, meeting_id, NULL)
FROM meeting_privacy_fixture;

DO $finalize_assertion$
DECLARE
  v_meeting_id uuid;
  v_path text;
BEGIN
  SELECT meeting_id, recording_path INTO v_meeting_id, v_path
  FROM meeting_privacy_fixture;

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_media
    WHERE meeting_id = v_meeting_id
      AND storage_path = v_path
      AND processing_status = 'available'
      AND duration_seconds = 60
      AND size_bytes = 2048
  ) THEN
    RAISE EXCEPTION 'Recording finalization did not register exact media path and metadata';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.meetings
    WHERE id = v_meeting_id
      AND recording_status = 'available'
      AND recording_started_at IS NOT NULL
      AND recording_consent_attested_at IS NOT NULL
      AND recording_consent_attested_by = (
        SELECT owner_staff_id FROM meeting_privacy_fixture
      )
  ) THEN
    RAISE EXCEPTION 'Meeting recording state or host consent attestation was not persisted';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.meeting_participant_events
    WHERE meeting_id = v_meeting_id
      AND event_type = 'recording_consent_attested'
      AND metadata->>'attestation' = 'host_confirmed_all_participants_consented'
  ) OR NOT EXISTS (
    SELECT 1 FROM public.meeting_participant_events
    WHERE meeting_id = v_meeting_id
      AND event_type = 'recording_finalized'
  ) THEN
    RAISE EXCEPTION 'Recording consent/finalization audit events are missing';
  END IF;
END;
$finalize_assertion$;

-- External guest participants are blocked until secure per-invite tokens and
-- a guest consent path are implemented.
RESET ROLE;
DO $guest_guard_assertion$
DECLARE
  v_meeting_id uuid;
  v_denied boolean := false;
BEGIN
  SELECT meeting_id INTO v_meeting_id FROM meeting_privacy_fixture;
  BEGIN
    INSERT INTO public.meeting_participants (
      meeting_id, role, status, guest_name, guest_email
    )
    VALUES (v_meeting_id, 'guest', 'joined', 'Unverified Guest', 'guest@invalid.test');
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%External guest joining is disabled%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Unverified guest was allowed to join a meeting'; END IF;
END;
$guest_guard_assertion$;

SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);

-- The host can end the meeting; non-host authority remains denied.
SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000002","role":"authenticated"}',
  true
);
DO $non_host_end_assertion$
DECLARE
  v_meeting_id uuid;
  v_denied boolean := false;
BEGIN
  SELECT meeting_id INTO v_meeting_id FROM meeting_privacy_fixture;
  BEGIN
    PERFORM public.end_meeting(v_meeting_id);
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE '%Only the meeting host%' THEN RAISE; END IF;
    v_denied := true;
  END;
  IF NOT v_denied THEN RAISE EXCEPTION 'Non-host ended the meeting'; END IF;
END;
$non_host_end_assertion$;

SELECT set_config(
  'request.jwt.claims',
  '{"sub":"49000000-0000-4000-8000-000000000001","role":"authenticated"}',
  true
);
SELECT public.end_meeting(meeting_id)
FROM meeting_privacy_fixture;

DO $privilege_assertions$
BEGIN
  IF has_table_privilege('authenticated', 'public.meetings', 'INSERT')
     OR has_column_privilege('authenticated', 'public.meetings', 'status', 'UPDATE')
     OR NOT has_column_privilege('authenticated', 'public.meetings', 'title', 'UPDATE') THEN
    RAISE EXCEPTION 'Meetings direct-write column grants are not least-privilege';
  END IF;

  IF has_table_privilege('authenticated', 'public.meeting_participants', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_participants', 'DELETE')
     OR has_table_privilege('authenticated', 'public.meeting_participant_events', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_media', 'INSERT') THEN
    RAISE EXCEPTION 'Participant, event, or media writes remain directly client-accessible';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.meeting_captures', 'INSERT') THEN
    RAISE EXCEPTION 'Owner-scoped direct capture insertion was accidentally removed';
  END IF;

  IF has_function_privilege('anon', 'public.join_meeting(uuid,text)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.start_meeting_recording(uuid,boolean)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.stop_meeting_recording(uuid)', 'EXECUTE')
     OR has_function_privilege('anon', 'public.invite_meeting_participant(uuid,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous execution remains enabled for authenticated meeting RPCs';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'meeting-recordings_host_upload'
      AND cmd = 'INSERT'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND policyname = 'meeting-captures_owner_delete'
      AND cmd = 'DELETE'
  ) THEN
    RAISE EXCEPTION 'Meeting recording/capture storage policies are missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('meetings','meeting_participants','meeting_participant_events','meeting_media','meeting_captures')
      AND policyname IN (
        'Business members can insert meetings',
        'Business members can update meetings',
        'Business members can delete meetings',
        'meeting_participants_host_insert',
        'meeting_participants_host_update',
        'meeting_participants_host_delete',
        'meeting_participant_events_host_insert',
        'meeting_media_host_write',
        'meeting_captures_insert',
        'meeting_captures_update',
        'meeting_captures_delete'
      )
  ) THEN
    RAISE EXCEPTION 'Legacy broad meeting write policies remain active';
  END IF;
END;
$privilege_assertions$;

ROLLBACK;
