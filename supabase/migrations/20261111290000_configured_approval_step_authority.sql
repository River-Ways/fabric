-- Enforce the configured approver for the exact approval step.
-- General authority is necessary but is not sufficient: an actor must also
-- match the role or specific user configured for the current level.
CREATE OR REPLACE FUNCTION public.decide_approval_request(
  p_approval_id UUID,
  p_decision TEXT,
  p_comment TEXT DEFAULT NULL
)
RETURNS TABLE (
  decision_status TEXT,
  current_level INTEGER,
  total_levels INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, pg_temp
AS $$
DECLARE
  v_actor RECORD;
  v_approval public.approvals%ROWTYPE;
  v_next_status TEXT;
  v_next_level INTEGER;
  v_rule_approvers JSONB;
  v_required_approver JSONB;
  v_rule_found BOOLEAN := FALSE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required';
  END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Decision must be approve or reject';
  END IF;
  IF p_decision = 'reject'
     AND length(BTRIM(COALESCE(p_comment, ''))) NOT BETWEEN 8 AND 1000 THEN
    RAISE EXCEPTION 'A rejection reason must contain 8 to 1000 characters';
  END IF;

  SELECT a.* INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Approval request not found'; END IF;

  SELECT s.* INTO v_actor
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_approval.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'You are not a member of this approval business';
  END IF;
  IF v_approval.requester_id = v_actor.id THEN
    RAISE EXCEPTION 'You cannot approve or reject your own request' USING ERRCODE = '42501';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.approval_actions prior_action
    WHERE prior_action.approval_id = v_approval.id
      AND prior_action.approver_id = v_actor.id
      AND prior_action.action IN ('approve', 'reject')
  ) THEN
    RAISE EXCEPTION 'You have already acted on this approval request' USING ERRCODE = '42501';
  END IF;
  IF v_approval.status <> 'pending' THEN
    RAISE EXCEPTION 'Approval request is no longer pending';
  END IF;

  -- Resolve the same active, amount-bounded rule used to construct the request.
  -- If a rule applies, its current level is an additional mandatory gate.
  SELECT rule.required_approvers
    INTO v_rule_approvers
  FROM public.approval_rules rule
  WHERE rule.business_id = v_approval.business_id
    AND rule.type = v_approval.entity_type
    AND rule.active = TRUE
    AND (rule.min_amount IS NULL OR COALESCE(v_approval.amount, 0) >= rule.min_amount)
    AND (rule.max_amount IS NULL OR COALESCE(v_approval.amount, 0) < rule.max_amount)
  ORDER BY rule.min_amount DESC NULLS LAST, rule.created_at DESC
  LIMIT 1;
  v_rule_found := FOUND;

  IF v_rule_found AND jsonb_typeof(COALESCE(v_rule_approvers, 'null'::jsonb)) <> 'array' THEN
    RAISE EXCEPTION 'Approval rule approvers must be a JSON array'
      USING ERRCODE = '22023';
  END IF;

  IF v_rule_found THEN
    SELECT configured.approver
      INTO v_required_approver
    FROM jsonb_array_elements(COALESCE(v_rule_approvers, '[]'::jsonb))
      WITH ORDINALITY AS configured(approver, ordinal)
    WHERE CASE
      WHEN COALESCE(configured.approver->>'level', '') ~ '^[1-9][0-9]*$'
        THEN (configured.approver->>'level')::INTEGER
      ELSE configured.ordinal::INTEGER
    END = GREATEST(COALESCE(v_approval.current_step, 1), 1)
    LIMIT 1;

    IF v_required_approver IS NULL
       OR (
         NULLIF(v_required_approver->>'user_id', '') IS NULL
         AND NULLIF(v_required_approver->>'role', '') IS NULL
       ) THEN
      RAISE EXCEPTION 'Approval blocked: step % has no configured approver identity',
        GREATEST(COALESCE(v_approval.current_step, 1), 1)
        USING ERRCODE = '42501';
    END IF;
    IF NULLIF(v_required_approver->>'user_id', '') IS NOT NULL
       AND v_required_approver->>'user_id' <> auth.uid()::TEXT THEN
      RAISE EXCEPTION 'Approval blocked: this step is assigned to a different user'
        USING ERRCODE = '42501';
    END IF;
    IF NULLIF(v_required_approver->>'role', '') IS NOT NULL
       AND (v_required_approver->>'role') IS DISTINCT FROM v_actor.role THEN
      RAISE EXCEPTION 'Approval blocked: this step requires the % role',
        v_required_approver->>'role'
        USING ERRCODE = '42501';
    END IF;
  END IF;

  -- Preserve the existing authority graph and separation-of-duties controls.
  PERFORM 1
  FROM public.enforce_approval(
    v_approval.business_id,
    v_actor.id,
    v_approval.entity_type,
    v_approval.entity_id,
    COALESCE(v_approval.amount, 0),
    TRUE
  );

  IF v_approval.entity_type NOT IN ('timesheet', 'expense', 'leave', 'purchase_order', 'general') THEN
    RAISE EXCEPTION 'This approval type must be completed in its dedicated Finance workflow';
  END IF;

  IF p_decision = 'approve' THEN
    v_next_level := LEAST(COALESCE(v_approval.current_step, 1) + 1, GREATEST(COALESCE(v_approval.total_steps, 1), 1));
    v_next_status := CASE
      WHEN COALESCE(v_approval.current_step, 1) >= GREATEST(COALESCE(v_approval.total_steps, 1), 1)
      THEN 'approved' ELSE 'pending' END;
  ELSE
    v_next_level := COALESCE(v_approval.current_step, 1);
    v_next_status := 'rejected';
  END IF;

  INSERT INTO public.approval_actions (approval_id, step, approver_id, action, comment)
  VALUES (v_approval.id, COALESCE(v_approval.current_step, 1), v_actor.id,
          p_decision, NULLIF(BTRIM(COALESCE(p_comment, '')), ''));

  UPDATE public.approvals
  SET status = v_next_status, current_step = v_next_level, updated_at = NOW()
  WHERE id = v_approval.id;

  IF v_next_status IN ('approved', 'rejected') THEN
    IF v_approval.entity_type = 'timesheet' THEN
      UPDATE public.timesheets
      SET status = CASE WHEN v_next_status = 'approved' THEN 'approved' ELSE 'reopened' END,
          approved_by = v_actor.id,
          approved_at = CASE WHEN v_next_status = 'approved' THEN NOW() ELSE approved_at END,
          rejection_reason = CASE WHEN v_next_status = 'rejected' THEN NULLIF(BTRIM(COALESCE(p_comment, '')), '') ELSE NULL END,
          updated_at = NOW()
      WHERE id = v_approval.entity_id
        AND business_id = v_approval.business_id
        AND approval_id = v_approval.id
        AND status = 'submitted';
      IF NOT FOUND THEN
        RAISE EXCEPTION 'Linked timesheet is not submitted or does not match this approval';
      END IF;
    ELSIF v_approval.entity_type = 'expense' THEN
      PERFORM public.decide_expense_claim(v_approval.entity_id, p_decision,
        NULLIF(BTRIM(COALESCE(p_comment, '')), ''));
    ELSIF v_approval.entity_type = 'leave' THEN
      PERFORM public.decide_leave_request(v_approval.entity_id, p_decision,
        NULLIF(BTRIM(COALESCE(p_comment, '')), ''));
    ELSIF v_approval.entity_type = 'purchase_order' THEN
      PERFORM public.transition_purchase_order(v_approval.entity_id,
        CASE WHEN v_next_status = 'approved' THEN 'sent' ELSE 'cancelled' END);
    ELSIF v_approval.entity_type = 'general' THEN
      NULL;
    END IF;
  END IF;

  RETURN QUERY SELECT v_next_status, v_next_level,
    GREATEST(COALESCE(v_approval.total_steps, 1), 1);
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) TO authenticated;
