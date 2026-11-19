-- Meeting recordings: storage access must follow meeting participation,
-- not broad tenant membership. Capture objects remain creator/admin scoped.
-- The private bucket alone is not an authorization boundary.

CREATE OR REPLACE FUNCTION public.create_recording_upload_path(
  p_meeting_id UUID DEFAULT NULL,
  p_capture_id UUID DEFAULT NULL,
  p_media_type TEXT DEFAULT 'recording'
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff RECORD;
  v_capture_creator UUID;
  v_path TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF (p_meeting_id IS NULL) = (p_capture_id IS NULL) THEN
    RAISE EXCEPTION 'Provide exactly one meeting or capture id' USING ERRCODE = '22023';
  END IF;
  IF p_media_type NOT IN ('recording','transcript','capture','chat_export') THEN
    RAISE EXCEPTION 'Unsupported media type' USING ERRCODE = '22023';
  END IF;

  IF p_meeting_id IS NOT NULL THEN
    SELECT m.business_id, m.staff_id
      INTO v_business_id, v_host_staff_id
    FROM public.meetings m
    WHERE m.id = p_meeting_id
    FOR UPDATE;
    IF v_business_id IS NULL THEN
      RAISE EXCEPTION 'Meeting not found' USING ERRCODE = '42501';
    END IF;
    IF NOT public.can_access_meeting_material(p_meeting_id) THEN
      RAISE EXCEPTION 'Meeting visibility does not permit media upload' USING ERRCODE = '42501';
    END IF;

    SELECT s.* INTO v_staff
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff.id IS NULL THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;

    IF v_staff.id IS DISTINCT FROM v_host_staff_id
       AND NOT EXISTS (
         SELECT 1 FROM public.meeting_participants mp
         WHERE mp.meeting_id = p_meeting_id
           AND mp.staff_id = v_staff.id
           AND mp.status IN ('invited','joined','left','disconnected')
       ) THEN
      RAISE EXCEPTION 'Only the host or a listed participant can upload meeting media'
        USING ERRCODE = '42501';
    END IF;

    v_path := 'meetings/' || p_meeting_id::TEXT
      || '/' || extract(epoch from now())::bigint::TEXT || '-' || gen_random_uuid()::TEXT;

    INSERT INTO public.meeting_media (
      meeting_id, media_type, storage_path, processing_status
    )
    VALUES (p_meeting_id, p_media_type, v_path, 'pending');

    RETURN v_path;
  END IF;

  SELECT c.business_id, c.creator_id
    INTO v_business_id, v_capture_creator
  FROM public.meeting_captures c
  WHERE c.id = p_capture_id
    AND c.deleted_at IS NULL
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Capture not found' USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;
  IF v_staff.id IS NULL
     OR (v_staff.id IS DISTINCT FROM v_capture_creator
         AND v_staff.role NOT IN ('owner','admin')) THEN
    RAISE EXCEPTION 'Only the capture creator or a business owner/admin can upload capture media'
      USING ERRCODE = '42501';
  END IF;

  v_path := 'meetings/capture-' || p_capture_id::TEXT
    || '/' || extract(epoch from now())::bigint::TEXT || '-' || gen_random_uuid()::TEXT;
  RETURN v_path;
END;
$function$;

REVOKE ALL ON FUNCTION public.create_recording_upload_path(UUID,UUID,TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_recording_upload_path(UUID,UUID,TEXT) TO authenticated;

CREATE OR REPLACE FUNCTION public.generate_recording_signed_url(
  p_storage_path TEXT,
  p_expires_seconds INT DEFAULT 3600
)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff RECORD;
  v_capture_creator UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN NULL;
  END IF;
  IF p_storage_path IS NULL OR length(btrim(p_storage_path)) = 0
     OR p_expires_seconds < 60 OR p_expires_seconds > 3600 THEN
    RETURN NULL;
  END IF;

  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
  FROM public.meeting_media mm
  JOIN public.meetings m ON m.id = mm.meeting_id
  WHERE mm.storage_path = p_storage_path
    AND mm.media_type IN ('recording','transcript','capture','chat_export')
  LIMIT 1;

  IF v_business_id IS NOT NULL THEN
    IF NOT public.can_access_meeting_material((SELECT mm.meeting_id FROM public.meeting_media mm WHERE mm.storage_path = p_storage_path LIMIT 1)) THEN
      RETURN NULL;
    END IF;
    SELECT s.* INTO v_staff
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff.id IS NULL THEN
      RETURN NULL;
    END IF;
    IF v_staff.id IS DISTINCT FROM v_host_staff_id
       AND NOT EXISTS (
         SELECT 1 FROM public.meeting_participants mp
         JOIN public.meetings m ON m.id = mp.meeting_id
         WHERE m.id = (
           SELECT mm.meeting_id FROM public.meeting_media mm
           WHERE mm.storage_path = p_storage_path LIMIT 1
         )
           AND mp.staff_id = v_staff.id
           AND mp.status IN ('invited','joined','left','disconnected')
       ) THEN
      RETURN NULL;
    END IF;
    RETURN p_storage_path;
  END IF;

  SELECT c.business_id, c.creator_id
    INTO v_business_id, v_capture_creator
  FROM public.meeting_captures c
  WHERE c.storage_path = p_storage_path
    AND c.deleted_at IS NULL
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN NULL;
  END IF;

  SELECT s.* INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff.id IS NULL
     OR (v_staff.id IS DISTINCT FROM v_capture_creator
         AND v_staff.role NOT IN ('owner','admin')) THEN
    RETURN NULL;
  END IF;

  RETURN p_storage_path;
END;
$function$;

REVOKE ALL ON FUNCTION public.generate_recording_signed_url(TEXT,INT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_recording_signed_url(TEXT,INT) TO authenticated;

-- Replace the four broad tenant policies on the private meeting bucket.
DROP POLICY IF EXISTS "meeting_recordings_business_read" ON storage.objects;
DROP POLICY IF EXISTS "meeting_recordings_business_write" ON storage.objects;
DROP POLICY IF EXISTS "meeting_recordings_business_update" ON storage.objects;
DROP POLICY IF EXISTS "meeting_recordings_business_delete" ON storage.objects;

DROP POLICY IF EXISTS "meeting_recordings_participant_read" ON storage.objects;
CREATE POLICY "meeting_recordings_participant_read" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id::TEXT = split_part(name, '/', 2)
        AND (
          m.staff_id IN (
            SELECT s.id FROM public.get_current_staff() s
            WHERE s.business_id = m.business_id
          )
          OR EXISTS (
            SELECT 1 FROM public.meeting_participants mp
            WHERE mp.meeting_id = m.id
              AND mp.staff_id IN (
                SELECT s.id FROM public.get_current_staff() s
                WHERE s.business_id = m.business_id
              )
              AND mp.status IN ('invited','joined','left','disconnected')
          )
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.id::TEXT = regexp_replace(split_part(name, '/', 2), '^capture-', '')
        AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() s
            WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')
          )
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
      SELECT 1 FROM public.meetings m
      WHERE m.id::TEXT = split_part(name, '/', 2)
        AND (
          m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
          OR EXISTS (
            SELECT 1 FROM public.meeting_participants mp
            WHERE mp.meeting_id = m.id
              AND mp.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
              AND mp.status IN ('invited','joined','left','disconnected')
          )
        )
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.id::TEXT = regexp_replace(split_part(name, '/', 2), '^capture-', '')
        AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() s
            WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')
          )
        )
    )
  )
);

