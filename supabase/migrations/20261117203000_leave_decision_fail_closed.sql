-- Close SQL three-valued-logic authorization and balance edge cases in leave decisions.
-- Keep the decision atomic while ensuring NULL roles/inputs never pass a guard.
CREATE OR REPLACE FUNCTION public.decide_leave_request(
  p_request_id uuid,
  p_business_id uuid,
  p_decision text,
  p_rejection_reason text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
BEGIN
  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Invalid leave decision.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = p_business_id
     AND COALESCE(is_active, active, true)
   LIMIT 1;

  -- NOT IN returns NULL for a NULL role; COALESCE makes authorization fail closed.
  IF p_business_id IS NULL OR v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to decide leave requests.'
      USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
    FROM public.leave_requests
   WHERE id = p_request_id
   FOR UPDATE;

  IF v_request.id IS NULL
     OR v_request.business_id IS DISTINCT FROM v_actor.business_id
     OR v_request.status IS DISTINCT FROM 'pending'
     OR NOT EXISTS (
       SELECT 1 FROM public.staff s
        WHERE s.id = v_request.staff_id
          AND s.business_id = v_actor.business_id
     )
     OR NOT EXISTS (
       SELECT 1 FROM public.leave_types lt
        WHERE lt.id = v_request.leave_type_id
          AND lt.business_id = v_actor.business_id
     ) THEN
    RAISE EXCEPTION 'Leave request is unavailable or no longer pending.'
      USING ERRCODE = '42501';
  END IF;

  IF v_request.total_days IS NULL OR v_request.total_days <= 0 OR v_request.total_days > 366 THEN
    RAISE EXCEPTION 'Invalid leave request duration.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_balance
    FROM public.leave_balances
   WHERE staff_id = v_request.staff_id
     AND leave_type_id = v_request.leave_type_id
     AND year = EXTRACT(YEAR FROM v_request.start_date)::int
   FOR UPDATE;

  IF v_balance.id IS NULL THEN
    RAISE EXCEPTION 'Leave balance is missing for this request.'
      USING ERRCODE = '23503';
  END IF;

  IF p_decision = 'approve' THEN
    IF v_balance.total_days IS NOT NULL
       AND COALESCE(v_balance.used_days, 0) + v_request.total_days > v_balance.total_days THEN
      RAISE EXCEPTION 'Leave balance exceeded.' USING ERRCODE = '23514';
    END IF;

    UPDATE public.leave_balances
       SET used_days = COALESCE(used_days, 0) + v_request.total_days,
           pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'approved',
           approved_by = v_actor.id,
           approved_at = NOW()
     WHERE id = v_request.id;
  ELSE
    UPDATE public.leave_balances
       SET pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'rejected',
           rejection_reason = p_rejection_reason,
           approved_by = v_actor.id,
           approved_at = NOW()
     WHERE id = v_request.id;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.decide_leave_request(uuid, uuid, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_leave_request(uuid, uuid, text, text) TO authenticated, service_role;
