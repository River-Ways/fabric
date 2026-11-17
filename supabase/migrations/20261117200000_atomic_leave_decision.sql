-- Make leave decisions and balance accounting one atomic database operation.
-- A status update followed by a separate balance RPC can leave approved/rejected
-- requests with stale balances when the second call fails.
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
  IF p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Invalid leave decision.' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = p_business_id
     AND COALESCE(is_active, active, true)
   LIMIT 1;

  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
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
    IF v_balance.used_days + v_request.total_days > v_balance.total_days THEN
      RAISE EXCEPTION 'Leave balance exceeded.' USING ERRCODE = '23514';
    END IF;

    UPDATE public.leave_balances
       SET used_days = used_days + v_request.total_days,
           pending_days = GREATEST(pending_days - v_request.total_days, 0),
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'approved',
           approved_by = v_actor.id,
           approved_at = NOW()
     WHERE id = v_request.id;
  ELSE
    UPDATE public.leave_balances
       SET pending_days = GREATEST(pending_days - v_request.total_days, 0),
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


-- Submit the leave request and reserve its balance in one transaction.
-- The client never writes leave_requests and leave_balances separately.
CREATE OR REPLACE FUNCTION public.submit_leave_request(
  p_leave_type_id uuid,
  p_start_date date,
  p_end_date date,
  p_total_days numeric,
  p_half_day boolean DEFAULT false,
  p_half_day_period text DEFAULT NULL,
  p_reason text DEFAULT NULL,
  p_business_id uuid DEFAULT NULL,
  p_staff_id uuid DEFAULT NULL
)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_leave_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_request_id uuid;
  v_days numeric(5,1);
  v_year integer;
BEGIN
  SELECT * INTO v_actor
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = p_business_id
     AND id = p_staff_id
     AND COALESCE(is_active, active, true)
   LIMIT 1
   FOR UPDATE;

  IF p_business_id IS NULL OR p_staff_id IS NULL
     OR v_actor.id IS NULL OR v_actor.business_id IS NULL THEN
    RAISE EXCEPTION 'An active staff identity is required to request leave.'
      USING ERRCODE = '42501';
  END IF;

  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date
     OR EXTRACT(YEAR FROM p_start_date) <> EXTRACT(YEAR FROM p_end_date) THEN
    RAISE EXCEPTION 'Leave dates must be valid and within the same calendar year.'
      USING ERRCODE = '22023';
  END IF;

  v_days := CASE WHEN p_half_day THEN 0.5 ELSE (p_end_date - p_start_date + 1)::numeric END;
  IF p_total_days IS DISTINCT FROM v_days
     OR v_days <= 0 OR v_days > 366
     OR p_half_day IS NULL
     OR (p_half_day AND p_start_date <> p_end_date)
     OR (p_half_day AND (p_half_day_period IS NULL OR p_half_day_period NOT IN ('morning', 'afternoon'))) THEN
    RAISE EXCEPTION 'Invalid leave request duration.'
      USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_leave_type
    FROM public.leave_types
   WHERE id = p_leave_type_id
     AND business_id = v_actor.business_id
     AND is_active = true;

  IF v_leave_type.id IS NULL THEN
    RAISE EXCEPTION 'Leave type is unavailable in this workspace.'
      USING ERRCODE = '42501';
  END IF;

  v_year := EXTRACT(YEAR FROM p_start_date)::integer;

  INSERT INTO public.leave_balances (staff_id, leave_type_id, year, total_days, used_days, pending_days)
  VALUES (v_actor.id, v_leave_type.id, v_year, v_leave_type.days_per_year, 0, 0)
  ON CONFLICT (staff_id, leave_type_id, year) DO NOTHING;

  SELECT * INTO v_balance
    FROM public.leave_balances
   WHERE staff_id = v_actor.id
     AND leave_type_id = v_leave_type.id
     AND year = v_year
   FOR UPDATE;

  -- NULL days_per_year / total_days means unlimited leave (039_operations_backbone).
  IF v_balance.id IS NULL
     OR (v_balance.total_days IS NOT NULL
         AND COALESCE(v_balance.pending_days, 0) + COALESCE(v_balance.used_days, 0) + v_days
             > v_balance.total_days) THEN
    RAISE EXCEPTION 'Insufficient leave balance for this request.'
      USING ERRCODE = '23514';
  END IF;

  -- The staff-row lock serializes submissions across leave types for this employee.
  -- Prevent duplicate/overlapping pending or approved absences. Two distinct
  -- half-day periods on the same date are the only permitted overlap.
  IF EXISTS (
    SELECT 1
      FROM public.leave_requests lr
     WHERE lr.staff_id = v_actor.id
       AND lr.status IN ('pending', 'approved')
       AND daterange(lr.start_date, lr.end_date, '[]')
           && daterange(p_start_date, p_end_date, '[]')
       AND NOT (
         lr.start_date = p_start_date
         AND lr.end_date = p_end_date
         AND COALESCE(lr.half_day, false)
         AND p_half_day
         AND lr.half_day_period IS DISTINCT FROM p_half_day_period
       )
  ) THEN
    RAISE EXCEPTION 'This leave period overlaps an existing pending or approved request.'
      USING ERRCODE = '23P01';
  END IF;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, days_requested, half_day, half_day_period, reason, status
  ) VALUES (
    v_actor.business_id, v_actor.id, v_leave_type.id, p_start_date, p_end_date,
    v_days, v_days, p_half_day, CASE WHEN p_half_day THEN p_half_day_period ELSE NULL END,
    p_reason, 'pending'
  )
  RETURNING id INTO v_request_id;

  UPDATE public.leave_balances
     SET pending_days = COALESCE(pending_days, 0) + v_days,
         updated_at = NOW()
   WHERE id = v_balance.id;

  RETURN v_request_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_leave_request(uuid, date, date, numeric, boolean, text, text, uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_leave_request(uuid, date, date, numeric, boolean, text, text, uuid, uuid) TO authenticated, service_role;

NOTIFY pgrst, 'reload schema';
