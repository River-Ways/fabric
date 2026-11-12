-- Recording RPCs must resolve target ownership before authorizing the caller.
BEGIN;

DO $recording_scope$
DECLARE
  v_create text;
  v_finalize text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_recording_upload_path(uuid,uuid,text)'::regprocedure
  ) INTO v_create;
  SELECT pg_get_functiondef(
    'public.finalize_recording(text,integer,bigint,uuid,uuid)'::regprocedure
  ) INTO v_finalize;

  IF position('FROM public.meetings m' IN v_create) = 0
     OR position('FROM public.meeting_captures c' IN v_create) = 0
     OR position('v_meeting_business_id IS DISTINCT FROM v_capture_business_id' IN v_create) = 0
     OR position('s.user_id = auth.uid()' IN v_create) = 0
     OR position('s.business_id = v_business_id' IN v_create) = 0
     OR position('COALESCE(s.is_active, true)' IN v_create) = 0
     OR position('COALESCE(s.active, true)' IN v_create) = 0
     OR position('p_media_type IS NULL OR p_media_type NOT IN' IN v_create) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: recording upload path must authorize the exact target business';
  END IF;

  IF position('FROM public.meeting_media mm' IN v_finalize) = 0
     OR position('FROM public.meeting_captures c' IN v_finalize) = 0
     OR position('mm.storage_path = p_storage_path' IN v_finalize) = 0
     OR position('c.storage_path = p_storage_path' IN v_finalize) = 0
     OR position('s.user_id = auth.uid()' IN v_finalize) = 0
     OR position('s.business_id = v_business_id' IN v_finalize) = 0
     OR position('COALESCE(s.is_active, true)' IN v_finalize) = 0
     OR position('COALESCE(s.active, true)' IN v_finalize) = 0
     OR position('v_updated = 0' IN v_finalize) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: recording finalization must resolve and authorize the stored target row';
  END IF;

  RAISE NOTICE 'PASS: recording lifecycle RPCs enforce target-derived tenant authority';
END
$recording_scope$;

ROLLBACK;
