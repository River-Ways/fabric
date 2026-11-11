-- Approval decisions must be atomic: audit action + state transition + enforcement.
-- Additive only. This migration is not applied to any database by this change.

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

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval request not found';
  END IF;

  -- Resolve an active caller membership in the target business. A user may
  -- belong to multiple businesses; do not take an arbitrary staff row.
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

  -- Both approval and rejection are privileged decisions. Do not let an
  -- ordinary business member reject a request outside the configured chain.
  PERFORM 1
  FROM public.enforce_approval(
    v_approval.business_id,
    v_actor.id,
    v_approval.entity_type,
    v_approval.entity_id,
    COALESCE(v_approval.amount, 0),
    TRUE
  );

  IF p_decision = 'approve' THEN
    v_next_level := LEAST(COALESCE(v_approval.current_step, 1) + 1, GREATEST(COALESCE(v_approval.total_steps, 1), 1));
    v_next_status := CASE
      WHEN COALESCE(v_approval.current_step, 1) >= GREATEST(COALESCE(v_approval.total_steps, 1), 1)
      THEN 'approved'
      ELSE 'pending'
    END;
  ELSE
    v_next_level := COALESCE(v_approval.current_step, 1);
    v_next_status := 'rejected';
  END IF;

  INSERT INTO public.approval_actions (
    approval_id, step, approver_id, action, comment
  ) VALUES (
    v_approval.id,
    COALESCE(v_approval.current_step, 1),
    v_actor.id,
    p_decision,
    NULLIF(BTRIM(COALESCE(p_comment, '')), '')
  );

  UPDATE public.approvals
  SET status = v_next_status,
      current_step = v_next_level,
      updated_at = NOW()
  WHERE id = v_approval.id;

  -- Timesheet approval is a single atomic workflow across both records.
  -- Intermediate approval steps leave the timesheet submitted; final approval
  -- approves it, while rejection reopens it for correction and resubmission.
  IF v_approval.entity_type = 'timesheet'
     AND v_next_status IN ('approved', 'rejected') THEN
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
    ELSIF v_approval.entity_type = 'expense'
        AND v_next_status IN ('approved', 'rejected') THEN
    -- Keep the linked claim transition and both audit trails in this transaction.
    PERFORM public.decide_expense_claim(
      v_approval.entity_id,
      p_decision,
      NULLIF(BTRIM(COALESCE(p_comment, '')), '')
    );
  ELSIF v_approval.entity_type = 'leave'
        AND v_next_status IN ('approved', 'rejected') THEN
    -- The leave decision also updates balances and request history atomically.
    PERFORM public.decide_leave_request(
      v_approval.entity_id,
      p_decision,
      NULLIF(BTRIM(COALESCE(p_comment, '')), '')
    );
  ELSIF v_approval.entity_type = 'purchase_order'
        AND v_next_status IN ('approved', 'rejected') THEN
    -- Approval sends a validated draft PO; rejection cancels the draft.
    PERFORM public.transition_purchase_order(
      v_approval.entity_id,
      CASE WHEN v_next_status = 'approved' THEN 'sent' ELSE 'cancelled' END
    );
  ELSIF v_approval.entity_type IN ('invoice', 'payment') THEN
    RAISE EXCEPTION 'This approval type must be completed in its dedicated Finance workflow';
  ELSIF v_approval.entity_type NOT IN ('timesheet', 'expense', 'leave', 'purchase_order', 'general') THEN
    RAISE EXCEPTION 'Unsupported approval entity type: %', v_approval.entity_type;
  END IF;
  END IF;

  RETURN QUERY SELECT v_next_status, v_next_level, GREATEST(COALESCE(v_approval.total_steps, 1), 1);
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) TO authenticated;

-- The RPC is the only client decision path. Keep the audit log append-only
-- and prevent clients from changing approval state outside its transaction.
REVOKE UPDATE, DELETE ON public.approvals FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.approval_actions FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.approval_actions TO authenticated;
