-- Restrict recording metadata and transcript visibility to the meeting
-- host or a listed participant. Browser roles cannot write media metadata.
DROP POLICY IF EXISTS meeting_media_business_read ON public.meeting_media;
DROP POLICY IF EXISTS meeting_media_host_write ON public.meeting_media;
DROP POLICY IF EXISTS meeting_media_host_or_participant_read ON public.meeting_media;
CREATE POLICY meeting_media_host_or_participant_read ON public.meeting_media
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_media.meeting_id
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
  );

REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_media FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.meeting_media TO authenticated;

-- Transcript text and timestamped segments are private meeting material.
DROP POLICY IF EXISTS meeting_transcripts_select ON public.meeting_transcripts;
DROP POLICY IF EXISTS meeting_transcripts_host_or_participant_read ON public.meeting_transcripts;
CREATE POLICY meeting_transcripts_host_or_participant_read ON public.meeting_transcripts
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_transcripts.meeting_id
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
  );

DROP POLICY IF EXISTS transcript_segments_select ON public.transcript_segments;
DROP POLICY IF EXISTS transcript_segments_host_or_participant_read ON public.transcript_segments;
CREATE POLICY transcript_segments_host_or_participant_read ON public.transcript_segments
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1
      FROM public.meeting_transcripts t
      JOIN public.meetings m ON m.id = t.meeting_id
      WHERE t.id = transcript_segments.transcript_id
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
  );

DROP POLICY IF EXISTS meeting_summaries_select ON public.meeting_summaries;
DROP POLICY IF EXISTS meeting_summaries_host_or_participant_read ON public.meeting_summaries;
CREATE POLICY meeting_summaries_host_or_participant_read ON public.meeting_summaries
  FOR SELECT TO authenticated
  USING (
    EXISTS (
      SELECT 1 FROM public.meetings m
      WHERE m.id = meeting_summaries.meeting_id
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
  );

-- Bind storage object access to an exact registered media/capture path.
DROP POLICY IF EXISTS "meeting_recordings_participant_read" ON storage.objects;
CREATE POLICY "meeting_recordings_participant_read" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      JOIN public.meetings m ON m.id = mm.meeting_id
      WHERE mm.storage_path = name
        AND m.id::TEXT = split_part(name, '/', 2)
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
      WHERE c.storage_path = name
        AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s WHERE s.business_id = c.business_id AND s.role IN ('owner','admin'))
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
      JOIN public.meetings m ON m.id = mm.meeting_id
      WHERE mm.storage_path = name
        AND m.id::TEXT = split_part(name, '/', 2)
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
      WHERE c.storage_path = name
        AND c.deleted_at IS NULL
        AND (
          c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s WHERE s.business_id = c.business_id AND s.role IN ('owner','admin'))
        )
    )
  )
);

DROP POLICY IF EXISTS "meeting_recordings_host_update" ON storage.objects;
CREATE POLICY "meeting_recordings_host_update" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      JOIN public.meetings m ON m.id = mm.meeting_id
      WHERE mm.storage_path = name
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.storage_path = name AND c.deleted_at IS NULL
        AND (c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')))
    )
  )
)
WITH CHECK (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      JOIN public.meetings m ON m.id = mm.meeting_id
      WHERE mm.storage_path = name
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.storage_path = name AND c.deleted_at IS NULL
        AND (c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')))
    )
  )
);

DROP POLICY IF EXISTS "meeting_recordings_host_delete" ON storage.objects;
CREATE POLICY "meeting_recordings_host_delete" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'meeting-recordings'
  AND (
    EXISTS (
      SELECT 1 FROM public.meeting_media mm
      JOIN public.meetings m ON m.id = mm.meeting_id
      WHERE mm.storage_path = name
        AND m.staff_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = m.business_id)
    )
    OR EXISTS (
      SELECT 1 FROM public.meeting_captures c
      WHERE c.storage_path = name AND c.deleted_at IS NULL
        AND (c.creator_id IN (SELECT s.id FROM public.get_current_staff() s WHERE s.business_id = c.business_id)
          OR EXISTS (SELECT 1 FROM public.get_current_staff() s WHERE s.business_id = c.business_id AND s.role IN ('owner','admin')))
    )
  )
);

