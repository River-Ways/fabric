-- Meeting recording RPCs resolve tenant from the referenced meeting/capture/path.
CREATE OR REPLACE FUNCTION public.create_recording_upload_path(
  p_meeting_id uuid DEFAULT NULL,
  p_capture_id uuid DEFAULT NULL,
  p_media_type text DEFAULT 'recording'
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_meeting_business_id uuid;
  v_capture_business_id uuid;
  v_staff public.staff%ROWTYPE;
  v_path text;
BEGIN
  IF auth.uid() IS NULL OR (p_meeting_id IS NULL AND p_capture_id IS NULL) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id INTO v_meeting_business_id
    FROM public.meetings m
    WHERE m.id = p_meeting_id;
    IF v_meeting_business_id IS NULL THEN
      RAISE EXCEPTION 'Meeting not found or not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF p_capture_id IS NOT NULL THEN
    SELECT c.business_id INTO v_capture_business_id
    FROM public.meeting_captures c
    WHERE c.id = p_capture_id;
    IF v_capture_business_id IS NULL THEN
      RAISE EXCEPTION 'Capture not found or not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_meeting_business_id IS NOT NULL
     AND v_capture_business_id IS NOT NULL
     AND v_meeting_business_id IS DISTINCT FROM v_capture_business_id THEN
    RAISE EXCEPTION 'Meeting and capture belong to different businesses'
      USING ERRCODE = '42501';
  END IF;

  v_business_id := COALESCE(v_meeting_business_id, v_capture_business_id);

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF p_media_type IS NULL OR p_media_type NOT IN ('recording', 'transcript', 'capture', 'chat_export') THEN
    RAISE EXCEPTION 'Unsupported media type' USING ERRCODE = '23514';
  END IF;

  v_path := 'meetings/' ||
    COALESCE(p_meeting_id::text, 'capture-' || p_capture_id::text) ||
    '/' || extract(epoch FROM now())::bigint::text || '-' || gen_random_uuid()::text;

  IF p_meeting_id IS NOT NULL THEN
    INSERT INTO public.meeting_media
      (meeting_id, media_type, storage_path, processing_status)
    VALUES (p_meeting_id, p_media_type, v_path, 'pending');
  END IF;

  RETURN v_path;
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
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_staff public.staff%ROWTYPE;
  v_media_id uuid;
  v_capture_row_id uuid;
  v_updated integer := 0;
BEGIN
  IF auth.uid() IS NULL OR p_storage_path IS NULL OR length(btrim(p_storage_path)) = 0 THEN
    RETURN false;
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id, mm.id
      INTO v_business_id, v_media_id
    FROM public.meetings m
    JOIN public.meeting_media mm ON mm.meeting_id = m.id
    WHERE m.id = p_meeting_id
      AND mm.storage_path = p_storage_path
    FOR UPDATE OF mm;
  ELSIF p_capture_id IS NOT NULL THEN
    SELECT c.business_id, c.id
      INTO v_business_id, v_capture_row_id
    FROM public.meeting_captures c
    WHERE c.id = p_capture_id
      AND c.storage_path = p_storage_path
    FOR UPDATE;
  ELSE
    SELECT m.business_id, mm.id
      INTO v_business_id, v_media_id
    FROM public.meeting_media mm
    JOIN public.meetings m ON m.id = mm.meeting_id
    WHERE mm.storage_path = p_storage_path
    FOR UPDATE OF mm;

    IF v_business_id IS NULL THEN
      SELECT c.business_id, c.id
        INTO v_business_id, v_capture_row_id
      FROM public.meeting_captures c
      WHERE c.storage_path = p_storage_path
      FOR UPDATE;
    END IF;
  END IF;

  IF v_business_id IS NULL THEN
    RETURN false;
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RETURN false;
  END IF;

  IF v_media_id IS NOT NULL THEN
    UPDATE public.meeting_media
    SET processing_status = 'available',
        duration_seconds = GREATEST(p_duration_seconds, 0),
        size_bytes = GREATEST(p_size_bytes, 0)
    WHERE id = v_media_id
      AND storage_path = p_storage_path;
    GET DIAGNOSTICS v_updated = ROW_COUNT;
  END IF;

  IF v_capture_row_id IS NOT NULL THEN
    UPDATE public.meeting_captures
    SET processing_status = 'available',
        duration_seconds = GREATEST(p_duration_seconds, 0),
        size_bytes = GREATEST(p_size_bytes, 0)
    WHERE id = v_capture_row_id
      AND storage_path = p_storage_path;
    GET DIAGNOSTICS v_updated = ROW_COUNT;
  END IF;

  IF v_updated = 0 THEN
    RETURN false;
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      v_business_id,
      'recording_finalized',
      COALESCE(p_meeting_id, p_capture_id),
      jsonb_build_object('duration', p_duration_seconds, 'size', p_size_bytes)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.create_recording_upload_path(uuid,uuid,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.finalize_recording(text,integer,bigint,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(uuid,uuid,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.finalize_recording(text,integer,bigint,uuid,uuid) TO authenticated;
