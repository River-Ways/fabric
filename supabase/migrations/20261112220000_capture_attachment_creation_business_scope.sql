-- Quick-capture attachment creation must bind to an explicit workspace.
DROP FUNCTION IF EXISTS public.create_capture_attachment(text,text,text,bigint);
CREATE OR REPLACE FUNCTION public.create_capture_attachment(
  p_kind text,
  p_file_name text,
  p_mime_type text,
  p_business_id uuid,
  p_size_bytes bigint DEFAULT NULL
) RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_id uuid;
  v_path text;
  v_max_bytes bigint;
  v_safe_name text;
  v_allowed boolean;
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

  IF p_kind IS NULL OR p_kind NOT IN ('file', 'image', 'audio') THEN
    RETURN jsonb_build_object('error', 'Invalid attachment kind');
  END IF;

  v_max_bytes := CASE p_kind
    WHEN 'image' THEN 15728640
    WHEN 'audio' THEN 52428800
    ELSE 26214400
  END;
  IF p_size_bytes IS NOT NULL AND p_size_bytes < 0 THEN
    RETURN jsonb_build_object('error', 'Invalid file size');
  END IF;
  IF p_size_bytes IS NOT NULL AND p_size_bytes > v_max_bytes THEN
    RETURN jsonb_build_object('error', 'File too large', 'max_bytes', v_max_bytes);
  END IF;

  v_allowed := CASE p_kind
    WHEN 'image' THEN p_mime_type LIKE 'image/%'
    WHEN 'audio' THEN p_mime_type LIKE 'audio/%' OR p_mime_type = 'video/webm'
    ELSE p_mime_type IN (
      'application/pdf', 'text/plain', 'text/csv',
      'application/msword',
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'application/vnd.ms-excel',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'application/zip'
    ) OR p_mime_type LIKE 'image/%'
  END;
  IF NOT COALESCE(v_allowed, false) THEN
    RETURN jsonb_build_object('error', 'File type not allowed', 'mime_type', p_mime_type);
  END IF;

  v_id := gen_random_uuid();
  v_safe_name := regexp_replace(coalesce(nullif(p_file_name, ''), 'file'), '[/\\\x00-\x1f]', '_', 'g');
  v_path := 'captures/' || p_business_id::text || '/' || v_id::text || '/' || v_safe_name;

  INSERT INTO public.capture_attachments (
    id, business_id, staff_id, kind, file_name, mime_type, size_bytes, storage_path, status
  ) VALUES (
    v_id, p_business_id, v_staff.id, p_kind,
    coalesce(nullif(p_file_name, ''), 'file'), p_mime_type, p_size_bytes, v_path, 'pending'
  );

  RETURN jsonb_build_object('attachment_id', v_id, 'storage_path', v_path, 'max_bytes', v_max_bytes);
END;
$$;

REVOKE ALL ON FUNCTION public.create_capture_attachment(text,text,text,uuid,bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_capture_attachment(text,text,text,uuid,bigint) TO authenticated;
