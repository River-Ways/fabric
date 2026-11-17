-- Meeting recording and capture RPC tenant-boundary regression.
-- The recording upload-path RPC creates meetings/<meeting UUID>/... paths.
-- Finalization must authorize against registered rows and tenant ownership,
-- not require the unrelated business UUID to appear in the path.

DO $suite$
DECLARE
  v_org_a UUID := 'a1000000-0000-0000-0000-000000000001';
  v_org_b UUID := 'b1000000-0000-0000-0000-000000000002';
  v_business_a UUID := 'a2000000-0000-0000-0000-000000000001';
  v_business_b UUID := 'b2000000-0000-0000-0000-000000000002';
  v_user_a UUID := 'a3000000-0000-0000-0000-000000000001';
  v_user_b UUID := 'b3000000-0000-0000-0000-000000000002';
  v_staff_a UUID := 'a4000000-0000-0000-0000-000000000001';
  v_staff_b UUID := 'b4000000-0000-0000-0000-000000000002';
  v_meeting_a UUID := 'a5000000-0000-0000-0000-000000000001';
  v_meeting_b UUID := 'b5000000-0000-0000-0000-000000000002';
  v_capture_id UUID;
  v_capture_result JSONB;
  v_path TEXT;
  v_foreign_path TEXT := 'meetings/b5000000-0000-0000-0000-000000000002/foreign-recording';
  v_denied BOOLEAN := false;
  v_ok BOOLEAN;
  v_status TEXT;
BEGIN
  -- Idempotent fixture reset.
  DELETE FROM public.meeting_media WHERE meeting_id IN (v_meeting_a, v_meeting_b);
  DELETE FROM public.meeting_captures WHERE business_id IN (v_business_a, v_business_b);
  DELETE FROM public.meetings WHERE id IN (v_meeting_a, v_meeting_b);
  DELETE FROM public.staff WHERE id IN (v_staff_a, v_staff_b);
  DELETE FROM public.businesses WHERE id IN (v_business_a, v_business_b);
  DELETE FROM auth.users WHERE id IN (v_user_a, v_user_b);
  DELETE FROM public.organizations WHERE id IN (v_org_a, v_org_b);

  INSERT INTO public.organizations (id, name)
  VALUES (v_org_a, 'Recording Tenant A'), (v_org_b, 'Recording Tenant B');
  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    (v_business_a, 'Recording Business A', v_org_a),
    (v_business_b, 'Recording Business B', v_org_b);
  INSERT INTO auth.users (id, email)
  VALUES
    (v_user_a, 'recording-a@test.invalid'),
    (v_user_b, 'recording-b@test.invalid');
  INSERT INTO public.staff (id, business_id, user_id, email, name, role, active)
  VALUES
    (v_staff_a, v_business_a, v_user_a, 'recording-a@test.invalid', 'Recording A', 'owner', true),
    (v_staff_b, v_business_b, v_user_b, 'recording-b@test.invalid', 'Recording B', 'owner', true);
  INSERT INTO public.meeting_media (meeting_id, media_type, storage_path, processing_status)
  VALUES (v_meeting_b, 'recording', v_foreign_path, 'pending');

  INSERT INTO public.meetings (id, business_id, staff_id, title, date, start_time)
  VALUES
    (v_meeting_a, v_business_a, v_staff_a, 'Tenant A meeting', CURRENT_DATE, TIME '09:00'),
    (v_meeting_b, v_business_b, v_staff_b, 'Tenant B meeting', CURRENT_DATE, TIME '10:00');

  -- A foreign meeting ID must not be attached to a capture in tenant A.
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user_a)::text, false);
  SET LOCAL ROLE authenticated;
  BEGIN
    PERFORM public.create_capture('Cross-tenant capture', 'screen', NULL, v_meeting_b);
  EXCEPTION WHEN insufficient_privilege THEN
    v_denied := true;
  END;
  IF NOT v_denied THEN
    RAISE EXCEPTION 'FAIL: create_capture accepted another business meeting ID';
  END IF;

  -- A valid same-business capture remains available to the existing UI flow.
  v_capture_result := public.create_capture('Tenant A capture', 'screen', NULL, v_meeting_a);
  v_capture_id := (v_capture_result->>'capture_id')::uuid;
  IF v_capture_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.meeting_captures
    WHERE id = v_capture_id
      AND business_id = v_business_a
      AND meeting_id = v_meeting_a
  ) THEN
    RAISE EXCEPTION 'FAIL: same-business capture was not created correctly';
  END IF;

  -- This is the actual path format returned by create_recording_upload_path.
  -- It contains the meeting UUID, not the business UUID.
  v_path := public.create_recording_upload_path(v_meeting_a, NULL, 'recording');
  IF position(v_business_a::text IN v_path) > 0 THEN
    RAISE EXCEPTION 'test fixture error: meeting path unexpectedly contains business UUID';
  END IF;
  v_ok := public.finalize_recording(v_path, 42, 4096, v_meeting_a, NULL);
  IF NOT v_ok THEN
    RAISE EXCEPTION 'FAIL: valid tenant recording path could not be finalized';
  END IF;
  SELECT processing_status INTO v_status
  FROM public.meeting_media
  WHERE meeting_id = v_meeting_a AND storage_path = v_path;
  IF v_status IS DISTINCT FROM 'available' THEN
    RAISE EXCEPTION 'FAIL: valid recording did not transition to available';
  END IF;

  -- A known path belonging to tenant B must not be finalized by tenant A.
  v_ok := public.finalize_recording(v_foreign_path, 60, 8192, v_meeting_b, NULL);
  IF v_ok THEN
    RAISE EXCEPTION 'FAIL: tenant A finalized tenant B recording';
  END IF;
  RESET ROLE;

  IF EXISTS (
    SELECT 1 FROM public.meeting_media
    WHERE meeting_id = v_meeting_b
      AND storage_path = v_foreign_path
      AND processing_status = 'available'
  ) THEN
    RAISE EXCEPTION 'FAIL: foreign recording state changed';
  END IF;

  RAISE NOTICE 'PASS: capture meeting IDs are tenant-bound; own recording paths finalize; foreign paths are rejected';
END
$suite$;
