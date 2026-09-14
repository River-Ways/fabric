-- Sarah action intent + approval state machine.
-- This is deliberately separate from generic approvals: Sarah actions have
-- a server-verifiable request/approval/execution identity and cannot trust a
-- browser-supplied `approved` flag.

CREATE TABLE IF NOT EXISTS sarah_action_runs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  requester_id UUID NOT NULL REFERENCES staff(id),
  question TEXT NOT NULL,
  node_id TEXT NOT NULL,
  action_type TEXT NOT NULL CHECK (action_type IN ('create_task','send_notification','update_deal')),
  action_payload JSONB NOT NULL DEFAULT '{}'::JSONB,
  risk TEXT NOT NULL CHECK (risk IN ('low','medium','high','critical')),
  status TEXT NOT NULL DEFAULT 'requested' CHECK (status IN ('requested','awaiting_approval','approved','executing','verified','failed','rejected','expired')),
  approval_required BOOLEAN NOT NULL DEFAULT FALSE,
  approved_by UUID REFERENCES staff(id),
  approved_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ,
  evidence JSONB NOT NULL DEFAULT '[]'::JSONB,
  error TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_sarah_action_runs_business ON sarah_action_runs(business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_sarah_action_runs_status ON sarah_action_runs(status);

CREATE TABLE IF NOT EXISTS sarah_action_approvals (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  run_id UUID NOT NULL UNIQUE REFERENCES sarah_action_runs(id) ON DELETE CASCADE,
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  requester_id UUID NOT NULL REFERENCES staff(id),
  approver_id UUID REFERENCES staff(id),
  status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected','expired')),
  reason TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  decided_at TIMESTAMPTZ,
  expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '30 minutes')
);

CREATE INDEX IF NOT EXISTS idx_sarah_action_approvals_business ON sarah_action_approvals(business_id, status);

ALTER TABLE sarah_action_runs ENABLE ROW LEVEL SECURITY;
ALTER TABLE sarah_action_approvals ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS sarah_action_runs_read ON sarah_action_runs;
CREATE POLICY sarah_action_runs_read ON sarah_action_runs FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM staff s WHERE s.business_id = sarah_action_runs.business_id AND s.user_id = auth.uid() AND s.is_active = TRUE));

DROP POLICY IF EXISTS sarah_action_approvals_read ON sarah_action_approvals;
CREATE POLICY sarah_action_approvals_read ON sarah_action_approvals FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM staff s WHERE s.business_id = sarah_action_approvals.business_id AND s.user_id = auth.uid() AND s.is_active = TRUE));

CREATE OR REPLACE FUNCTION create_sarah_action_run(
  p_business_id UUID,
  p_question TEXT,
  p_node_id TEXT,
  p_action_type TEXT,
  p_action_payload JSONB,
  p_risk TEXT,
  p_approval_required BOOLEAN
) RETURNS UUID AS $$
DECLARE
  v_staff_id UUID;
  v_run_id UUID;
  v_requires_approval BOOLEAN := COALESCE(p_approval_required, FALSE)
    OR p_action_type = 'update_deal'
    OR p_risk IN ('high', 'critical');
  v_status TEXT := CASE WHEN v_requires_approval THEN 'awaiting_approval' ELSE 'requested' END;
  v_expires TIMESTAMPTZ := CASE WHEN v_requires_approval THEN NOW() + INTERVAL '30 minutes' ELSE NULL END;
BEGIN
  SELECT id INTO v_staff_id FROM staff
    WHERE business_id = p_business_id AND user_id = auth.uid() AND is_active = TRUE LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF;
  IF p_question IS NULL OR length(trim(p_question)) = 0 OR length(p_question) > 2000 THEN RAISE EXCEPTION 'Invalid Sarah action question'; END IF;

  INSERT INTO sarah_action_runs (
    business_id, requester_id, question, node_id, action_type,
    action_payload, risk, status, approval_required, expires_at
  ) VALUES (
    p_business_id, v_staff_id, trim(p_question), p_node_id, p_action_type,
    COALESCE(p_action_payload, '{}'::JSONB), p_risk, v_status, v_requires_approval, v_expires
  ) RETURNING id INTO v_run_id;

  IF v_requires_approval THEN
    INSERT INTO sarah_action_approvals (run_id, business_id, requester_id, expires_at)
    VALUES (v_run_id, p_business_id, v_staff_id, v_expires);
  END IF;

  RETURN v_run_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION approve_sarah_action(p_run_id UUID)
