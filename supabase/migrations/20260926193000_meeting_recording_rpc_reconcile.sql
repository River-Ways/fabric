-- Meeting recording RPC reconciliation.
-- The original Phase B migration exists in the repository, but this RPC was
-- absent from the live production schema. Keep production aligned with the
-- current meeting recording contract and harden the SECURITY DEFINER boundary.

CREATE OR REPLACE FUNCTION public.create_recording_upload_path(
  p_meeting_id UUID DEFAULT NULL,
  p_capture_id UUID DEFAULT NULL,
  p_media_type TEXT DEFAULT 'recording'
) RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_staff RECORD;
  v_path TEXT;
  v_meeting_id UUID := p_meeting_id;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff() LIMIT 1;

  IF v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_meeting_id IS NULL AND p_capture_id IS NULL THEN
    RAISE EXCEPTION 'Either p_meeting_id or p_capture_id is required';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    PERFORM 1
      FROM public.meetings m
     WHERE m.id = p_meeting_id
       AND m.business_id = v_staff.business_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Meeting not found or not authorized';
    END IF;
  END IF;

  IF p_capture_id IS NOT NULL THEN
    PERFORM 1
      FROM public.meeting_captures c
     WHERE c.id = p_capture_id
       AND c.business_id = v_staff.business_id;

    IF NOT FOUND THEN
      RAISE EXCEPTION 'Capture not found or not authorized';
    END IF;
  END IF;

  IF p_media_type NOT IN ('recording', 'transcript', 'capture', 'chat_export') THEN
    RAISE EXCEPTION 'Unsupported media type';
  END IF;

  v_path := 'meetings/' || COALESCE(v_meeting_id::TEXT, 'capture-' || p_capture_id::TEXT)
    || '/' || extract(epoch from now())::bigint::TEXT || '-' || gen_random_uuid()::TEXT;

  IF p_meeting_id IS NOT NULL THEN
    INSERT INTO public.meeting_media (
      meeting_id, media_type, storage_path, processing_status
    )
    VALUES (
      p_meeting_id, p_media_type, v_path, 'pending'
    );
  END IF;

  RETURN v_path;
END;
$$;

REVOKE ALL ON FUNCTION public.create_recording_upload_path(UUID, UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(UUID, UUID, TEXT) TO authenticated;
