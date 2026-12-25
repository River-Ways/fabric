-- Move Sarah action-run creation, claiming and completion behind the
-- authenticated Edge Function's service-role boundary. Browser JWTs may still
-- approve/reject a run through the business-scoped approval RPCs, but cannot
-- forge execution state or mark an action verified directly.

DROP FUNCTION IF EXISTS public.create_sarah_action_run(UUID, TEXT, TEXT, TEXT, JSONB, TEXT, BOOLEAN);
DROP FUNCTION IF EXISTS public.claim_sarah_action(UUID, JSONB);
DROP FUNCTION IF EXISTS public.complete_sarah_action(UUID, TEXT, JSONB, TEXT);

CREATE OR REPLACE FUNCTION public.create_sarah_action_run(
  p_business_id UUID,
  p_requester_user_id UUID,
  p_question TEXT,
  p_node_id TEXT,
  p_action_type TEXT,
  p_action_payload JSONB,
  p_risk TEXT,
  p_approval_required BOOLEAN
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_staff_id UUID;
  v_run_id UUID;
  v_status TEXT := CASE WHEN p_approval_required THEN 'awaiting_approval' ELSE 'requested' END;
  v_expires TIMESTAMPTZ := CASE WHEN p_approval_required THEN NOW() + INTERVAL '30 minutes' ELSE NULL END;
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'Sarah action lifecycle requires the service role' USING ERRCODE = '42501';
  END IF;
  IF p_action_type IS NULL OR p_action_type NOT IN ('create_task', 'send_notification', 'update_deal') THEN
    RAISE EXCEPTION 'Unsupported Sarah action type';
  END IF;
  IF p_risk IS NULL OR p_risk NOT IN ('low', 'medium', 'high', 'critical') THEN
    RAISE EXCEPTION 'Invalid Sarah action risk';
  END IF;
  IF p_approval_required IS NULL THEN RAISE EXCEPTION 'Approval policy is required'; END IF;
  IF p_action_type = 'update_deal' AND NOT p_approval_required THEN
    RAISE EXCEPTION 'Deal changes require authorized approval';
  END IF;
  IF p_risk IN ('high', 'critical') AND NOT p_approval_required THEN
    RAISE EXCEPTION 'High-impact Sarah actions require authorized approval';
  END IF;
  IF p_question IS NULL OR length(trim(p_question)) = 0 OR length(p_question) > 2000 THEN
    RAISE EXCEPTION 'Invalid Sarah action question';
  END IF;
  IF p_node_id IS NULL OR length(trim(p_node_id)) = 0 OR length(p_node_id) > 100 THEN
    RAISE EXCEPTION 'Invalid Sarah action node';
  END IF;
  IF jsonb_typeof(COALESCE(p_action_payload, '{}'::JSONB)) <> 'object' THEN
    RAISE EXCEPTION 'Sarah action payload must be an object';
  END IF;

  SELECT id INTO v_staff_id
  FROM public.staff
  WHERE business_id = p_business_id
    AND user_id = p_requester_user_id
    AND is_active = TRUE
  LIMIT 1;
  IF v_staff_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.sarah_action_runs (
    business_id, requester_id, question, node_id, action_type,
    action_payload, risk, status, approval_required, expires_at
  ) VALUES (
    p_business_id, v_staff_id, trim(p_question), trim(p_node_id), p_action_type,
    COALESCE(p_action_payload, '{}'::JSONB), p_risk, v_status, p_approval_required, v_expires
  ) RETURNING id INTO v_run_id;

  IF p_approval_required THEN
    INSERT INTO public.sarah_action_approvals (run_id, business_id, requester_id, expires_at)
    VALUES (v_run_id, p_business_id, v_staff_id, v_expires);
  END IF;

  RETURN v_run_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_sarah_action(
  p_run_id UUID,
  p_actor_user_id UUID,
  p_action_payload JSONB
) RETURNS TABLE(run_id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_run public.sarah_action_runs%ROWTYPE;
  v_staff_id UUID;
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'Sarah action lifecycle requires the service role';
  END IF;
  IF jsonb_typeof(COALESCE(p_action_payload, '{}'::JSONB)) <> 'object' THEN
    RAISE EXCEPTION 'Sarah action payload must be an object';
  END IF;

  SELECT * INTO v_run FROM public.sarah_action_runs WHERE id = p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;

  SELECT id INTO v_staff_id
  FROM public.staff
  WHERE business_id = v_run.business_id
    AND user_id = p_actor_user_id
    AND is_active = TRUE
  LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN
    RAISE EXCEPTION 'Only the requesting user may execute this Sarah action' USING ERRCODE = '42501';
  END IF;
  IF v_run.expires_at IS NOT NULL AND v_run.expires_at <= NOW() THEN
    UPDATE public.sarah_action_runs SET status = 'expired', updated_at = NOW() WHERE id = v_run.id;
    RAISE EXCEPTION 'Sarah action expired';
  END IF;
  IF v_run.approval_required AND v_run.status <> 'approved' THEN
    RAISE EXCEPTION 'Sarah action has not been approved';
  END IF;
  IF NOT v_run.approval_required AND v_run.status NOT IN ('requested', 'approved') THEN
    RAISE EXCEPTION 'Sarah action is not executable';
  END IF;
  IF v_run.action_payload IS DISTINCT FROM COALESCE(p_action_payload, '{}'::JSONB) THEN
    RAISE EXCEPTION 'Sarah action payload does not match the approved request';
  END IF;

  UPDATE public.sarah_action_runs SET status = 'executing', updated_at = NOW() WHERE id = v_run.id;
  RETURN QUERY SELECT v_run.id, 'executing'::TEXT;
END;
$$;

CREATE OR REPLACE FUNCTION public.complete_sarah_action(
  p_run_id UUID,
  p_actor_user_id UUID,
  p_status TEXT,
  p_evidence JSONB DEFAULT '[]'::JSONB,
  p_error TEXT DEFAULT NULL
) RETURNS TABLE(run_id UUID, status TEXT)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_run public.sarah_action_runs%ROWTYPE;
  v_staff_id UUID;
BEGIN
  IF COALESCE(auth.role(), '') <> 'service_role' THEN
    RAISE EXCEPTION 'Sarah action lifecycle requires the service role';
  END IF;
  IF p_status IS NULL OR p_status NOT IN ('verified', 'failed') THEN
    RAISE EXCEPTION 'Invalid Sarah completion status';
  END IF;
  IF jsonb_typeof(COALESCE(p_evidence, '[]'::JSONB)) <> 'array' THEN
    RAISE EXCEPTION 'Sarah completion evidence must be an array';
  END IF;
  IF jsonb_array_length(COALESCE(p_evidence, '[]'::JSONB)) > 50 THEN
    RAISE EXCEPTION 'Sarah completion evidence exceeds the allowed limit';
  END IF;
  IF p_error IS NOT NULL AND length(p_error) > 1000 THEN
    RAISE EXCEPTION 'Sarah completion error is too long';
  END IF;

  SELECT * INTO v_run FROM public.sarah_action_runs WHERE id = p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;

  SELECT id INTO v_staff_id
  FROM public.staff
  WHERE business_id = v_run.business_id
    AND user_id = p_actor_user_id
    AND is_active = TRUE
  LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN
    RAISE EXCEPTION 'Only the requesting user may complete this Sarah action' USING ERRCODE = '42501';
  END IF;
  IF v_run.status <> 'executing' THEN
    RAISE EXCEPTION 'Sarah action is not executing';
  END IF;

  UPDATE public.sarah_action_runs
  SET status = p_status,
      evidence = COALESCE(p_evidence, '[]'::JSONB),
      error = NULLIF(trim(COALESCE(p_error, '')), ''),
      updated_at = NOW()
  WHERE id = v_run.id;

  RETURN QUERY SELECT v_run.id, p_status;
END;
$$;

REVOKE ALL ON FUNCTION public.create_sarah_action_run(UUID, UUID, TEXT, TEXT, TEXT, JSONB, TEXT, BOOLEAN) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.create_sarah_action_run(UUID, UUID, TEXT, TEXT, TEXT, JSONB, TEXT, BOOLEAN) TO service_role;
REVOKE ALL ON FUNCTION public.claim_sarah_action(UUID, UUID, JSONB) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.claim_sarah_action(UUID, UUID, JSONB) TO service_role;
REVOKE ALL ON FUNCTION public.complete_sarah_action(UUID, UUID, TEXT, JSONB, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.complete_sarah_action(UUID, UUID, TEXT, JSONB, TEXT) TO service_role;

COMMENT ON FUNCTION public.create_sarah_action_run(UUID, UUID, TEXT, TEXT, TEXT, JSONB, TEXT, BOOLEAN) IS 'Service-role-only Sarah action creation; caller identity is verified by the Edge Function and membership is rechecked in the database.';
COMMENT ON FUNCTION public.claim_sarah_action(UUID, UUID, JSONB) IS 'Service-role-only Sarah action claim; verifies requester identity, approval state and exact action payload.';
COMMENT ON FUNCTION public.complete_sarah_action(UUID, UUID, TEXT, JSONB, TEXT) IS 'Service-role-only Sarah action completion; prevents clients from forging verified execution evidence.';
