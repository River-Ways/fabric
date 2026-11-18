-- Business integrity closure: make critical status transitions truthful and atomic.
-- This migration is additive and is not applied to any database by this change.

ALTER TABLE public.expense_claims
  ADD COLUMN IF NOT EXISTS approved_by UUID REFERENCES public.staff(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS rejection_reason TEXT;

CREATE OR REPLACE FUNCTION public.decide_leave_request(
  p_request_id UUID,
  p_decision TEXT,
  p_rejection_reason TEXT DEFAULT NULL
) RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_request public.leave_requests%ROWTYPE;
  v_target_business UUID;
  v_leave_business UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN
    RAISE EXCEPTION 'invalid leave decision' USING ERRCODE = '22023';
  END IF;

  IF p_decision = 'reject'
     AND length(BTRIM(COALESCE(p_rejection_reason, ''))) NOT BETWEEN 8 AND 1000 THEN
    RAISE EXCEPTION 'a rejection reason must contain 8 to 1000 characters' USING ERRCODE = '22023';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'leave request is missing or no longer pending' USING ERRCODE = 'P0002';
  END IF;

  SELECT business_id INTO v_target_business
  FROM public.staff WHERE id = v_request.staff_id;

  SELECT business_id INTO v_leave_business
  FROM public.leave_types WHERE id = v_request.leave_type_id;

  -- Resolve the actor against the request's business, not an arbitrary
  -- membership row: users may be active in several businesses.
  SELECT * INTO v_actor
  FROM public.staff
  WHERE user_id = auth.uid()
    AND business_id = v_target_business
    AND COALESCE(is_active, TRUE) = TRUE
    AND COALESCE(active, TRUE) = TRUE
  LIMIT 1;

  IF v_actor.id IS NULL OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'not authorized to decide leave requests' USING ERRCODE = '42501';
  END IF;

  IF v_request.business_id IS DISTINCT FROM v_target_business THEN
    RAISE EXCEPTION 'leave request business scope is inconsistent' USING ERRCODE = '42501';
  END IF;

  IF v_target_business IS DISTINCT FROM v_actor.business_id
     OR v_leave_business IS DISTINCT FROM v_actor.business_id THEN
    RAISE EXCEPTION 'leave request is outside the active business' USING ERRCODE = '42501';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff requester
    WHERE requester.id = v_request.staff_id
      AND requester.user_id = auth.uid()
  ) THEN
    RAISE EXCEPTION 'You cannot decide your own leave request' USING ERRCODE = '42501';
  END IF;

  -- The balance RPC performs its own actor, target-staff and balance checks.
  -- Calling it in this transaction means a balance failure rolls back the
  -- request transition and history insert as well.
  PERFORM public.update_leave_balance(
    v_request.staff_id,
    v_request.leave_type_id,
    v_request.total_days,
    p_decision
  );

  UPDATE public.leave_requests
  SET status = CASE WHEN p_decision = 'approve' THEN 'approved' ELSE 'rejected' END,
      approved_by = v_actor.id,
      approved_at = NOW(),
      rejection_reason = CASE WHEN p_decision = 'reject' THEN BTRIM(p_rejection_reason) ELSE NULL END,
      updated_at = NOW()
  WHERE id = v_request.id AND status = 'pending';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'leave request changed during decision' USING ERRCODE = '40001';
  END IF;

  INSERT INTO public.leave_request_history (leave_request_id, action, actor_id, comment)
  VALUES (
    v_request.id,
    p_decision,
    v_actor.id,
    NULLIF(BTRIM(COALESCE(p_rejection_reason, '')), '')
  );
END;
$$;