RETURNS TABLE(run_id UUID, status TEXT, approver_id UUID) AS $$
DECLARE
  v_run sarah_action_runs%ROWTYPE;
  v_approver_id UUID;
  v_role TEXT;
BEGIN
  SELECT * INTO v_run FROM sarah_action_runs WHERE id = p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;

  SELECT id, role INTO v_approver_id, v_role FROM staff
    WHERE business_id = v_run.business_id AND user_id = auth.uid() AND is_active = TRUE LIMIT 1;
  IF v_approver_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF;
  IF v_approver_id = v_run.requester_id THEN RAISE EXCEPTION 'Requester cannot approve their own Sarah action'; END IF;
  IF v_run.expires_at IS NOT NULL AND v_run.expires_at <= NOW() THEN
    UPDATE sarah_action_runs SET status = 'expired', updated_at = NOW() WHERE id = v_run.id;
    UPDATE sarah_action_approvals SET status = 'expired', decided_at = NOW() WHERE run_id = v_run.id;
    RAISE EXCEPTION 'Sarah action approval expired';
  END IF;
  IF v_run.status <> 'awaiting_approval' THEN RAISE EXCEPTION 'Sarah action is not awaiting approval'; END IF;
  IF v_run.risk IN ('high','critical') AND v_role NOT IN ('owner','admin') THEN RAISE EXCEPTION 'High-impact Sarah actions require an owner or admin'; END IF;
  IF v_run.risk = 'medium' AND v_role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Sarah action requires manager-level approval'; END IF;

  UPDATE sarah_action_approvals SET status = 'approved', approver_id = v_approver_id, decided_at = NOW() WHERE run_id = v_run.id;
  UPDATE sarah_action_runs SET status = 'approved', approved_by = v_approver_id, approved_at = NOW(), updated_at = NOW() WHERE id = v_run.id;
  RETURN QUERY SELECT v_run.id, 'approved'::TEXT, v_approver_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION reject_sarah_action(p_run_id UUID, p_reason TEXT DEFAULT NULL)
RETURNS TABLE(run_id UUID, status TEXT, approver_id UUID) AS $$
DECLARE v_run sarah_action_runs%ROWTYPE; v_approver_id UUID;
BEGIN
  SELECT * INTO v_run FROM sarah_action_runs WHERE id = p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;
  SELECT id INTO v_approver_id FROM staff WHERE business_id = v_run.business_id AND user_id = auth.uid() AND is_active = TRUE LIMIT 1;
  IF v_approver_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF;
  IF v_approver_id = v_run.requester_id THEN RAISE EXCEPTION 'Requester cannot reject their own Sarah action'; END IF;
  IF v_run.status <> 'awaiting_approval' THEN RAISE EXCEPTION 'Sarah action is not awaiting approval'; END IF;
  UPDATE sarah_action_approvals SET status = 'rejected', approver_id = v_approver_id, reason = NULLIF(trim(COALESCE(p_reason,'')), ''), decided_at = NOW() WHERE run_id = v_run.id;
  UPDATE sarah_action_runs SET status = 'rejected', error = NULLIF(trim(COALESCE(p_reason,'')), ''), updated_at = NOW() WHERE id = v_run.id;
  RETURN QUERY SELECT v_run.id, 'rejected'::TEXT, v_approver_id;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION claim_sarah_action(p_run_id UUID, p_action_payload JSONB)