DROP POLICY IF EXISTS "meeting_recordings_host_update" ON storage.objects;
CREATE POLICY "meeting_recordings_host_update" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id::TEXT = split_part(name, '/', 2)
      AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
  )
)
WITH CHECK (
  bucket_id = 'meeting-recordings'
  AND EXISTS (
    SELECT 1 FROM public.meetings m
    WHERE m.id::TEXT = split_part(name, '/', 2)
      AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
  )
);

DROP POLICY IF EXISTS "meeting_recordings_host_delete" ON storage.objects;
CREATE POLICY "meeting_recordings_host_delete" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id::TEXT = split_part(name, '/', 2)
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.id::TEXT = regexp_replace(split_part(name, '/', 2), '^capture-', '')
        AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (
            SELECT 1 FROM public.get_current_staff() s
            WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')
          )
        )
    )
  )
);

DO $verify$
DECLARE
  v_read TEXT;
  v_write TEXT;
  v_signed TEXT;
BEGIN
  SELECT qual INTO v_read FROM pg_policies
  WHERE schemaname='storage' AND tablename='objects'
    AND policyname='meeting_recordings_participant_read';
  SELECT with_check INTO v_write FROM pg_policies
  WHERE schemaname='storage' AND tablename='objects'
    AND policyname='meeting_recordings_participant_insert';
  SELECT pg_get_functiondef('public.generate_recording_signed_url(text,integer)'::regprocedure)
    INTO v_signed;

  IF v_read IS NULL OR v_write IS NULL
     OR position('MEETING_PARTICIPANTS' IN upper(v_read)) = 0
     OR position('MEETING_PARTICIPANTS' IN upper(v_write)) = 0 THEN
    RAISE EXCEPTION 'Meeting storage policies do not enforce participant access';
  END IF;
  IF position('MEETING_PARTICIPANTS' IN upper(v_signed)) = 0
     OR position('V_STAFF.ROLE NOT IN' IN upper(v_signed)) > 0 THEN
    RAISE EXCEPTION 'Recording signed-URL RPC does not enforce participant identity';
  END IF;
END
$verify$;