REVOKE ALL ON FUNCTION public.decide_leave_request(UUID, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decide_leave_request(UUID, TEXT, TEXT) TO authenticated;

-- Preserve the older approval RPC contract while routing it through the
-- guarded, audited decision path.
CREATE OR REPLACE FUNCTION public.approve_leave_request(
  p_request_id UUID,
  p_approved_by UUID,
  p_comments TEXT DEFAULT NULL
)
RETURNS public.leave_requests
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_actor public.staff%ROWTYPE;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave request not found';
  END IF;

  SELECT * INTO v_actor
  FROM public.staff
  WHERE user_id = auth.uid()
    AND business_id = v_request.business_id
    AND COALESCE(active, TRUE) = TRUE
    AND COALESCE(is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor.id IS NULL
     OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager')
     OR p_approved_by IS DISTINCT FROM v_actor.id THEN
    RAISE EXCEPTION 'Not authorized to approve this leave request' USING ERRCODE = '42501';
  END IF;

  PERFORM public.decide_leave_request(p_request_id, 'approve', p_comments);
  SELECT * INTO v_request FROM public.leave_requests WHERE id = p_request_id;
  RETURN v_request;
END;
$$;

REVOKE ALL ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_leave_request(UUID, UUID, TEXT) TO authenticated;

-- Submit the leave request and reserve its balance in one transaction.
-- The legacy update_leave_balance helper is only called internally by the
-- guarded decision RPC and is not a client-facing write path.
CREATE OR REPLACE FUNCTION public.submit_leave_request(
  p_business_id UUID,
  p_leave_type_id UUID,
  p_start_date DATE,
  p_end_date DATE,
  p_half_day BOOLEAN DEFAULT FALSE,
  p_half_day_period TEXT DEFAULT NULL,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE (
  request_id UUID,
  status TEXT,
  total_days NUMERIC,
  pending_days NUMERIC
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_actor_id UUID;
  v_leave_type public.leave_types%ROWTYPE;
  v_balance public.leave_balances%ROWTYPE;
  v_days NUMERIC;
  v_total_days NUMERIC;
  v_pending_days NUMERIC;
  v_request_id UUID;
  v_half_day BOOLEAN := COALESCE(p_half_day, FALSE);
  v_reason TEXT := NULLIF(BTRIM(COALESCE(p_reason, '')), '');
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;
  IF p_business_id IS NULL OR p_leave_type_id IS NULL THEN
    RAISE EXCEPTION 'Choose a business and leave type' USING ERRCODE = '22023';
  END IF;
  IF p_start_date IS NULL OR p_end_date IS NULL OR p_end_date < p_start_date THEN
    RAISE EXCEPTION 'Choose a valid leave date range' USING ERRCODE = '22023';
  END IF;
  IF EXTRACT(YEAR FROM p_start_date) <> EXTRACT(YEAR FROM p_end_date) THEN
    RAISE EXCEPTION 'Split leave requests across calendar years' USING ERRCODE = '22023';
  END IF;
  IF v_half_day AND p_start_date <> p_end_date THEN
    RAISE EXCEPTION 'A half-day request must cover one calendar day' USING ERRCODE = '22023';
  END IF;
  IF v_half_day AND (p_half_day_period IS NULL OR p_half_day_period NOT IN ('morning', 'afternoon')) THEN
    RAISE EXCEPTION 'Choose morning or afternoon for a half-day request' USING ERRCODE = '22023';
  END IF;
  IF NOT v_half_day AND p_half_day_period IS NOT NULL THEN
    RAISE EXCEPTION 'A half-day period is only valid for a half-day request' USING ERRCODE = '22023';
  END IF;
  IF v_reason IS NOT NULL AND LENGTH(v_reason) > 1000 THEN
    RAISE EXCEPTION 'Leave reason cannot exceed 1000 characters' USING ERRCODE = '22023';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, TRUE) = TRUE
    AND COALESCE(s.is_active, TRUE) = TRUE
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Active membership in the selected business is required' USING ERRCODE = '42501';
  END IF;

  SELECT lt.* INTO v_leave_type
  FROM public.leave_types lt
  WHERE lt.id = p_leave_type_id
    AND lt.business_id = p_business_id
    AND COALESCE(lt.is_active, TRUE) = TRUE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'The selected leave type is not active in this business' USING ERRCODE = '42501';
  END IF;

  v_days := CASE WHEN v_half_day THEN 0.5 ELSE (p_end_date - p_start_date + 1)::NUMERIC END;
  IF v_days <= 0 OR v_days > 366 THEN
    RAISE EXCEPTION 'Leave duration must be between 0.5 and 366 days' USING ERRCODE = '22023';
  END IF;

  -- Serialize all submissions by this employee before checking overlaps and
  -- updating the balance, including concurrent requests for different types.
  PERFORM pg_advisory_xact_lock(hashtext(v_actor_id::TEXT), 0);
  IF EXISTS (
    SELECT 1 FROM public.leave_requests lr
    WHERE lr.staff_id = v_actor_id
      AND lr.status IN ('pending', 'approved')
      AND daterange(lr.start_date, lr.end_date, '[]') && daterange(p_start_date, p_end_date, '[]')
  ) THEN
    RAISE EXCEPTION 'These dates overlap an existing pending or approved leave request' USING ERRCODE = '22023';
  END IF;

  INSERT INTO public.leave_balances (
    staff_id, leave_type_id, year, total_days, used_days, pending_days
  ) VALUES (
    v_actor_id, p_leave_type_id, EXTRACT(YEAR FROM p_start_date)::INTEGER,
    COALESCE(v_leave_type.days_per_year, 0), 0, 0
  )
  ON CONFLICT (staff_id, leave_type_id, year) DO NOTHING;

  SELECT lb.* INTO v_balance
  FROM public.leave_balances lb
  WHERE lb.staff_id = v_actor_id
    AND lb.leave_type_id = p_leave_type_id
    AND lb.year = EXTRACT(YEAR FROM p_start_date)::INTEGER
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Leave balance could not be initialized for this leave type';
  END IF;

  v_total_days := COALESCE(NULLIF(v_balance.total_days, 0), v_leave_type.days_per_year, 0);
  IF v_leave_type.days_per_year IS NOT NULL
     AND v_total_days - COALESCE(v_balance.used_days, 0) - COALESCE(v_balance.pending_days, 0) < v_days THEN
    RAISE EXCEPTION 'Insufficient available leave balance for this request' USING ERRCODE = '22023';
  END IF;

  v_pending_days := COALESCE(v_balance.pending_days, 0) + v_days;
  UPDATE public.leave_balances
  SET total_days = v_total_days,
      pending_days = v_pending_days,
      updated_at = NOW()
  WHERE id = v_balance.id;

  INSERT INTO public.leave_requests (
    business_id, staff_id, leave_type_id, start_date, end_date,
    total_days, half_day, half_day_period, reason, status
  ) VALUES (
    p_business_id, v_actor_id, p_leave_type_id, p_start_date, p_end_date,
    v_days, v_half_day, CASE WHEN v_half_day THEN p_half_day_period ELSE NULL END,
    v_reason, 'pending'
  ) RETURNING id INTO v_request_id;

  INSERT INTO public.leave_request_history (
    leave_request_id, action, actor_id, comment
  ) VALUES (v_request_id, 'submitted', v_actor_id, v_reason);

  RETURN QUERY SELECT v_request_id, 'pending'::TEXT, v_days, v_pending_days;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, BOOLEAN, TEXT, TEXT)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_leave_request(UUID, UUID, DATE, DATE, BOOLEAN, TEXT, TEXT)
  TO authenticated;

-- Client writes must use the atomic submission/decision workflows.
REVOKE INSERT, UPDATE, DELETE ON public.leave_requests FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.leave_balances FROM PUBLIC, anon, authenticated;

-- Leave reasons and dates are employee-sensitive. A claimant sees their own
-- requests; only active finance/people approvers see the business-wide queue.
DROP POLICY IF EXISTS "Leave requests same business" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff can view own leave requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Staff access own leave_requests" ON public.leave_requests;
DROP POLICY IF EXISTS "Admins can manage all leave requests" ON public.leave_requests;
CREATE POLICY leave_requests_select_claimant_or_manager
  ON public.leave_requests FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM public.staff claimant
      WHERE claimant.id = leave_requests.staff_id
        AND claimant.user_id = auth.uid()
        AND COALESCE(claimant.active, TRUE) = TRUE
        AND COALESCE(claimant.is_active, TRUE) = TRUE
    )
    OR EXISTS (
      SELECT 1 FROM public.staff approver
      WHERE approver.user_id = auth.uid()
        AND approver.business_id = leave_requests.business_id
        AND approver.role IN ('owner', 'admin', 'manager')
        AND COALESCE(approver.active, TRUE) = TRUE
        AND COALESCE(approver.is_active, TRUE) = TRUE
    )
  );