RETURNS TABLE(run_id UUID, status TEXT) AS $$
DECLARE v_run sarah_action_runs%ROWTYPE; v_staff_id UUID;
BEGIN
  SELECT * INTO v_run FROM sarah_action_runs WHERE id = p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;
  SELECT id INTO v_staff_id FROM staff WHERE business_id = v_run.business_id AND user_id = auth.uid() AND is_active = TRUE LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN RAISE EXCEPTION 'Only the requesting user may execute this Sarah action'; END IF;
  IF v_run.expires_at IS NOT NULL AND v_run.expires_at <= NOW() THEN UPDATE sarah_action_runs SET status='expired',updated_at=NOW() WHERE id=v_run.id; RAISE EXCEPTION 'Sarah action expired'; END IF;
  IF v_run.approval_required AND v_run.status <> 'approved' THEN RAISE EXCEPTION 'Sarah action has not been approved'; END IF;
  IF NOT v_run.approval_required AND v_run.status NOT IN ('requested','approved') THEN RAISE EXCEPTION 'Sarah action is not executable'; END IF;
  IF v_run.action_payload IS DISTINCT FROM COALESCE(p_action_payload,'{}'::JSONB) THEN RAISE EXCEPTION 'Sarah action payload does not match the approved request'; END IF;
  UPDATE sarah_action_runs SET status='executing', updated_at=NOW() WHERE id=v_run.id;
  RETURN QUERY SELECT v_run.id, 'executing'::TEXT;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION complete_sarah_action(p_run_id UUID, p_status TEXT, p_evidence JSONB DEFAULT '[]'::JSONB, p_error TEXT DEFAULT NULL)
RETURNS TABLE(run_id UUID, status TEXT) AS $$
DECLARE v_run sarah_action_runs%ROWTYPE; v_staff_id UUID;
BEGIN
  IF p_status NOT IN ('verified','failed') THEN RAISE EXCEPTION 'Invalid Sarah completion status'; END IF;
  SELECT * INTO v_run FROM sarah_action_runs WHERE id=p_run_id FOR UPDATE;
  IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF;
  SELECT id INTO v_staff_id FROM staff WHERE business_id=v_run.business_id AND user_id=auth.uid() AND is_active=TRUE LIMIT 1;
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN RAISE EXCEPTION 'Only the requesting user may complete this Sarah action'; END IF;
  IF v_run.status <> 'executing' THEN RAISE EXCEPTION 'Sarah action is not executing'; END IF;
  UPDATE sarah_action_runs SET status=p_status, evidence=COALESCE(p_evidence,'[]'::JSONB), error=p_error, updated_at=NOW() WHERE id=v_run.id;
  RETURN QUERY SELECT v_run.id, p_status;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

REVOKE ALL ON FUNCTION create_sarah_action_run(UUID,TEXT,TEXT,TEXT,JSONB,TEXT,BOOLEAN) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION create_sarah_action_run(UUID,TEXT,TEXT,TEXT,JSONB,TEXT,BOOLEAN) TO authenticated;
REVOKE ALL ON FUNCTION approve_sarah_action(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION approve_sarah_action(UUID) TO authenticated;
REVOKE ALL ON FUNCTION reject_sarah_action(UUID,TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION reject_sarah_action(UUID,TEXT) TO authenticated;
REVOKE ALL ON FUNCTION claim_sarah_action(UUID,JSONB) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION claim_sarah_action(UUID,JSONB) TO authenticated;
REVOKE ALL ON FUNCTION complete_sarah_action(UUID,TEXT,JSONB,TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION complete_sarah_action(UUID,TEXT,JSONB,TEXT) TO authenticated;

COMMENT ON TABLE sarah_action_runs IS 'Server-side lifecycle for Sarah actions: request -> approval -> execution -> verification. Approval is derived server-side for consequential actions.';
COMMENT ON TABLE sarah_action_approvals IS 'Server-side approval records for consequential Sarah actions; never trust browser approval flags.';
