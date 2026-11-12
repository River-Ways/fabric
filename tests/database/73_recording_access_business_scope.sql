-- Recording playback and view counters must authorize the exact target tenant.
BEGIN;

DO $recording_access_scope$
DECLARE
  v_signed text;
  v_view text;
BEGIN
  SELECT pg_get_functiondef(
    'public.generate_recording_signed_url(text,integer)'::regprocedure
  ) INTO v_signed;
  SELECT pg_get_functiondef(
    'public.increment_capture_view(uuid)'::regprocedure
  ) INTO v_view;

  IF position('FROM public.meeting_media mm' IN v_signed) = 0
     OR position('FROM public.meeting_captures c' IN v_signed) = 0
     OR position('s.user_id = auth.uid()' IN v_signed) = 0
     OR position('s.business_id = v_business_id' IN v_signed) = 0
     OR position('COALESCE(s.is_active, true)' IN v_signed) = 0
     OR position('COALESCE(s.active, true)' IN v_signed) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: signed URL gate must authorize the stored target business';
  END IF;

  IF position('FROM public.meeting_captures c' IN v_view) = 0
     OR position('s.user_id = auth.uid()' IN v_view) = 0
     OR position('s.business_id = v_business_id' IN v_view) = 0
     OR position('COALESCE(s.is_active, true)' IN v_view) = 0
     OR position('COALESCE(s.active, true)' IN v_view) = 0
     OR position('c.processing_status = ''available''' IN v_view) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: capture view counter must authorize an active member of its target business';
  END IF;

  RAISE NOTICE 'PASS: recording access and view counter are tenant-scoped';
END
$recording_access_scope$;

ROLLBACK;