CREATE OR REPLACE FUNCTION public.convert_accepted_quote_to_invoice(p_quote_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_actor public.staff%ROWTYPE;
  v_quote public.quotes%ROWTYPE;
  v_invoice_id UUID;
  v_invoice_number TEXT;
  v_item JSONB;
  v_line_count INTEGER := 0;
  v_quantity NUMERIC;
  v_unit_price NUMERIC;
  v_line_total NUMERIC;
  v_subtotal NUMERIC := 0;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'authentication required' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_quote
  FROM public.quotes
  WHERE id = p_quote_id
  FOR UPDATE;

  IF v_quote.id IS NULL THEN
    RAISE EXCEPTION 'quote not found in active business' USING ERRCODE = '42501';
  END IF;

  -- Resolve the caller in the quote's tenant; a user's first membership row
  -- may belong to a different business.
  SELECT * INTO v_actor
  FROM public.staff
  WHERE user_id = auth.uid()
    AND business_id = v_quote.business_id
    AND COALESCE(is_active, TRUE) = TRUE
    AND COALESCE(active, TRUE) = TRUE
  LIMIT 1;

  IF v_actor.id IS NULL THEN
    RAISE EXCEPTION 'active staff membership required in the quote business' USING ERRCODE = '42501';
  END IF;

  IF v_quote.business_id IS DISTINCT FROM v_actor.business_id THEN
    RAISE EXCEPTION 'quote not found in active business' USING ERRCODE = '42501';
  END IF;

  IF v_quote.status <> 'accepted' THEN
    RAISE EXCEPTION 'only an accepted quote can be converted' USING ERRCODE = '22023';
  END IF;

  IF v_quote.items IS NULL
     OR jsonb_typeof(v_quote.items) IS DISTINCT FROM 'array'
     OR jsonb_array_length(v_quote.items) = 0 THEN
    RAISE EXCEPTION 'quote must contain at least one line item' USING ERRCODE = '22023';
  END IF;

  IF COALESCE(v_quote.vat_amount, 0) < 0 THEN
    RAISE EXCEPTION 'quote tax cannot be negative' USING ERRCODE = '22023';
  END IF;

  IF v_quote.deal_id IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.deals d
    WHERE d.id = v_quote.deal_id AND d.business_id = v_actor.business_id
  ) THEN
    RAISE EXCEPTION 'quote deal reference is outside the active business' USING ERRCODE = '42501';
  END IF;

  v_invoice_number := 'INV-' || to_char(NOW(), 'YYYYMMDD') || '-' ||
    upper(substr(replace(gen_random_uuid()::TEXT, '-', ''), 1, 8));

  INSERT INTO public.invoices (
    business_id, invoice_number, client_name, client_email,
    subtotal, tax, total, status, deal_id
  ) VALUES (
    v_quote.business_id, v_invoice_number, v_quote.client_name, v_quote.client_email,
    COALESCE(v_quote.subtotal, 0), COALESCE(v_quote.vat_amount, 0),
    COALESCE(v_quote.total, 0), 'draft', v_quote.deal_id
  )
  RETURNING id INTO v_invoice_id;

  FOR v_item IN SELECT value FROM jsonb_array_elements(v_quote.items)
  LOOP
    v_quantity := NULLIF(v_item->>'quantity', '')::NUMERIC;
    v_unit_price := NULLIF(v_item->>'unit_price', '')::NUMERIC;

    IF v_quantity IS NULL OR v_quantity <= 0 OR v_quantity <> trunc(v_quantity)
       OR v_unit_price IS NULL OR v_unit_price < 0 THEN
      RAISE EXCEPTION 'quote contains an invalid line item' USING ERRCODE = '22023';
    END IF;

    v_line_total := round(v_quantity * v_unit_price, 2);
    v_subtotal := v_subtotal + v_line_total;

    INSERT INTO public.invoice_items (
      invoice_id, description, quantity, unit_price, total
    ) VALUES (
      v_invoice_id,
      COALESCE(NULLIF(v_item->>'description', ''), 'Item'),
      v_quantity,
      v_unit_price,
      v_line_total
    );

    v_line_count := v_line_count + 1;
  END LOOP;

  -- Re-derive invoice subtotal and total from persisted line inputs rather
  -- than trusting the client-side quote totals during conversion.
  UPDATE public.invoices
  SET subtotal = v_subtotal,
      total = v_subtotal + COALESCE(v_quote.vat_amount, 0)
  WHERE id = v_invoice_id;

  UPDATE public.quotes
  SET status = 'converted', updated_at = NOW()
  WHERE id = v_quote.id AND status = 'accepted';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'quote changed during conversion' USING ERRCODE = '40001';
  END IF;

  RETURN jsonb_build_object(
    'invoice_id', v_invoice_id,
    'invoice_number', v_invoice_number,
    'line_count', v_line_count,
    'subtotal', v_subtotal,
    'tax', COALESCE(v_quote.vat_amount, 0),
    'total', v_subtotal + COALESCE(v_quote.vat_amount, 0)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.convert_accepted_quote_to_invoice(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.convert_accepted_quote_to_invoice(UUID) TO authenticated;

-- This legacy SECURITY DEFINER helper is an implementation detail of the
-- guarded leave-decision RPC. Clients must not mutate leave balances directly.
REVOKE ALL ON FUNCTION public.update_leave_balance(UUID, UUID, NUMERIC, TEXT)
  FROM PUBLIC, anon, authenticated;
