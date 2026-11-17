-- Enforce the same risk-tier authority for rejecting Sarah actions as approving them.
-- Previously any active member of the business could reject another member's
-- pending action, even where approval required manager/owner authority.

CREATE OR REPLACE FUNCTION reject_sarah_action(p_run_id UUID, p_reason TEXT DEFAULT NULL)
RETURNS TABLE(run_id UUID, status TEXT, approver_id UUID) AS $$
DECLARE
  v_run sarah_action_runs%ROWTYPE;
  v_approver_id UUID;
  v_role TEXT;
  v_updated INTEGER;
BEGIN
  SELECT * INTO v_run
  FROM sarah_action_runs
  WHERE id = p_run_id
  FOR UPDATE;

  IF v_run.id IS NULL THEN
    RAISE EXCEPTION 'Sarah action run not found';
  END IF;

  SELECT id, role
  INTO v_approver_id, v_role
  FROM staff
  WHERE business_id = v_run.business_id
    AND user_id = auth.uid()
    AND is_active = TRUE
  LIMIT 1;

  IF v_approver_id IS NULL THEN
    RAISE EXCEPTION 'Active business membership required';
  END IF;
  IF v_approver_id = v_run.requester_id THEN
    RAISE EXCEPTION 'Requester cannot reject their own Sarah action';
  END IF;
  IF v_run.status <> 'awaiting_approval' THEN
    RAISE EXCEPTION 'Sarah action is not awaiting approval';
  END IF;
  IF v_run.expires_at IS NOT NULL AND v_run.expires_at <= NOW() THEN
    RAISE EXCEPTION 'Sarah action approval expired';
  END IF;

  -- Match approve_sarah_action(): high/critical require owner/admin;
  -- medium requires owner/admin/manager; low remains available to any
  -- eligible non-requester business member.
  IF v_run.risk IN ('high', 'critical')
     AND COALESCE(lower(v_role), '') NOT IN ('owner', 'admin') THEN
    RAISE EXCEPTION 'High-impact Sarah actions require an owner or admin';
  END IF;
  IF v_run.risk = 'medium'
     AND COALESCE(lower(v_role), '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Sarah action requires manager-level rejection authority';
  END IF;

  UPDATE sarah_action_approvals
  SET status = 'rejected',
      approver_id = v_approver_id,
      reason = NULLIF(trim(COALESCE(p_reason, '')), ''),
      decided_at = NOW()
  WHERE run_id = v_run.id
    AND business_id = v_run.business_id
    AND status = 'pending';
  GET DIAGNOSTICS v_updated = ROW_COUNT;
  IF v_updated <> 1 THEN
    RAISE EXCEPTION 'Sarah action approval record is not pending';
  END IF;

  UPDATE sarah_action_runs
  SET status = 'rejected',
      error = NULLIF(trim(COALESCE(p_reason, '')), ''),
      updated_at = NOW()
  WHERE id = v_run.id
    AND status = 'awaiting_approval';

  RETURN QUERY SELECT v_run.id, 'rejected'::TEXT, v_approver_id;
END;
$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp;

REVOKE ALL ON FUNCTION reject_sarah_action(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION reject_sarah_action(UUID, TEXT) TO authenticated;
