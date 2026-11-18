-- Ads Gate follow-up: inline tenant writers must reject roleless JWT claims.
--
-- The previous closure fixes is_business_member/has_business_role. These
-- three legacy SECURITY DEFINER writers still used a weaker "sub is present"
-- check, which let an explicitly set roleless claim set bypass membership.
-- Treat any explicit client-role or roleless claim set as a browser session
-- that must prove membership; only an unset claims setting or explicit
-- non-client role retains the trusted server-side path.
--
-- This migration sorts after the 66-z shared-predicate closure.

-- Re-declare public.set_reporting_manager with fail-closed handling for roleless claims.
CREATE OR REPLACE FUNCTION public.set_reporting_manager(
  p_staff_id UUID,
  p_manager_id UUID,
  p_position_title TEXT,
  p_department TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_level INTEGER;
  v_business_id UUID;
BEGIN
  SELECT s.business_id INTO v_business_id
  FROM public.staff s
  WHERE s.id = p_staff_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Unknown staff member.';
  END IF;

  -- Browser sessions carry a `sub` claim and must be owner/admin here.
  IF current_setting('request.jwt.claims', true) IS NOT NULL
     AND COALESCE((NULLIF(current_setting('request.jwt.claims', true), '')::jsonb->>'role'), '')
         IN ('', 'anon', 'authenticated') THEN
    PERFORM 1
    FROM public.get_current_staff() gcs
    WHERE gcs.business_id = v_business_id
      AND gcs.role IN ('owner', 'admin');
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Reporting structure changes require owner/admin in this business.';
    END IF;
  END IF;

  -- A reporting line may never cross a tenant boundary.
  IF p_manager_id IS NOT NULL THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.id = p_manager_id AND s.business_id = v_business_id
    ) THEN
      RAISE EXCEPTION 'Manager must belong to the same business.';
    END IF;
  END IF;

  IF p_manager_id IS NULL THEN
    v_level := 0; -- Top level
  ELSE
    SELECT COALESCE(MAX(level), 0) + 1 INTO v_level
    FROM public.reporting_structure
    WHERE staff_id = p_manager_id;
  END IF;

  INSERT INTO public.reporting_structure (business_id, staff_id, manager_id, position_title, department, level)
  VALUES (v_business_id, p_staff_id, p_manager_id, p_position_title, p_department, v_level)
  ON CONFLICT (business_id, staff_id) DO UPDATE SET
    manager_id = p_manager_id,
    position_title = p_position_title,
    department = p_department,
    level = v_level,
    updated_at = NOW();
END;
$fn$;

-- Re-declare public.create_portal_session with fail-closed handling for roleless claims.
CREATE OR REPLACE FUNCTION public.create_portal_session(p_invitation_id UUID)
RETURNS TEXT
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_token TEXT;
  v_business_id UUID;
  v_status TEXT;
BEGIN
  SELECT business_id, status INTO v_business_id, v_status
  FROM public.portal_invitations
  WHERE id = p_invitation_id;

  IF v_business_id IS NULL THEN
    RAISE EXCEPTION 'Invitation not found' USING ERRCODE = 'P0002';
  END IF;

  -- Browser sessions must be a member of the invitation's business.
  IF current_setting('request.jwt.claims', true) IS NOT NULL
     AND COALESCE((NULLIF(current_setting('request.jwt.claims', true), '')::jsonb->>'role'), '')
         IN ('', 'anon', 'authenticated') THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_status IS DISTINCT FROM 'pending' AND v_status IS DISTINCT FROM 'accepted' THEN
    RAISE EXCEPTION 'Invitation is not active' USING ERRCODE = '22023';
  END IF;

  v_token := encode(gen_random_bytes(32), 'hex');

  INSERT INTO public.portal_sessions (invitation_id, token)
  VALUES (p_invitation_id, v_token);

  RETURN v_token;
END;
$fn$;

-- Re-declare public.save_meeting_decisions with fail-closed handling for roleless claims.
CREATE OR REPLACE FUNCTION public.save_meeting_decisions(
  p_meeting_id UUID,
  p_decisions JSONB DEFAULT NULL,
  p_actions JSONB DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $fn$
DECLARE
  v_business_id UUID;
  v_dec_count INT := 0;
  v_act_count INT := 0;
  v_dec JSONB;
  v_act JSONB;
BEGIN
  SELECT business_id INTO v_business_id FROM public.meetings WHERE id = p_meeting_id;
  IF v_business_id IS NULL THEN
    RETURN jsonb_build_object('error', 'Meeting not found');
  END IF;

  -- Server-side sessions (no JWT: the service role, triggers, cron) are
  -- authorized by design; a browser session must be a member of the meeting's
  -- business.
  IF current_setting('request.jwt.claims', true) IS NOT NULL
     AND COALESCE((NULLIF(current_setting('request.jwt.claims', true), '')::jsonb->>'role'), '')
         IN ('', 'anon', 'authenticated') THEN
    PERFORM 1 FROM public.get_current_staff() gcs WHERE gcs.business_id = v_business_id;
    IF NOT FOUND THEN
      RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Decisions
  IF p_decisions IS NOT NULL THEN
    FOR v_dec IN SELECT * FROM jsonb_array_elements(p_decisions) LOOP
      INSERT INTO public.meeting_decisions (business_id, meeting_id, decision_text, rationale, timestamp_ms, status)
      VALUES (v_business_id, p_meeting_id,
        v_dec->>'text', v_dec->>'rationale',
        NULLIF((v_dec->>'timestamp_ms')::bigint, NULL),
        COALESCE(v_dec->>'status', 'decided'));
      v_dec_count := v_dec_count + 1;
    END LOOP;
  END IF;

  -- Actions
  IF p_actions IS NOT NULL THEN
    FOR v_act IN SELECT * FROM jsonb_array_elements(p_actions) LOOP
      INSERT INTO public.meeting_actions (business_id, meeting_id, action_text, assignee_id, due_date, priority, status, timestamp_ms)
      VALUES (v_business_id, p_meeting_id,
        v_act->>'text',
        NULLIF(v_act->>'assignee_id', '')::uuid,
        NULLIF(v_act->>'due_date', '')::date,
        COALESCE(v_act->>'priority', 'medium'),
        COALESCE(v_act->>'status', 'open'),
        NULLIF(v_act->>'timestamp_ms', '')::bigint);
      v_act_count := v_act_count + 1;
    END LOOP;
  END IF;

  RETURN jsonb_build_object(
    'decisions_saved', v_dec_count,
    'actions_saved', v_act_count
  );
END;
$fn$;
