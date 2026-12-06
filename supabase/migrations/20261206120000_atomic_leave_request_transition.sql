-- Atomic, caller-authorized leave transitions.
-- Approval/rejection and balance accounting must commit or roll back together.
CREATE OR REPLACE FUNCTION public.transition_leave_request(
  p_request_id UUID,
  p_action TEXT,
  p_rejection_reason TEXT DEFAULT NULL
) RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor_id UUID;
  v_business_id UUID;
  v_request RECORD;
  v_balance RECORD;
  v_year INTEGER;
BEGIN
  v_actor_id := auth.uid();
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_request_id IS NULL OR p_action NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Invalid leave transition' USING ERRCODE = '22023';
  END IF;

  SELECT s.id, s.business_id
    INTO v_actor_id, v_business_id
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.active IS TRUE
     AND s.role IN ('owner', 'admin', 'manager')
   ORDER BY CASE s.role WHEN 'owner' THEN 1 WHEN 'admin' THEN 2 ELSE 3 END
   LIMIT 1;

  IF v_actor_id IS NULL OR v_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized to manage leave requests' USING ERRCODE = '42501';
  END IF;

  SELECT lr.id, lr.staff_id, lr.leave_type_id, lr.total_days,
         lr.start_date, lr.status, lr.business_id
    INTO v_request
    FROM public.leave_requests lr
   WHERE lr.id = p_request_id
     AND lr.business_id = v_business_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave request not found in your business' USING ERRCODE = 'P0002';
  END IF;

  IF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is no longer pending' USING ERRCODE = '40001';
  END IF;

  IF v_request.staff_id IS NULL OR v_request.leave_type_id IS NULL
     OR v_request.start_date IS NULL OR v_request.total_days IS NULL
     OR v_request.total_days <= 0 THEN
    RAISE EXCEPTION 'Leave request is missing valid balance information' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1
      FROM public.staff requester
     WHERE requester.id = v_request.staff_id
       AND requester.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Leave requester is outside the approver business' USING ERRCODE = '42501';
  END IF;

  IF p_action = 'reject' AND NULLIF(BTRIM(p_rejection_reason), '') IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required' USING ERRCODE = '22023';
  END IF;

  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;

  SELECT lb.id, lb.used_days, lb.pending_days
    INTO v_balance
    FROM public.leave_balances lb
   WHERE lb.staff_id = v_request.staff_id
     AND lb.leave_type_id = v_request.leave_type_id
     AND lb.year = v_year
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave balance not found for request year' USING ERRCODE = 'P0002';
  END IF;

  IF p_action = 'approve' THEN
    UPDATE public.leave_balances
       SET used_days = COALESCE(used_days, 0) + v_request.total_days,
           pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'approved',
           approved_by = v_actor_id,
           approved_at = NOW(),
           updated_at = NOW()
     WHERE id = v_request.id;
  ELSE
    UPDATE public.leave_balances
       SET pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'rejected',
           rejection_reason = BTRIM(p_rejection_reason),
           approved_by = v_actor_id,
           approved_at = NOW(),
           updated_at = NOW()
     WHERE id = v_request.id;
  END IF;

  RETURN jsonb_build_object('success', TRUE, 'status', CASE WHEN p_action = 'approve' THEN 'approved' ELSE 'rejected' END);
END;
$$;

REVOKE ALL ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) FROM anon;
    REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) TO authenticated;
    REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM authenticated;
  END IF;
END $$;

COMMENT ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) IS
  'Atomically approves/rejects a pending leave request and adjusts its same-business leave balance. Caller must be an active owner/admin/manager.';