-- Keep capture upload paths registered before the storage INSERT policy runs.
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
    SELECT m.business_id, m.staff_id INTO v_business_id, v_host_staff_id
    FROM public.meetings m WHERE m.id = p_meeting_id FOR UPDATE;
    IF v_business_id IS NULL THEN
      RAISE EXCEPTION 'Meeting not found' USING ERRCODE = '42501';
    END IF;
    IF NOT public.can_access_meeting(p_meeting_id) THEN
      RAISE EXCEPTION 'Meeting visibility does not permit media upload' USING ERRCODE = '42501';
    END IF;
    SELECT s.* INTO v_staff FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id LIMIT 1;
    IF v_staff.id IS NULL THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
    IF v_staff.id IS DISTINCT FROM v_host_staff_id AND NOT EXISTS (
      SELECT 1 FROM public.meeting_participants mp
      WHERE mp.meeting_id = p_meeting_id AND mp.staff_id = v_staff.id
        AND mp.status IN ('invited','joined','left','disconnected')
    ) THEN
      RAISE EXCEPTION 'Only the host or a listed participant can upload meeting media'
        USING ERRCODE = '42501';
    END IF;
    v_path := 'meetings/' || p_meeting_id::TEXT || '/'
      || extract(epoch from now())::bigint::TEXT || '-' || gen_random_uuid()::TEXT;
    INSERT INTO public.meeting_media(meeting_id,media_type,storage_path,processing_status)
    VALUES(p_meeting_id,p_media_type,v_path,'pending');
    RETURN v_path;
  END IF;

  SELECT c.business_id, c.creator_id INTO v_business_id, v_capture_creator
  FROM public.meeting_captures c
  WHERE c.id = p_capture_id AND c.deleted_at IS NULL
  FOR UPDATE;
  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Capture not found' USING ERRCODE = '42501';
  END IF;
  SELECT s.* INTO v_staff FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id LIMIT 1;
  IF v_staff.id IS NULL OR (v_staff.id IS DISTINCT FROM v_capture_creator
      AND v_staff.role NOT IN ('owner','admin')) THEN
    RAISE EXCEPTION 'Only the capture creator or a business owner/admin can upload capture media'
      USING ERRCODE = '42501';
  END IF;
  v_path := 'meetings/capture-' || p_capture_id::TEXT || '/'
    || extract(epoch from now())::bigint::TEXT || '-' || gen_random_uuid()::TEXT;
  UPDATE public.meeting_captures SET storage_path = v_path, processing_status = 'pending'
  WHERE id = p_capture_id AND business_id = v_business_id;
  RETURN v_path;
END;
$function$;

-- Browser clients cannot rewrite transcript text or timestamped evidence.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_transcripts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.transcript_segments FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.meeting_summaries FROM PUBLIC, anon, authenticated;

