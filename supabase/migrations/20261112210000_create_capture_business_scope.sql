-- Capture creation requires an explicit workspace and same-business meeting link.
DROP FUNCTION IF EXISTS public.create_capture(text,text,text,uuid);
CREATE OR REPLACE FUNCTION public.create_capture(
  p_title text,
  p_capture_type text DEFAULT 'screen',
  p_description text DEFAULT NULL,
  p_meeting_id uuid DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_capture_id uuid;
  v_path text;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RETURN jsonb_build_object('error', 'Not authorized');
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RETURN jsonb_build_object('error', 'Not authorized');
  END IF;

  IF p_meeting_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id = p_meeting_id
      AND m.business_id = p_business_id
  ) THEN
    RETURN jsonb_build_object('error', 'Meeting not found or not authorized');
  END IF;

  IF p_title IS NULL OR length(btrim(p_title)) = 0
     OR p_capture_type IS NULL
     OR p_capture_type NOT IN ('screen', 'camera', 'screen_with_camera', 'audio_only') THEN
    RAISE EXCEPTION 'Invalid capture details' USING ERRCODE = '23514';
  END IF;

  v_path := 'meetings/capture-' || extract(epoch FROM now())::bigint::text
    || '-' || gen_random_uuid()::text;

  INSERT INTO public.meeting_captures (
    business_id, title, description, capture_type, storage_path,
    processing_status, creator_id, meeting_id
  )
  VALUES (
    p_business_id, p_title, p_description, p_capture_type, v_path,
    'pending', v_staff.id, p_meeting_id
  )
  RETURNING id INTO v_capture_id;

  BEGIN
    PERFORM public.emit_business_event(
      p_business_id,
      'capture_created',
      v_capture_id,
      jsonb_build_object('capture_type', p_capture_type, 'meeting_id', p_meeting_id)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN jsonb_build_object('capture_id', v_capture_id, 'upload_path', v_path);
END;
$$;

REVOKE ALL ON FUNCTION public.create_capture(text,text,text,uuid,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_capture(text,text,text,uuid,uuid) TO authenticated;
