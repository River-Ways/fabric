-- Recording playback and capture-view mutations must resolve target ownership directly.
CREATE OR REPLACE FUNCTION public.generate_recording_signed_url(
  p_storage_path text,
  p_expires_seconds integer DEFAULT 3600
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
  v_staff public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL OR p_storage_path IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT m.business_id INTO v_business_id
  FROM public.meeting_media mm
  JOIN public.meetings m ON m.id = mm.meeting_id
  WHERE mm.storage_path = p_storage_path
    AND mm.deleted_at IS NULL
    AND mm.processing_status = 'available'
  LIMIT 1;

  IF v_business_id IS NULL THEN
    SELECT c.business_id INTO v_business_id
    FROM public.meeting_captures c
    WHERE c.storage_path = p_storage_path
      AND c.deleted_at IS NULL
      AND c.processing_status = 'available'
    LIMIT 1;
  END IF;

  IF v_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RETURN NULL;
  END IF;

  -- The client creates the actual storage signed URL after this authorization gate.
  RETURN p_storage_path;
END;
$$;

CREATE OR REPLACE FUNCTION public.increment_capture_view(p_capture_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_business_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN;
  END IF;

  SELECT c.business_id INTO v_business_id
  FROM public.meeting_captures c
  WHERE c.id = p_capture_id
    AND c.deleted_at IS NULL
    AND c.processing_status = 'available';

  IF v_business_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = v_business_id
      AND COALESCE(s.is_active, true)
      AND COALESCE(s.active, true)
  ) THEN
    RETURN;
  END IF;

  UPDATE public.meeting_captures
  SET view_count = view_count + 1
  WHERE id = p_capture_id
    AND business_id = v_business_id
    AND deleted_at IS NULL
    AND processing_status = 'available';
END;
$$;

REVOKE ALL ON FUNCTION public.generate_recording_signed_url(text,integer) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.increment_capture_view(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_recording_signed_url(text,integer) TO authenticated;
GRANT EXECUTE ON FUNCTION public.increment_capture_view(uuid) TO authenticated;
