-- Atomic, caller-authorized leave transitions.
-- Both functions lock the request and its annual balance, so status and
-- balance accounting commit or roll back together.
CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_business_id UUID;
  v_target_business_id UUID;
  v_actor_count INTEGER;
  v_year INTEGER;
  v_balance_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_request_id IS NULL THEN
    RAISE EXCEPTION 'Invalid leave approval request' USING ERRCODE = '22023';
  END IF;

  SELECT lr.business_id, s.business_id
    INTO v_business_id, v_target_business_id
    FROM public.leave_requests lr
    JOIN public.staff s ON s.id = lr.staff_id
   WHERE lr.id = p_request_id;

  IF NOT FOUND OR v_target_business_id IS NULL
     OR (v_business_id IS NOT NULL AND v_business_id <> v_target_business_id) THEN
    RAISE EXCEPTION 'Leave request is not available' USING ERRCODE = 'P0002';
  END IF;
  v_target_business_id := COALESCE(v_business_id, v_target_business_id);
  v_business_id := v_target_business_id;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
    FROM public.leave_requests lr
   WHERE lr.id = p_request_id
     AND COALESCE(lr.business_id, v_business_id) = v_business_id
   FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending' USING ERRCODE = '40001';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff requester
     WHERE requester.id = v_request.staff_id
       AND requester.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_request.total_days IS NULL OR v_request.total_days <= 0
     OR v_request.leave_type_id IS NULL OR v_request.start_date IS NULL THEN
    RAISE EXCEPTION 'Leave request is missing valid balance information' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_types lt
     WHERE lt.id = v_request.leave_type_id
       AND lt.business_id = v_business_id
  ) THEN
    RAISE EXCEPTION 'Leave type is outside the request business' USING ERRCODE = '42501';
  END IF;

  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;

  SELECT lb.id INTO v_balance_id
    FROM public.leave_balances lb
   WHERE lb.staff_id = v_request.staff_id
     AND lb.leave_type_id = v_request.leave_type_id
     AND lb.year = v_year
   FOR UPDATE;

  IF v_balance_id IS NULL THEN
    RAISE EXCEPTION 'Leave balance not found for request year' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.leave_balances
     SET used_days = COALESCE(used_days, 0) + v_request.total_days,
         pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
         updated_at = NOW()
   WHERE id = v_balance_id;

  UPDATE public.leave_requests
     SET business_id = v_business_id,
         status = 'approved',
         approved_by = v_actor.id,
         approved_at = NOW(),
         rejection_reason = p_comments,
         updated_at = NOW()
   WHERE id = p_request_id;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_leave_request(
  p_request_id UUID,
  p_rejected_by UUID,
  p_rejection_reason TEXT
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_business_id UUID;
  v_target_business_id UUID;
  v_actor_count INTEGER;
  v_year INTEGER;
  v_balance_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_request_id IS NULL
     OR NULLIF(BTRIM(p_rejection_reason), '') IS NULL THEN
    RAISE EXCEPTION 'Invalid leave rejection request' USING ERRCODE = '22023';
  END IF;

  SELECT lr.business_id, s.business_id
    INTO v_business_id, v_target_business_id
    FROM public.leave_requests lr
    JOIN public.staff s ON s.id = lr.staff_id
   WHERE lr.id = p_request_id;

  IF NOT FOUND OR v_target_business_id IS NULL
     OR (v_business_id IS NOT NULL AND v_business_id <> v_target_business_id) THEN
    RAISE EXCEPTION 'Leave request is not available' USING ERRCODE = 'P0002';
  END IF;
  v_target_business_id := COALESCE(v_business_id, v_target_business_id);
  v_business_id := v_target_business_id;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = v_target_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_rejected_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
    FROM public.leave_requests lr
   WHERE lr.id = p_request_id
     AND COALESCE(lr.business_id, v_target_business_id) = v_target_business_id
   FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending' USING ERRCODE = '40001';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff requester
     WHERE requester.id = v_request.staff_id
       AND requester.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  IF v_request.total_days IS NULL OR v_request.total_days <= 0
     OR v_request.leave_type_id IS NULL OR v_request.start_date IS NULL THEN
    RAISE EXCEPTION 'Leave request is missing valid balance information' USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.leave_types lt
     WHERE lt.id = v_request.leave_type_id
       AND lt.business_id = v_target_business_id
  ) THEN
    RAISE EXCEPTION 'Leave type is outside the request business' USING ERRCODE = '42501';
  END IF;

  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;

  SELECT lb.id INTO v_balance_id
    FROM public.leave_balances lb
   WHERE lb.staff_id = v_request.staff_id
     AND lb.leave_type_id = v_request.leave_type_id
     AND lb.year = v_year
   FOR UPDATE;

  IF v_balance_id IS NULL THEN
    RAISE EXCEPTION 'Leave balance not found for request year' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.leave_balances
     SET pending_days = GREATEST(COALESCE(pending_days, 0) - v_request.total_days, 0),
         updated_at = NOW()
   WHERE id = v_balance_id;

  UPDATE public.leave_requests
     SET business_id = v_business_id,
         status = 'rejected',
         rejection_reason = BTRIM(p_rejection_reason),
         approved_by = v_actor.id,
         approved_at = NOW(),
         updated_at = NOW()
   WHERE id = p_request_id;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id = p_request_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.submit_leave_request(
  p_business_id UUID,
  p_leave_type_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_total_days NUMERIC,
  p_half_day BOOLEAN DEFAULT FALSE,
  p_half_day_period TEXT DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, auth, storage, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_actor_count INTEGER;
  v_leave_type public.leave_types%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_year INTEGER;
  v_balance_id UUID;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL OR p_leave_type_id IS NULL
     OR p_start_date IS NULL OR p_end_date IS NULL
     OR p_end_date < p_start_date
     OR EXTRACT(YEAR FROM p_start_date) <> EXTRACT(YEAR FROM p_end_date)
     OR p_total_days IS NULL OR p_total_days <= 0 THEN
    RAISE EXCEPTION 'Invalid leave request' USING ERRCODE = '22023';
  END IF;

  IF p_half_day IS TRUE AND (
    p_total_days <> 0.5 OR p_start_date <> p_end_date
    OR p_half_day_period IS NULL
    OR p_half_day_period NOT IN ('morning', 'afternoon')
  ) THEN
    RAISE EXCEPTION 'Invalid half-day leave details' USING ERRCODE = '22023';
  END IF;
  IF COALESCE(p_half_day, FALSE) IS FALSE AND (
    p_half_day_period IS NOT NULL OR p_total_days <> (p_end_date - p_start_date + 1)
  ) THEN
    RAISE EXCEPTION 'Leave days do not match the requested date range' USING ERRCODE = '22023';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = p_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE);

  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Not authorized in target business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff s
   WHERE s.user_id = auth.uid()
     AND s.business_id = p_business_id
     AND COALESCE(s.is_active, TRUE)
     AND COALESCE(s.active, TRUE)
   FOR UPDATE;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'Active staff membership required' USING ERRCODE = '42501';
  END IF;

  -- A person cannot reserve overlapping leave periods, even when the
  -- overlapping request was created in a different browser session.
  -- Locking the actor row above serializes submissions for this membership.
  IF EXISTS (
    SELECT 1
      FROM public.leave_requests existing
     WHERE existing.staff_id = v_actor.id
       AND COALESCE(existing.business_id, p_business_id) = p_business_id
       AND existing.status IN ('pending', 'approved')
       AND existing.start_date <= p_end_date
       AND existing.end_date >= p_start_date
  ) THEN
    RAISE EXCEPTION 'Leave dates overlap an existing pending or approved request'
      USING ERRCODE = '23P01';
  END IF;

  SELECT * INTO v_leave_type
    FROM public.leave_types lt
   WHERE lt.id = p_leave_type_id
     AND lt.business_id = p_business_id
     AND lt.is_active IS TRUE
   FOR SHARE;

  IF v_leave_type.id IS NULL THEN
    RAISE EXCEPTION 'Leave type is not available in this business' USING ERRCODE = '42501';
  END IF;

  v_year := EXTRACT(YEAR FROM p_start_date)::INTEGER;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, half_day, half_day_period, reason, status
  ) VALUES (
    p_business_id, v_actor.id, p_leave_type_id, p_start_date, p_end_date,
    p_total_days, COALESCE(p_half_day, FALSE), p_half_day_period, p_reason, 'pending'
  )
  RETURNING * INTO v_request;

  IF v_leave_type.days_per_year IS NOT NULL AND p_total_days > v_leave_type.days_per_year THEN
    RAISE EXCEPTION 'Requested leave exceeds the annual entitlement' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.leave_balances (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_actor.id, p_leave_type_id, v_year, COALESCE(v_leave_type.days_per_year, 0), 0, p_total_days
  )
  ON CONFLICT (staff_id, leave_type_id, year)
  DO UPDATE SET
    pending_days = COALESCE(public.leave_balances.pending_days, 0) + EXCLUDED.pending_days,
    total_days = CASE
      WHEN COALESCE(public.leave_balances.total_days, 0) = 0 THEN EXCLUDED.total_days
      ELSE public.leave_balances.total_days
    END,
    updated_at = NOW()
  WHERE v_leave_type.days_per_year IS NULL
     OR COALESCE(public.leave_balances.used_days, 0)
      + COALESCE(public.leave_balances.pending_days, 0)
      + EXCLUDED.pending_days
    <= CASE
      WHEN COALESCE(public.leave_balances.total_days, 0) = 0 THEN EXCLUDED.total_days
      ELSE public.leave_balances.total_days
    END + COALESCE(public.leave_balances.carried_forward, 0)
  RETURNING id INTO v_balance_id;

  IF v_balance_id IS NULL THEN
    RAISE EXCEPTION 'Requested leave exceeds the remaining annual balance' USING ERRCODE = '23514';
  END IF;

  RETURN v_request;