-- Finalization is an authenticated participant/creator action, not a
-- business-wide status write. The supplied path must identify an exact row.
CREATE OR REPLACE FUNCTION public.finalize_recording(
  p_storage_path TEXT,
  p_duration_seconds INT DEFAULT NULL,
  p_size_bytes BIGINT DEFAULT NULL,
  p_meeting_id UUID DEFAULT NULL,
  p_capture_id UUID DEFAULT NULL
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_meeting_id UUID;
  v_host_staff_id UUID;
  v_capture_creator UUID;
  v_staff RECORD;
BEGIN
  IF auth.uid() IS NULL OR p_storage_path IS NULL OR length(btrim(p_storage_path)) = 0 THEN
    RETURN FALSE;
  END IF;
  IF p_duration_seconds IS NOT NULL AND p_duration_seconds < 0 THEN
    RAISE EXCEPTION 'Duration cannot be negative' USING ERRCODE = '22023';
  END IF;
  IF p_size_bytes IS NOT NULL AND p_size_bytes < 0 THEN
    RAISE EXCEPTION 'File size cannot be negative' USING ERRCODE = '22023';
  END IF;

  SELECT m.business_id, m.id, m.staff_id
    INTO v_business_id, v_meeting_id, v_host_staff_id
  FROM public.meeting_media mm
  JOIN public.meetings m ON m.id = mm.meeting_id
  WHERE mm.storage_path = p_storage_path
    AND (p_meeting_id IS NULL OR m.id = p_meeting_id)
  FOR UPDATE OF mm;

  IF v_business_id IS NOT NULL THEN
    IF NOT public.can_access_meeting_material(v_meeting_id) THEN
      RAISE EXCEPTION 'Meeting visibility does not permit media finalization' USING ERRCODE = '42501';
    END IF;
    SELECT s.* INTO v_staff
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff.id IS NULL
       OR (v_staff.id IS DISTINCT FROM v_host_staff_id
           AND NOT EXISTS (
             SELECT 1 FROM public.meeting_participants mp
             WHERE mp.meeting_id = v_meeting_id
               AND mp.staff_id = v_staff.id
               AND mp.status IN ('invited','joined','left','disconnected')
           )) THEN
      RAISE EXCEPTION 'Only the meeting host or a listed participant can finalize media'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.meeting_media
    SET processing_status = 'available',
        duration_seconds = COALESCE(p_duration_seconds, duration_seconds),
        size_bytes = COALESCE(p_size_bytes, size_bytes),
        updated_at = NOW()
    WHERE storage_path = p_storage_path
      AND meeting_id = v_meeting_id;
  ELSE
    SELECT c.business_id, c.creator_id
      INTO v_business_id, v_capture_creator
    FROM public.meeting_captures c
    WHERE c.storage_path = p_storage_path
      AND (p_capture_id IS NULL OR c.id = p_capture_id)
      AND c.deleted_at IS NULL
    FOR UPDATE;

    IF v_business_id IS NULL THEN
      RETURN FALSE;
    END IF;
    SELECT s.* INTO v_staff
    FROM public.get_current_staff() s
    WHERE s.business_id = v_business_id
    LIMIT 1;
    IF v_staff.id IS NULL
       OR (v_staff.id IS DISTINCT FROM v_capture_creator
           AND v_staff.role NOT IN ('owner','admin')) THEN
      RAISE EXCEPTION 'Only the capture creator or a business owner/admin can finalize capture media'
        USING ERRCODE = '42501';
    END IF;

    UPDATE public.meeting_captures
    SET processing_status = 'available',
        duration_seconds = COALESCE(p_duration_seconds, duration_seconds),
        size_bytes = COALESCE(p_size_bytes, size_bytes),
        updated_at = NOW()
    WHERE storage_path = p_storage_path
      AND business_id = v_business_id;
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      v_business_id,
      'recording_finalized',
      COALESCE(v_meeting_id, p_capture_id),
      jsonb_build_object('duration',p_duration_seconds,'size',p_size_bytes)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;
  RETURN TRUE;
END;
$function$;

REVOKE ALL ON FUNCTION public.finalize_recording(TEXT,INT,BIGINT,UUID,UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_recording(TEXT,INT,BIGINT,UUID,UUID) TO authenticated;

DO $verify$
BEGIN
  IF has_table_privilege('authenticated', 'public.meeting_transcripts', 'INSERT')
     OR has_table_privilege('authenticated', 'public.transcript_segments', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_summaries', 'INSERT') THEN
    RAISE EXCEPTION 'Browser roles retain direct transcript or summary writes';
  END IF;
  IF has_table_privilege('authenticated', 'public.meeting_media', 'INSERT')
     OR has_table_privilege('authenticated', 'public.meeting_media', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.meeting_media', 'DELETE') THEN
    RAISE EXCEPTION 'Browser roles retain direct meeting media writes';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname='meeting_recordings_participant_read'
      AND qual ILIKE '%meeting_participants%'
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname='storage' AND tablename='objects'
      AND policyname='meeting_recordings_participant_insert'
      AND with_check ILIKE '%meeting_media%'
  ) THEN
    RAISE EXCEPTION 'Meeting recording storage policies are not participant and path scoped';
  END IF;
END
$verify$;
