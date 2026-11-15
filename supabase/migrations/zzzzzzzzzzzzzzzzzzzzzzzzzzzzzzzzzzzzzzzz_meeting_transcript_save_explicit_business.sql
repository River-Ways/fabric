-- Make transcript persistence explicitly tenant-bound and caller-authenticated.
-- The former seven-argument RPC selected an arbitrary current staff row and
-- the Edge Function called it with service_role, for which auth.uid() is NULL.
-- Replace it with an eight-argument contract that requires the selected
-- business and validates the caller's direct active staff membership.

DROP FUNCTION IF EXISTS public.save_transcript(uuid, text, text, integer, jsonb, text, text[]);

CREATE FUNCTION public.save_transcript(
  p_meeting_id uuid,
  p_business_id uuid,
  p_full_text text,
  p_language text DEFAULT 'en',
  p_duration_seconds integer DEFAULT NULL,
  p_segments jsonb DEFAULT NULL,
  p_summary text DEFAULT NULL,
  p_key_points text[] DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $function$
DECLARE
  v_staff_count integer;
  v_transcript_id uuid;
  v_summary_id uuid;
  v_segment jsonb;
  v_segment_index integer := 0;
  v_updated integer;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_business_id IS NULL THEN
    RAISE EXCEPTION 'Selected business is required' USING ERRCODE = '22023';
  END IF;

  SELECT count(*)
    INTO v_staff_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'A single active staff membership in the selected business is required'
      USING ERRCODE = '42501';
  END IF;

  -- Lock the exact meeting and require the state claimed by this invocation.
  PERFORM 1
  FROM public.meetings m
  WHERE m.id = p_meeting_id
    AND m.business_id = p_business_id
    AND m.transcript_status = 'processing'
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Meeting is not processing in the selected business'
      USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.meeting_transcripts(
    meeting_id, full_text, language, duration_seconds, word_count, processing_status
  )
  VALUES (
    p_meeting_id,
    p_full_text,
    p_language,
    p_duration_seconds,
    array_length(regexp_split_to_array(p_full_text, '\\s+'), 1),
    'completed'
  )
  RETURNING id INTO v_transcript_id;

  IF p_segments IS NOT NULL THEN
    FOR v_segment IN SELECT * FROM jsonb_array_elements(p_segments)
    LOOP
      INSERT INTO public.transcript_segments(
        transcript_id, segment_index, start_time_ms, end_time_ms,
        text, speaker, confidence
      )
      VALUES (
        v_transcript_id,
        v_segment_index,
        COALESCE((v_segment->>'start_time_ms')::bigint, 0),
        COALESCE((v_segment->>'end_time_ms')::bigint, 0),
        v_segment->>'text',
        NULLIF(v_segment->>'speaker', ''),
        NULLIF((v_segment->>'confidence')::real, NULL)
      );
      v_segment_index := v_segment_index + 1;
    END LOOP;
  END IF;

  IF p_summary IS NOT NULL AND p_summary <> '' THEN
    INSERT INTO public.meeting_summaries(
      meeting_id, transcript_id, summary, key_points, processing_status
    )
    VALUES (
      p_meeting_id, v_transcript_id, p_summary, p_key_points, 'completed'
    )
    RETURNING id INTO v_summary_id;
  END IF;

  UPDATE public.meetings
     SET transcript_status = 'completed',
         transcript = p_full_text,
         summary = NULLIF(p_summary, '')
   WHERE id = p_meeting_id
     AND business_id = p_business_id
     AND transcript_status = 'processing';
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Meeting transcript completion lost its processing claim'
      USING ERRCODE = '40001';
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      p_business_id,
      'meeting_transcribed',
      p_meeting_id,
      jsonb_build_object('transcript_id', v_transcript_id, 'segments', v_segment_index)
    );
  EXCEPTION WHEN OTHERS THEN
    NULL;
  END;

  RETURN jsonb_build_object(
    'transcript_id', v_transcript_id,
    'summary_id', v_summary_id
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.save_transcript(uuid, uuid, text, text, integer, jsonb, text, text[]) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.save_transcript(uuid, uuid, text, text, integer, jsonb, text, text[]) TO authenticated;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.save_transcript(uuid,uuid,text,text,integer,jsonb,text,text[])'::regprocedure
  ) INTO v_definition;

  IF position('auth.uid()' IN v_definition) = 0
     OR position('p_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'save_transcript explicit-business authorization contract is incomplete';
  END IF;

  IF to_regprocedure('public.save_transcript(uuid,text,text,integer,jsonb,text,text[])') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy implicit-business save_transcript overload still exists';
  END IF;
END
$verify$;