END;
$$;

-- Retire the former generic balance mutator. All balance changes now occur
-- only inside the atomic request lifecycle functions above.
CREATE OR REPLACE FUNCTION public.update_leave_balance(
  p_staff_id UUID,
  p_leave_type_id UUID,
  p_days NUMERIC,
  p_type TEXT DEFAULT 'approve'
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  RAISE EXCEPTION 'Deprecated RPC: use the atomic leave request lifecycle' USING ERRCODE = '0A000';
END;
$$;

REVOKE ALL ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM PUBLIC;
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'anon') THEN
    REVOKE ALL ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT) FROM anon;
    REVOKE ALL ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) FROM anon;
    REVOKE ALL ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) FROM anon;
    REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM anon;
  END IF;
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    GRANT EXECUTE ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) TO authenticated;
    GRANT EXECUTE ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) TO authenticated;
    REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT) FROM authenticated;
  END IF;
END $$;

COMMENT ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT) IS
  'Atomically creates a same-business leave request and increments its matching annual pending balance.';
COMMENT ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) IS
  'Atomically approves a pending same-business leave request and adjusts its matching annual balance.';
COMMENT ON FUNCTION public.reject_leave_request(UUID, UUID, TEXT) IS
  'Atomically rejects a pending same-business leave request and releases its matching annual pending balance.';
