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

  SELECT cs.* INTO v_actor
  FROM public.get_current_staff() cs
  WHERE COALESCE(cs.active, true) = true
  LIMIT 1;

  IF v_actor.id IS NULL OR v_actor.business_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required';
  END IF;

  SELECT a.* INTO v_approval
  FROM public.approvals a
  WHERE a.id = p_approval_id
    AND a.business_id = v_actor.business_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Approval request not found in your business';
  END IF;

  IF v_approval.status <> 'pending' THEN
    RAISE EXCEPTION 'Approval request is no longer pending';
  END IF;

  IF NOT public.can_act_on_approval(v_approval.id, v_actor.id) THEN
    RAISE EXCEPTION 'You are not authorized to act on this approval';
  END IF;

  IF p_decision = 'approve' THEN
    PERFORM 1
    FROM public.enforce_approval(
      v_approval.business_id,
      v_actor.id,
      v_approval.entity_type,
      v_approval.entity_id,
      COALESCE(v_approval.amount, 0),
      TRUE
    );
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

  RETURN QUERY SELECT v_next_status, v_next_level, GREATEST(COALESCE(v_approval.total_steps, 1), 1);
END;
$$;

REVOKE ALL ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_approval_request(UUID, TEXT, TEXT) TO authenticated;
