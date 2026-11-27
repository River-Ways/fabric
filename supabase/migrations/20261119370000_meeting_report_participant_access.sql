-- Meeting reports contain transcript-derived summaries and meeting details.
-- Restrict report generation and retrieval to the host or a listed participant.
CREATE OR REPLACE FUNCTION public.get_meeting_reports(p_meeting_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff_id UUID;
  v_reports JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RETURN '[]'::JSONB;
  END IF;
  IF NOT public.can_access_meeting_material(p_meeting_id) THEN
    RAISE EXCEPTION 'Meeting visibility does not permit report access' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff_id IS NULL OR (
    v_staff_id IS DISTINCT FROM v_host_staff_id
    AND NOT EXISTS (
      SELECT 1 FROM public.meeting_participants mp
      WHERE mp.meeting_id = p_meeting_id
        AND mp.staff_id = v_staff_id
        AND mp.status IN ('invited','joined','left','disconnected')
    )
  ) THEN
    RAISE EXCEPTION 'Only the meeting host or a listed participant can read meeting reports'
      USING ERRCODE = '42501';
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'id', r.id,
        'meeting_id', r.meeting_id,
        'report_data', r.report_data,
        'sent_to', r.sent_to,
        'sent_at', r.sent_at,
        'created_at', r.created_at
      ) ORDER BY r.created_at DESC
    ),
    '[]'::JSONB
  )
  INTO v_reports
  FROM public.meeting_reports r
  WHERE r.meeting_id = p_meeting_id
    AND r.business_id = v_business_id;

  RETURN v_reports;
END;
$function$;

CREATE OR REPLACE FUNCTION public.generate_meeting_report(
  p_meeting_id UUID,
  p_send_notifications BOOLEAN DEFAULT TRUE
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, extensions, pg_temp
AS $function$
DECLARE
  v_business_id UUID;
  v_host_staff_id UUID;
  v_staff RECORD;
  v_summary TEXT;
  v_report_id UUID;
  v_report_data JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT m.business_id, m.staff_id
    INTO v_business_id, v_host_staff_id
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('error','Meeting not found');
  END IF;
  IF NOT public.can_access_meeting_material(p_meeting_id) THEN
    RAISE EXCEPTION 'Meeting visibility does not permit report generation' USING ERRCODE = '42501';
  END IF;

  SELECT s.* INTO v_staff
  FROM public.get_current_staff() s
  WHERE s.business_id = v_business_id
  LIMIT 1;

  IF v_staff.id IS NULL OR (
    v_staff.id IS DISTINCT FROM v_host_staff_id
    AND NOT EXISTS (
      SELECT 1 FROM public.meeting_participants mp
      WHERE mp.meeting_id = p_meeting_id
        AND mp.staff_id = v_staff.id
        AND mp.status IN ('invited','joined','left','disconnected')
    )
  ) THEN
    RAISE EXCEPTION 'Only the meeting host or a listed participant can generate meeting reports'
      USING ERRCODE = '42501';
  END IF;

  SELECT ms.summary INTO v_summary
  FROM public.meeting_summaries ms
  WHERE ms.meeting_id = p_meeting_id
  ORDER BY ms.created_at DESC
  LIMIT 1;

  SELECT jsonb_build_object(
    'meeting', jsonb_build_object(
      'id', m.id,
      'title', m.title,
      'date', m.date,
      'start_time', m.start_time,
      'end_time', m.end_time,
      'location', m.location,
      'meeting_link', m.meeting_link
    ),
    'summary', COALESCE(v_summary,''),
    'generated_at', NOW(),
    'generated_by', v_staff.id
  )
  INTO v_report_data
  FROM public.meetings m
  WHERE m.id = p_meeting_id;

  INSERT INTO public.meeting_reports (
    meeting_id, business_id, generated_by, report_data
  )
  VALUES (p_meeting_id, v_business_id, v_staff.id, v_report_data)
  RETURNING id INTO v_report_id;

  RETURN jsonb_build_object(
    'report_id', v_report_id,
    'report_data', v_report_data,
    'notified', 0
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_meeting_reports(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_meeting_reports(UUID) TO authenticated;
REVOKE ALL ON FUNCTION public.generate_meeting_report(UUID,BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.generate_meeting_report(UUID,BOOLEAN) TO authenticated;

-- Reports are accessed through the two guarded RPCs, not table-wide reads.
REVOKE ALL ON TABLE public.meeting_reports FROM PUBLIC, anon, authenticated;

DO $verify$
DECLARE
  v_get TEXT;
  v_generate TEXT;
BEGIN
  SELECT pg_get_functiondef('public.get_meeting_reports(uuid)'::regprocedure) INTO v_get;
  SELECT pg_get_functiondef('public.generate_meeting_report(uuid,boolean)'::regprocedure) INTO v_generate;
  IF position('ONLY THE MEETING HOST OR A LISTED PARTICIPANT' IN upper(v_get)) = 0
     OR position('ONLY THE MEETING HOST OR A LISTED PARTICIPANT' IN upper(v_generate)) = 0
     OR position('V_STAFF.ID IS DISTINCT FROM V_HOST_STAFF_ID' IN upper(v_get)) = 0
     OR position('V_STAFF.ID IS DISTINCT FROM V_HOST_STAFF_ID' IN upper(v_generate)) = 0 THEN
    RAISE EXCEPTION 'Meeting report RPCs are not participant scoped';
  END IF;
  IF has_table_privilege('authenticated','public.meeting_reports','SELECT')
     OR has_table_privilege('authenticated','public.meeting_reports','INSERT')
     OR has_table_privilege('authenticated','public.meeting_reports','UPDATE')
     OR has_table_privilege('authenticated','public.meeting_reports','DELETE') THEN
    RAISE EXCEPTION 'Browser roles retain direct meeting report table access';
  END IF;
END
$verify$;
