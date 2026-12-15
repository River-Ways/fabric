-- Resolve timesheet approvers from the timesheet's business, not an
-- arbitrary first staff row, and make the approval status trigger bind to the
-- authenticated actor with a pinned SECURITY DEFINER search_path.

DROP FUNCTION IF EXISTS public.decide_timesheet(uuid,text,uuid,text);

CREATE OR REPLACE FUNCTION public.decide_timesheet(
  p_timesheet_id uuid,
  p_decision text,
  p_approver_id uuid DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL
)
RETURNS TABLE(id uuid, status text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $timesheet$
DECLARE
  v_timesheet public.timesheets%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_membership_count integer;
  v_resolved_business_id uuid;
BEGIN
  IF p_decision IS NULL OR p_decision NOT IN ('approved', 'rejected') THEN
    RAISE EXCEPTION 'Decision must be approved or rejected' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_timesheet
  FROM public.timesheets t
  WHERE t.id = p_timesheet_id
  FOR UPDATE;

  IF v_timesheet.id IS NULL THEN
    RAISE EXCEPTION 'Timesheet not found' USING ERRCODE='P0002';
  END IF;

  IF p_business_id IS NOT NULL
     AND p_business_id IS DISTINCT FROM v_timesheet.business_id THEN
    RAISE EXCEPTION 'Timesheet is not in the selected business' USING ERRCODE='42501';
  END IF;

  IF p_business_id IS NULL THEN
    SELECT count(*) INTO v_membership_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);

    IF v_membership_count <> 1 THEN
      RAISE EXCEPTION 'Business id is required for multi-business users' USING ERRCODE='22023';
    END IF;

    SELECT s.business_id INTO v_resolved_business_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
    LIMIT 1;
  ELSE
    v_resolved_business_id := p_business_id;
  END IF;

  IF v_resolved_business_id IS DISTINCT FROM v_timesheet.business_id THEN
    RAISE EXCEPTION 'Not authorized in the timesheet business' USING ERRCODE='42501';
  END IF;

  SELECT count(*) INTO v_membership_count
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_resolved_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true);

  IF v_membership_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in the timesheet business' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_resolved_business_id
    AND COALESCE(s.active, true)
    AND COALESCE(s.is_active, true)
  FOR UPDATE;

  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  IF p_approver_id IS NOT NULL AND p_approver_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  IF v_timesheet.status IS DISTINCT FROM 'submitted' THEN
    RAISE EXCEPTION 'Only submitted timesheets can be decided' USING ERRCODE='23514';
  END IF;

  UPDATE public.timesheets t
  SET status = p_decision,
      approved_by = v_staff.id,
      approved_at = CASE WHEN p_decision = 'approved' THEN now() ELSE approved_at END,
      rejection_reason = p_reason
  WHERE t.id = p_timesheet_id
    AND t.business_id = v_resolved_business_id
    AND t.status = 'submitted'
  RETURNING t.* INTO v_timesheet;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Timesheet changed concurrently; refresh and retry' USING ERRCODE='40001';
  END IF;

  IF v_timesheet.approval_id IS NOT NULL THEN
    UPDATE public.approvals a
    SET status = p_decision,
        updated_at = now()
    WHERE a.id = v_timesheet.approval_id
      AND a.business_id = v_resolved_business_id;
  END IF;

  IF p_decision = 'rejected' THEN
    UPDATE public.timesheets t
    SET status = 'reopened'
    WHERE t.id = p_timesheet_id
      AND t.business_id = v_resolved_business_id
      AND t.status = 'rejected'
    RETURNING t.* INTO v_timesheet;
  END IF;

  RETURN QUERY SELECT v_timesheet.id, v_timesheet.status;
END;
$timesheet$;

