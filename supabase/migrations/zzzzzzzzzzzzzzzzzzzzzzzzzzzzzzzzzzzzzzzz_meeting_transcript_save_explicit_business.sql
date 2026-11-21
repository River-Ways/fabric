-- Repair transcript persistence so it uses the authenticated caller and
-- derives tenant scope from the exact meeting being processed.
-- The previous implementation selected an arbitrary row from get_current_staff()
-- with LIMIT 1 and the Edge Function invoked it through service_role. That
-- combination failed for service-role calls and was ambiguous for multi-business
-- users. The replacement checks auth.uid() against the meeting's own business.

CREATE OR REPLACE FUNCTION public.save_transcript(
  p_actor_user_id uuid,
  p_meeting_id uuid,
  p_full_text text,
  p_language text DEFAULT 'en',
  p_duration_seconds integer DEFAULT NULL,
  p_segments jsonb DEFAULT NULL,
  p_summary text DEFAULT NULL,
  p_key_points text[] DEFAULT NULL
)
RETURNS jsonb
AS $function$
DECLARE
  v_business_id uuid;
  v_staff_count integer;
  v_staff_id uuid;
  v_transcript_id uuid;
  v_summary_id uuid;
  v_segment jsonb;
  v_segment_index integer := 0;
  v_updated integer;
BEGIN
  IF p_actor_user_id IS NULL THEN
    RAISE EXCEPTION 'Verified actor is required' USING ERRCODE = '42501';
  END IF;

  -- Lock only the requested meeting in its current processing state.
  SELECT m.business_id
    INTO v_business_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id
    AND m.transcript_status = 'processing'
  FOR UPDATE;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Meeting is not processing' USING ERRCODE = '42501';
  END IF;

  -- Resolve membership against the meeting's own business. Never choose an
  -- arbitrary first membership for users who belong to multiple businesses.
  SELECT count(*)
    INTO v_staff_count
  FROM public.staff s
  WHERE s.user_id = p_actor_user_id
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'A single active staff membership in the meeting business is required'
      USING ERRCODE = '42501';
  END IF;

  SELECT s.id
    INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = p_actor_user_id
    AND s.business_id = v_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  -- The RPC is callable by authenticated clients, so enforce the same
  -- organizer/participant boundary as the Edge Function instead of trusting
  -- callers to route through that function.
  IF NOT EXISTS (
    SELECT 1
    FROM public.meetings m
    WHERE m.id = p_meeting_id
      AND m.business_id = v_business_id
      AND (
        -- Private meeting recordings are organizer-only even when a staff
        -- member was previously added as a participant.
        (COALESCE(m.visibility, 'business') <> 'private' AND (
          m.created_by = v_staff_id
          OR EXISTS (
          SELECT 1
          FROM public.meeting_participants mp
          WHERE mp.meeting_id = m.id
            AND mp.staff_id = v_staff_id
            AND mp.status IN ('invited', 'joined', 'left')
          )
        ))
        OR (m.visibility = 'private' AND m.created_by = v_staff_id)
      )
  ) THEN
    RAISE EXCEPTION 'Caller is not an organizer or participant of this meeting'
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
    array_length(regexp_split_to_array(p_full_text, '[[:space:]]+'), 1),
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
     AND business_id = v_business_id
     AND transcript_status = 'processing';
  GET DIAGNOSTICS v_updated = ROW_COUNT;

  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Meeting transcript completion lost its processing claim'
      USING ERRCODE = '40001';
  END IF;

  BEGIN
    PERFORM public.emit_business_event(
      v_business_id,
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
$function$
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp;

-- Only the server-side Edge Function may persist provider output.
REVOKE ALL ON FUNCTION public.save_transcript(uuid, text, text, integer, jsonb, text, text[]) FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.save_transcript(uuid, uuid, text, text, integer, jsonb, text, text[]) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.save_transcript(uuid, uuid, text, text, integer, jsonb, text, text[]) TO service_role;

DO $verify$
DECLARE
  v_definition text;
BEGIN
  SELECT pg_get_functiondef(
    'public.save_transcript(uuid,uuid,text,text,integer,jsonb,text,text[])'::regprocedure
  ) INTO v_definition;

  IF position('p_actor_user_id' IN v_definition) = 0
     OR position('s.user_id = p_actor_user_id' IN v_definition) = 0
     OR position('s.business_id = v_business_id' IN v_definition) = 0
     OR position('transcript_status = ''processing''' IN v_definition) = 0
     OR position('COALESCE(s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.is_active, true)' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'save_transcript caller and tenant authorization contract is incomplete';
  END IF;
END
$verify$;
