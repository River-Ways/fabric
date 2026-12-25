-- Requisition requester transitions must be authorized inside the SECURITY DEFINER RPCs.
-- RLS does not protect these functions: they run with the function owner's rights.
-- Requesters may submit only their own draft and resubmit only their own denied
-- requisition. Approver transitions remain in the separate guarded RPC migration.

CREATE OR REPLACE FUNCTION public.submit_requisition(p_requisition_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_staff RECORD;
  v_req RECORD;
  v_category public.requisition_categories%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff()
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_req
  FROM public.requisitions
  WHERE id = p_requisition_id
  FOR UPDATE;

  IF v_req.id IS NULL
     OR v_req.business_id IS DISTINCT FROM v_staff.business_id
     OR v_req.requester_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_req.status IS DISTINCT FROM 'draft' THEN
    RAISE EXCEPTION 'Only draft requisitions can be submitted' USING ERRCODE = '22023';
  END IF;

  IF v_req.category_id IS NOT NULL THEN
    SELECT * INTO v_category
    FROM public.requisition_categories
    WHERE id = v_req.category_id
      AND business_id = v_staff.business_id;

    IF v_category.id IS NULL THEN
      RAISE EXCEPTION 'Invalid category for business' USING ERRCODE = '42501';
    END IF;
  END IF;

  IF v_category.auto_approve_below IS NOT NULL
     AND v_req.amount <= v_category.auto_approve_below
     AND v_category.requires_approval = FALSE THEN
    UPDATE public.requisitions
    SET status = 'approved', resolved_at = NOW(), updated_at = NOW()
    WHERE id = p_requisition_id;

    INSERT INTO public.approval_workflow_log (requisition_id, action, actor_type, details)
    VALUES (p_requisition_id, 'auto_approved', 'system',
            '{"reason":"Below auto-approve threshold"}'::jsonb);
    RETURN;
  END IF;

  UPDATE public.requisitions
  SET status = 'pending_approval',
      submitted_at = NOW(),
      updated_at = NOW()
  WHERE id = p_requisition_id;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type)
  VALUES (p_requisition_id, 'submitted', v_staff.id, 'staff');

  INSERT INTO public.requisition_follow_ups (
    requisition_id, target_id, target_type, type, subject, message
  )
  SELECT
    p_requisition_id,
    s.id,
    'approver',
    'approval_request',
    'New requisition requires your approval: ' || v_req.title,
    'A requisition has been submitted and requires your approval.'
  FROM public.staff s
  WHERE s.business_id = v_req.business_id
    AND s.role IN ('manager', 'owner');
END;
$fn$;

CREATE OR REPLACE FUNCTION public.resubmit_requisition(
  p_requisition_id UUID,
  p_changes JSONB DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, auth, pg_temp
AS $fn$
DECLARE
  v_staff RECORD;
  v_req RECORD;
  v_key TEXT;
  v_amount NUMERIC;
  v_items JSONB;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.get_current_staff()
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_req
  FROM public.requisitions
  WHERE id = p_requisition_id
  FOR UPDATE;

  IF v_req.id IS NULL
     OR v_req.business_id IS DISTINCT FROM v_staff.business_id
     OR v_req.requester_id IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_req.status IS DISTINCT FROM 'denied' THEN
    RAISE EXCEPTION 'Can only resubmit denied requisitions' USING ERRCODE = '22023';
  END IF;

  IF p_changes IS NOT NULL THEN
    IF jsonb_typeof(p_changes) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Changes must be a JSON object' USING ERRCODE = '22023';
    END IF;

    FOR v_key IN SELECT jsonb_object_keys(p_changes)
    LOOP
      IF v_key NOT IN ('title', 'description', 'amount', 'items', 'reason') THEN
        RAISE EXCEPTION 'Unsupported requisition field: %', v_key USING ERRCODE = '22023';
      END IF;
    END LOOP;

    IF p_changes ? 'title'
       AND (NULLIF(btrim(p_changes->>'title'), '') IS NULL
            OR length(p_changes->>'title') > 240) THEN
      RAISE EXCEPTION 'Invalid requisition title' USING ERRCODE = '22023';
    END IF;

    IF p_changes ? 'amount' AND p_changes->>'amount' IS NOT NULL THEN
      v_amount := (p_changes->>'amount')::numeric;
      IF v_amount < 0 THEN
        RAISE EXCEPTION 'Amount cannot be negative' USING ERRCODE = '23514';
      END IF;
    END IF;

    IF p_changes ? 'items' AND jsonb_typeof(p_changes->'items') IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'Items must be an array' USING ERRCODE = '22023';
    END IF;
  END IF;

  UPDATE public.requisitions
  SET title = COALESCE(p_changes->>'title', title),
      description = COALESCE(p_changes->>'description', description),
      amount = COALESCE((p_changes->>'amount')::numeric, amount),
      items = COALESCE(p_changes->'items', items),
      reason = COALESCE(p_changes->>'reason', reason),
      status = 'pending_approval',
      denial_reason = NULL,
      denial_notes = NULL,
      denied_by = NULL,
      denied_at = NULL,
      submitted_at = NOW(),
      updated_at = NOW()
  WHERE id = p_requisition_id;

  INSERT INTO public.approval_workflow_log (requisition_id, action, actor_id, actor_type)
  VALUES (p_requisition_id, 'resubmitted', v_staff.id, 'staff');
END;
$fn$;

REVOKE ALL ON FUNCTION public.submit_requisition(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.resubmit_requisition(UUID, JSONB) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_requisition(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.resubmit_requisition(UUID, JSONB) TO authenticated, service_role;

COMMENT ON FUNCTION public.submit_requisition(UUID) IS
  'Submits only the authenticated requester''s own draft requisition within their active business.';
COMMENT ON FUNCTION public.resubmit_requisition(UUID, JSONB) IS
  'Resubmits only the authenticated requester''s own denied requisition; updates are allowlisted.';
