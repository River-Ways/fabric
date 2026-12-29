-- Atomic approval decision boundary.
-- The UI previously wrote approval_actions and approvals in separate requests.
-- A failure between requests could leave an orphan action or a status without
-- its audit row. approval_requests is a read view; mutate canonical approvals.
CREATE OR REPLACE FUNCTION public.decide_approval(
  p_approval_id UUID,
  p_action TEXT,
  p_comment TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_approval public.approvals%ROWTYPE;
  v_actor_id UUID;
  v_next_step INTEGER;
  v_next_status TEXT;
  v_actor_count BIGINT;
  v_authority RECORD;
  v_sod RECORD;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Unsupported approval decision' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_approval
  FROM public.approvals
  WHERE id = p_approval_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_approval.business_id;
  IF v_actor_count = 0 THEN
    RAISE EXCEPTION 'Active membership in the approval business is required'
      USING ERRCODE = '42501';
  ELSIF v_actor_count > 1 THEN
    RAISE EXCEPTION 'Ambiguous active staff identity in the approval business'
      USING ERRCODE = '42501';
  END IF;
  SELECT cs.id INTO v_actor_id
  FROM public.get_current_staff() cs
  WHERE cs.business_id = v_approval.business_id;
  IF NOT public.can_act_on_approval(p_approval_id, v_actor_id) THEN
    RAISE EXCEPTION 'You cannot act on this approval' USING ERRCODE = '42501';
  END IF;
  IF v_approval.status <> 'pending' THEN
    RAISE EXCEPTION 'Approval is no longer pending' USING ERRCODE = '55000';
  END IF;

  -- Approval uses the established gate. Final approval is checked again by
  -- the existing BEFORE UPDATE trigger after the action row is inserted.
  IF p_action = 'approve' AND v_approval.current_step < v_approval.total_steps THEN
    PERFORM * FROM public.enforce_approval(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      v_approval.entity_id,
      COALESCE(v_approval.amount, 0),
      TRUE
    );
  ELSIF p_action = 'reject' THEN
    -- A rejection still requires approval authority, but separation-of-duties
    -- rules must evaluate the actual 'reject' action, not silently treat it
    -- as 'approve'. This keeps the authority model and action policy distinct.
    SELECT * INTO v_authority
    FROM public.can_approve(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      COALESCE(v_approval.amount, 0)
    );
    IF COALESCE(v_authority.can, FALSE) IS NOT TRUE THEN
      RAISE EXCEPTION 'Rejection blocked: %',
        COALESCE(v_authority.reason, 'Insufficient approval authority')
        USING ERRCODE = '42501';
    END IF;

    SELECT * INTO v_sod
    FROM public.check_separation_of_duties(
      v_approval.business_id,
      v_actor_id,
      v_approval.entity_type,
      v_approval.entity_id,
      'reject'
    );
    IF COALESCE(v_sod.allowed, FALSE) IS NOT TRUE THEN
      RAISE EXCEPTION 'Rejection blocked: %',
        COALESCE(v_sod.violated_rule, 'Separation of duties violation')
        USING ERRCODE = '42501';
    END IF;
  END IF;

  INSERT INTO public.approval_actions (
    approval_id, step, approver_id, action, comment
  ) VALUES (
    v_approval.id,
    COALESCE(v_approval.current_step, 1),
    v_actor_id,
    p_action,
    NULLIF(BTRIM(COALESCE(p_comment, '')), '')
  );

  v_next_step := COALESCE(v_approval.current_step, 1)
    + CASE WHEN p_action = 'approve' THEN 1 ELSE 0 END;
  IF p_action = 'reject' THEN
    v_next_status := 'rejected';
  ELSIF v_approval.current_step >= COALESCE(v_approval.total_steps, 1) THEN
    v_next_status := 'approved';
  ELSE
    v_next_status := 'pending';
  END IF;

  UPDATE public.approvals
  SET status = v_next_status,
      current_step = v_next_step,
      updated_at = NOW()
  WHERE id = v_approval.id;

  RETURN jsonb_build_object(
    'approval_id', v_approval.id,
    'status', v_next_status,
    'current_step', v_next_step,
    'total_steps', COALESCE(v_approval.total_steps, 1)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) TO authenticated;

COMMENT ON FUNCTION public.decide_approval(UUID, TEXT, TEXT) IS
  'Atomically records an approval action and updates the canonical approvals row. Resolves actor from auth.uid(), locks the approval, checks business membership and existing approval enforcement, and rolls back both writes on any failure.';
