-- Meeting creation must use the authenticated staff identity for both
-- ownership columns. p_created_by is retained for RPC signature compatibility,
-- but it cannot be used to impersonate another tenant member.
CREATE OR REPLACE FUNCTION public.create_meeting(
  p_business_id UUID,
  p_title TEXT,
  p_scheduled_start TIMESTAMPTZ DEFAULT NULL,
  p_scheduled_end TIMESTAMPTZ DEFAULT NULL,
  p_meeting_type TEXT DEFAULT 'internal',
  p_visibility TEXT DEFAULT 'business',
  p_description TEXT DEFAULT NULL,
  p_created_by UUID DEFAULT NULL
) RETURNS TABLE(meeting_id UUID, join_token TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_staff_id UUID;
  v_meeting_id UUID;
  v_token TEXT;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.get_current_staff() s
  WHERE s.business_id = p_business_id
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized to create meetings for this business'
      USING ERRCODE = '42501';
  END IF;

  IF p_created_by IS NOT NULL AND p_created_by <> v_staff_id THEN
    RAISE EXCEPTION 'Meeting creator must match the authenticated staff member'
      USING ERRCODE = '42501';
  END IF;

  IF p_title IS NULL OR length(btrim(p_title)) = 0 THEN
    RAISE EXCEPTION 'Meeting title is required' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.meetings (
    business_id, staff_id, created_by, title, description,
    meeting_type, scheduled_start, scheduled_end, visibility, status
  ) VALUES (
    p_business_id, v_staff_id, v_staff_id, btrim(p_title), p_description,
    p_meeting_type, p_scheduled_start, p_scheduled_end, p_visibility, 'scheduled'
  ) RETURNING id INTO v_meeting_id;

  v_token := encode(gen_random_bytes(24), 'hex');
  INSERT INTO public.meeting_participants (
    meeting_id, staff_id, user_id, role, status
  ) VALUES (
    v_meeting_id, v_staff_id, auth.uid(), 'host', 'invited'
  );

  PERFORM public.emit_business_event(
    p_business_id, v_staff_id, 'meeting_created',
    jsonb_build_object('meeting_id', v_meeting_id, 'title', p_title, 'meeting_type', p_meeting_type)
  );

  RETURN QUERY SELECT v_meeting_id, v_token;
END;
$$;

REVOKE ALL ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID) TO authenticated;

DO $verify$
DECLARE
  v_definer BOOLEAN;
  v_config TEXT[];
  v_definition TEXT;
BEGIN
  SELECT p.prosecdef, p.proconfig, pg_get_functiondef(p.oid)
    INTO v_definer, v_config, v_definition
  FROM pg_proc p
  WHERE p.oid = 'public.create_meeting(uuid,text,timestamp with time zone,timestamp with time zone,text,text,text,uuid)'::regprocedure;

  IF v_definer IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'create_meeting must remain SECURITY DEFINER';
  END IF;
  IF NOT ('search_path=pg_catalog, public, pg_temp' = ANY(COALESCE(v_config, ARRAY[]::text[]))) THEN
    RAISE EXCEPTION 'create_meeting search_path is not pinned';
  END IF;
  IF position('P_BUSINESS_ID, V_STAFF_ID, V_STAFF_ID' IN upper(v_definition)) = 0
     OR position('COALESCE(P_CREATED_BY' IN upper(v_definition)) > 0
     OR position('MEETING CREATOR MUST MATCH' IN upper(v_definition)) = 0 THEN
    RAISE EXCEPTION 'create_meeting does not enforce authenticated creator identity';
  END IF;
END
$verify$;

COMMENT ON FUNCTION public.create_meeting(UUID, TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT, TEXT, UUID) IS
  'Create a meeting for the authenticated business member. Creator identity is server-derived; a supplied legacy creator ID must match the caller.';
