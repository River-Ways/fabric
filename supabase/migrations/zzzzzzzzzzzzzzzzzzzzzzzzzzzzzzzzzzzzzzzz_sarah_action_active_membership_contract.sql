-- Keep Sarah's SQL actor identity contract aligned with the shared Edge resolver.
-- A nullable legacy activity flag means active; either explicit false means inactive.
-- Duplicate active rows fail closed instead of choosing an arbitrary first row.
CREATE OR REPLACE FUNCTION public.resolve_sarah_actor_staff(p_business_id uuid)
RETURNS TABLE(id uuid, role text)
LANGUAGE plpgsql
STABLE
SET search_path = ''
AS $$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
    FROM public.staff s
   WHERE s.business_id = p_business_id
     AND s.user_id = (SELECT auth.uid())
     AND coalesce(s.active, true)
     AND coalesce(s.is_active, true);

  IF v_count <> 1 THEN
    RAISE EXCEPTION USING errcode = '42501', message = 'ACTIVE_STAFF_MEMBERSHIP_REQUIRED';
  END IF;

  RETURN QUERY
  SELECT s.id, s.role
    FROM public.staff s
   WHERE s.business_id = p_business_id
     AND s.user_id = (SELECT auth.uid())
     AND coalesce(s.active, true)
     AND coalesce(s.is_active, true);
END;
$$;

REVOKE ALL ON FUNCTION public.resolve_sarah_actor_staff(uuid) FROM PUBLIC, anon, authenticated;

DROP POLICY IF EXISTS sarah_action_runs_read ON public.sarah_action_runs;
CREATE POLICY sarah_action_runs_read ON public.sarah_action_runs FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.business_id = sarah_action_runs.business_id
       AND s.user_id = (SELECT auth.uid())
       AND coalesce(s.active, true)
       AND coalesce(s.is_active, true)
  ));

DROP POLICY IF EXISTS sarah_action_approvals_read ON public.sarah_action_approvals;
CREATE POLICY sarah_action_approvals_read ON public.sarah_action_approvals FOR SELECT TO authenticated
  USING (EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.business_id = sarah_action_approvals.business_id
       AND s.user_id = (SELECT auth.uid())
       AND coalesce(s.active, true)
       AND coalesce(s.is_active, true)
  ));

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
  v_status TEXT := CASE WHEN p_approval_required THEN 'awaiting_approval' ELSE 'requested' END;
  v_expires TIMESTAMPTZ := CASE WHEN p_approval_required THEN NOW() + INTERVAL '30 minutes' ELSE NULL END;
BEGIN
  SELECT id INTO v_staff_id FROM public.resolve_sarah_actor_staff(p_business_id);
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF;
  IF p_question IS NULL OR length(trim(p_question)) = 0 OR length(p_question) > 2000 THEN RAISE EXCEPTION 'Invalid Sarah action question'; END IF;

  INSERT INTO sarah_action_runs (
    business_id, requester_id, question, node_id, action_type,
    action_payload, risk, status, approval_required, expires_at
  ) VALUES (
    p_business_id, v_staff_id, trim(p_question), p_node_id, p_action_type,
    COALESCE(p_action_payload, '{}'::JSONB), p_risk, v_status, p_approval_required, v_expires
  ) RETURNING id INTO v_run_id;

  IF p_approval_required THEN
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

  SELECT id, role INTO v_approver_id, v_role FROM public.resolve_sarah_actor_staff(v_run.business_id);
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
  SELECT id INTO v_approver_id FROM public.resolve_sarah_actor_staff(v_run.business_id);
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
  SELECT id INTO v_staff_id FROM public.resolve_sarah_actor_staff(v_run.business_id);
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
  SELECT id INTO v_staff_id FROM public.resolve_sarah_actor_staff(v_run.business_id);
  IF v_staff_id IS NULL OR v_staff_id <> v_run.requester_id THEN RAISE EXCEPTION 'Only the requesting user may complete this Sarah action'; END IF;
  IF v_run.status <> 'executing' THEN RAISE EXCEPTION 'Sarah action is not executing'; END IF;
  UPDATE sarah_action_runs SET status=p_status, evidence=COALESCE(p_evidence,'[]'::JSONB), error=p_error, updated_at=NOW() WHERE id=v_run.id;
  RETURN QUERY SELECT v_run.id, p_status;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- Preserve the established caller grants on the replaced RPCs.
REVOKE ALL ON FUNCTION public.create_sarah_action_run(uuid,text,text,text,jsonb,text,boolean) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_sarah_action_run(uuid,text,text,text,jsonb,text,boolean) TO authenticated;
REVOKE ALL ON FUNCTION public.approve_sarah_action(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_sarah_action(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.reject_sarah_action(uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.reject_sarah_action(uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.claim_sarah_action(uuid,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.claim_sarah_action(uuid,jsonb) TO authenticated;
REVOKE ALL ON FUNCTION public.complete_sarah_action(uuid,text,jsonb,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.complete_sarah_action(uuid,text,jsonb,text) TO authenticated;
