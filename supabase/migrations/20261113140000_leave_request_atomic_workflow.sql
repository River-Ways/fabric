-- Make leave submission and approval/rejection atomic and tenant-safe.
-- This replaces the former two-step UI writes (request then balance update)
-- and prevents duplicate approvals, stale balance overwrites and cross-tenant actions.

-- Every leave request carries its tenant explicitly. Older rows are
-- backfilled from the owning employee before the atomic RPC starts writing.
ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS business_id UUID REFERENCES public.businesses(id) ON DELETE CASCADE;

UPDATE public.leave_requests lr
   SET business_id = s.business_id
  FROM public.staff s
 WHERE lr.staff_id = s.id
   AND lr.business_id IS NULL;

DO $
BEGIN
  IF EXISTS (SELECT 1 FROM public.leave_requests WHERE business_id IS NULL) THEN
    RAISE EXCEPTION 'Cannot close leave tenant scope: orphaned leave requests remain';
  END IF;
END
$;

ALTER TABLE public.leave_requests ALTER COLUMN business_id SET NOT NULL;

ALTER TABLE public.leave_requests
  ADD COLUMN IF NOT EXISTS rejected_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS rejected_at TIMESTAMPTZ;

CREATE OR REPLACE FUNCTION public.submit_leave_request(
  p_leave_type_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_total_days NUMERIC,
  p_half_day BOOLEAN DEFAULT FALSE,
  p_half_day_period TEXT DEFAULT NULL,
  p_reason TEXT DEFAULT NULL,
  p_handover_notes TEXT DEFAULT NULL,
  p_handover_to UUID DEFAULT NULL
) RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, auth, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_request_id UUID;
  v_year INTEGER;
  v_staff_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date
     OR p_total_days IS NULL OR p_total_days <= 0 THEN
    RAISE EXCEPTION 'Invalid leave dates or duration' USING ERRCODE = '22023';
  END IF;
  IF EXTRACT(YEAR FROM p_start_date) <> EXTRACT(YEAR FROM p_end_date) THEN
    RAISE EXCEPTION 'Leave spanning calendar years must be submitted as separate requests' USING ERRCODE = '22023';
  END IF;
  IF COALESCE(p_half_day, false) AND (
    p_start_date <> p_end_date
    OR p_total_days <> 0.5
    OR p_half_day_period IS NULL
    OR p_half_day_period NOT IN ('morning', 'afternoon')
  ) THEN
    RAISE EXCEPTION 'Invalid half-day request' USING ERRCODE = '22023';
  END IF;
  IF NOT COALESCE(p_half_day, false) AND (p_half_day_period IS NOT NULL OR p_total_days <> (p_end_date - p_start_date + 1)) THEN
    RAISE EXCEPTION 'Full-day duration must match the inclusive date range and cannot include a half-day period' USING ERRCODE = '22023';
  END IF;

  -- The requested leave type identifies the tenant first. Resolve the
  -- caller's active membership inside that business rather than LIMIT 1
  -- across every business the identity may belong to.
  SELECT * INTO v_type
    FROM public.leave_types
   WHERE id = p_leave_type_id
     AND is_active = true;
  IF v_type.id IS NULL THEN
    RAISE EXCEPTION 'Leave type not found' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_staff_count
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_type.business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true);
  IF v_staff_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active staff membership is required in the leave business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_type.business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true)
   FOR UPDATE;

  IF p_handover_to IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s
     WHERE s.id = p_handover_to
       AND s.business_id = v_staff.business_id
       AND COALESCE(s.is_active, true) AND COALESCE(s.active, true)
  ) THEN
    RAISE EXCEPTION 'Handover recipient must be active staff in this business' USING ERRCODE = '42501';
  END IF;

  v_year := EXTRACT(YEAR FROM p_start_date)::INTEGER;

  -- Serialize all leave-type requests for this employee/year so concurrent
  -- requests cannot both pass the overlap check on different balance rows.
  PERFORM pg_advisory_xact_lock(hashtextextended(v_staff.id::text || ':' || v_year::text, 0));

  INSERT INTO public.leave_balances (staff_id, leave_type_id, year, total_days, used_days, pending_days)
  VALUES (v_staff.id, v_type.id, v_year, COALESCE(v_type.days_per_year, 0), 0, 0)
  ON CONFLICT (staff_id, leave_type_id, year) DO NOTHING;

  SELECT * INTO v_balance
    FROM public.leave_balances
   WHERE staff_id = v_staff.id
     AND leave_type_id = v_type.id
     AND year = v_year
   FOR UPDATE;

  IF v_balance.total_days - v_balance.used_days - v_balance.pending_days < p_total_days THEN
    RAISE EXCEPTION 'Insufficient leave balance' USING ERRCODE = '23514';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.leave_requests lr
     WHERE lr.staff_id = v_staff.id
       AND lr.status IN ('pending', 'approved')
       AND daterange(lr.start_date, lr.end_date, '[]') && daterange(p_start_date, p_end_date, '[]')
  ) THEN
    RAISE EXCEPTION 'Leave dates overlap an existing pending or approved request' USING ERRCODE = '23P01';
  END IF;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date, total_days,
    half_day, half_day_period, reason, status, handover_notes, handover_to
  )
  VALUES (
    v_staff.business_id, v_staff.id, v_type.id, p_start_date, p_end_date, p_total_days,
    COALESCE(p_half_day, false), p_half_day_period,
    NULLIF(BTRIM(p_reason), ''), 'pending',
    NULLIF(BTRIM(p_handover_notes), ''), p_handover_to
  )
  RETURNING id INTO v_request_id;

  UPDATE public.leave_balances
     SET pending_days = pending_days + p_total_days,
         updated_at = NOW()
   WHERE id = v_balance.id;

  INSERT INTO public.leave_request_history (leave_request_id, action, actor_id, comment)
  VALUES (v_request_id, 'submitted', v_staff.id, NULLIF(BTRIM(p_reason), ''));

  RETURN v_request_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.transition_leave_request(
  p_request_id UUID,
  p_transition TEXT,
  p_reason TEXT DEFAULT NULL
) RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, auth, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_owner public.staff%ROWTYPE;
  v_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_year INTEGER;
  v_actor_count INTEGER;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_transition NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'Unsupported leave transition' USING ERRCODE = '22023';
  END IF;
  IF p_transition = 'reject' AND NULLIF(BTRIM(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'A rejection reason is required' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
    FROM public.leave_requests
   WHERE id = p_request_id
   FOR UPDATE;
  IF v_request.id IS NULL THEN
    RAISE EXCEPTION 'Leave request not found' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_owner FROM public.staff WHERE id = v_request.staff_id;
  IF v_owner.id IS NULL
     OR (v_request.business_id IS NOT NULL AND v_request.business_id IS DISTINCT FROM v_owner.business_id) THEN
    RAISE EXCEPTION 'Leave request tenant does not match its employee' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*) INTO v_actor_count
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_owner.business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true);
  IF v_actor_count <> 1 THEN
    RAISE EXCEPTION 'Exactly one active approver membership is required in the leave business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_actor
    FROM public.staff
   WHERE user_id = auth.uid()
     AND business_id = v_owner.business_id
     AND COALESCE(is_active, true)
     AND COALESCE(active, true)
   FOR UPDATE;
  IF v_actor.id IS NULL OR v_actor.role NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Not authorized to approve leave in this business' USING ERRCODE = '42501';
  END IF;

  IF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending leave requests can be transitioned' USING ERRCODE = '55000';
  END IF;

  v_year := EXTRACT(YEAR FROM v_request.start_date)::INTEGER;
  SELECT * INTO v_type
    FROM public.leave_types
   WHERE id = v_request.leave_type_id
     AND business_id = v_actor.business_id;
  IF v_type.id IS NULL THEN
    RAISE EXCEPTION 'Leave type is outside this business' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_balance
    FROM public.leave_balances
   WHERE staff_id = v_request.staff_id
     AND leave_type_id = v_request.leave_type_id
     AND year = v_year
   FOR UPDATE;
  IF v_balance.id IS NULL OR v_balance.pending_days < v_request.total_days THEN
    RAISE EXCEPTION 'Leave balance reservation is missing or inconsistent; reconcile before transition' USING ERRCODE = '23514';
  END IF;

  IF p_transition = 'approve' THEN
    UPDATE public.leave_balances
       SET pending_days = pending_days - v_request.total_days,
           used_days = used_days + v_request.total_days,
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'approved',
           approved_by = v_actor.id,
           approved_at = NOW(),
           updated_at = NOW()
     WHERE id = p_request_id
     RETURNING * INTO v_request;

    INSERT INTO public.leave_request_history (leave_request_id, action, actor_id)
    VALUES (p_request_id, 'approved', v_actor.id);
  ELSE
    UPDATE public.leave_balances
       SET pending_days = pending_days - v_request.total_days,
           updated_at = NOW()
     WHERE id = v_balance.id;

    UPDATE public.leave_requests
       SET status = 'rejected',
           rejection_reason = BTRIM(p_reason),
           rejected_by = v_actor.id,
           rejected_at = NOW(),
           updated_at = NOW()
     WHERE id = p_request_id
     RETURNING * INTO v_request;

    INSERT INTO public.leave_request_history (leave_request_id, action, actor_id, comment)
    VALUES (p_request_id, 'rejected', v_actor.id, BTRIM(p_reason));
  END IF;

  RETURN v_request;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_leave_request(UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT, TEXT, UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_leave_request(UUID, DATE, DATE, NUMERIC, BOOLEAN, TEXT, TEXT, TEXT, UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.transition_leave_request(UUID, TEXT, TEXT) TO authenticated;