REVOKE ALL ON FUNCTION public.decide_timesheet(uuid,text,uuid,text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_timesheet(uuid,text,uuid,text,uuid) TO authenticated;

COMMENT ON FUNCTION public.decide_timesheet(uuid,text,uuid,text,uuid) IS
  'Approves or rejects a submitted timesheet. Requires one active direct staff membership in the exact timesheet business; multi-business callers must pass p_business_id.';

-- The status trigger is the final-step backstop for process_approval_decision
-- and for timesheet approvals that also transition an approval row. Never
-- trust an action row or requester fallback as the acting identity.
CREATE OR REPLACE FUNCTION public.enforce_approval_on_status_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, extensions, auth, pg_temp
AS $approval_trigger$
DECLARE
  v_actor_count integer;
  v_approver_id uuid;
  v_verdict record;
BEGIN
  IF NEW.status = 'approved' AND OLD.status IS DISTINCT FROM 'approved' THEN
    IF auth.uid() IS NULL THEN
      RAISE EXCEPTION 'Authenticated approval actor required' USING ERRCODE='42501';
    END IF;

    SELECT count(*) INTO v_actor_count
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true);

    IF v_actor_count <> 1 THEN
      RAISE EXCEPTION 'Not authorized in approval business' USING ERRCODE='42501';
    END IF;

    SELECT s.id INTO v_approver_id
    FROM public.staff s
    WHERE s.user_id = auth.uid()
      AND s.business_id = NEW.business_id
      AND COALESCE(s.active, true)
      AND COALESCE(s.is_active, true)
    FOR UPDATE;

    IF v_approver_id IS NULL THEN
      RAISE EXCEPTION 'Approval actor is unavailable' USING ERRCODE='42501';
    END IF;

    SELECT * INTO v_verdict
    FROM public.enforce_approval(
      NEW.business_id,
      v_approver_id,
      NEW.entity_type,
      NEW.entity_id,
      COALESCE(NEW.amount, 0),
      TRUE
    );
  END IF;

  RETURN NEW;
END;
$approval_trigger$;

DROP TRIGGER IF EXISTS approvals_enforce_gate ON public.approvals;
CREATE TRIGGER approvals_enforce_gate
  BEFORE UPDATE ON public.approvals
  FOR EACH ROW
  EXECUTE FUNCTION public.enforce_approval_on_status_change();

DO $verify$
DECLARE
  v_timesheet text;
  v_trigger text;
  v_config text[];
BEGIN
  IF to_regprocedure('public.decide_timesheet(uuid,text,uuid,text,uuid)') IS NULL
     OR to_regprocedure('public.decide_timesheet(uuid,text,uuid,text)') IS NOT NULL THEN
    RAISE EXCEPTION 'decide_timesheet must expose only the explicit-business signature';
  END IF;

  SELECT pg_get_functiondef(
    'public.decide_timesheet(uuid,text,uuid,text,uuid)'::regprocedure
  ) INTO v_timesheet;

  SELECT pg_get_functiondef(
    'public.enforce_approval_on_status_change()'::regprocedure
  ) INTO v_trigger;

  SELECT p.proconfig INTO v_config
  FROM pg_proc p
  WHERE p.oid = 'public.enforce_approval_on_status_change()'::regprocedure;

  IF position('AUTH.UID()' IN upper(v_timesheet)) = 0
     OR position('P_BUSINESS_ID' IN upper(v_timesheet)) = 0
     OR position('S.BUSINESS_ID = V_RESOLVED_BUSINESS_ID' IN upper(v_timesheet)) = 0
     OR position('COALESCE(S.ACTIVE, TRUE)' IN upper(v_timesheet)) = 0
     OR position('COALESCE(S.IS_ACTIVE, TRUE)' IN upper(v_timesheet)) = 0
     OR position('AUTH.UID()' IN upper(v_trigger)) = 0
     OR position('NEW.BUSINESS_ID' IN upper(v_trigger)) = 0
     OR position('PUBLIC.ENFORCE_APPROVAL' IN upper(v_trigger)) = 0
     OR position('NEW.REQUESTER_ID' IN upper(v_trigger)) > 0
     OR v_config IS NULL
     OR NOT EXISTS (SELECT 1 FROM unnest(v_config) c WHERE c LIKE 'search_path=%') THEN
    RAISE EXCEPTION 'Timesheet or approval trigger caller/business authorization contract is incomplete';
  END IF;

  IF NOT has_function_privilege('authenticated',
       'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE')
     OR has_function_privilege('anon',
       'public.decide_timesheet(uuid,text,uuid,text,uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'decide_timesheet grants are not authenticated-only';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_trigger t
    WHERE t.tgrelid = 'public.approvals'::regclass
      AND t.tgname = 'approvals_enforce_gate'
      AND NOT t.tgisinternal
      AND t.tgenabled <> 'D'
  ) THEN
    RAISE EXCEPTION 'Approvals enforcement trigger is missing or disabled';
  END IF;
END
$verify$;
