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

  IF p_decision = 'reject' AND NULLIF(BTRIM(p_rejection_reason), '') IS NULL THEN
    RAISE EXCEPTION 'a rejection reason is required' USING ERRCODE = '22023';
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
    AND COALESCE(is_active, active, TRUE)
  LIMIT 1;

  IF v_actor.id IS NULL OR COALESCE(v_actor.role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'not authorized to decide leave requests' USING ERRCODE = '42501';
  END IF;

  IF v_target_business IS DISTINCT FROM v_actor.business_id
     OR v_leave_business IS DISTINCT FROM v_actor.business_id THEN
    RAISE EXCEPTION 'leave request is outside the active business' USING ERRCODE = '42501';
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
    CASE WHEN p_decision = 'reject' THEN BTRIM(p_rejection_reason) ELSE NULL END
  );
END;
$$;

REVOKE ALL ON FUNCTION public.decide_leave_request(UUID, TEXT, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.decide_leave_request(UUID, TEXT, TEXT) TO authenticated;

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
    AND COALESCE(is_active, active, TRUE)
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
