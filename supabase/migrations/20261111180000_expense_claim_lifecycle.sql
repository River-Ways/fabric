-- Complete the pending expense-claim lifecycle without allowing silent edits.
-- Receipt links are evidence references, not verified uploads or proof of payment.

ALTER TABLE public.expense_claim_actions
  DROP CONSTRAINT IF EXISTS expense_claim_actions_decision_check;
ALTER TABLE public.expense_claim_actions
  ADD CONSTRAINT expense_claim_actions_decision_check
  CHECK (decision IN ('approved', 'rejected', 'receipt_added', 'cancelled'));

CREATE OR REPLACE FUNCTION public.attach_expense_claim_receipts(
  p_claim_id UUID,
  p_receipt_urls TEXT[]
)
RETURNS TABLE (claim_id UUID, receipt_count INTEGER)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
  v_new_urls TEXT[];
  v_existing TEXT[];
  v_merged TEXT[];
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expense claim not found'; END IF;
  IF v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Receipts can only be added while the claim is pending';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.id = v_claim.staff_id
    AND s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Only the active claimant can add receipt links';
  END IF;

  SELECT COALESCE(array_agg(DISTINCT BTRIM(u.url)), '{}'::TEXT[])
  INTO v_new_urls
  FROM unnest(COALESCE(p_receipt_urls, '{}'::TEXT[])) AS u(url)
  WHERE BTRIM(COALESCE(u.url, '')) <> '';
  IF cardinality(v_new_urls) = 0 THEN RAISE EXCEPTION 'Add at least one receipt link'; END IF;
  IF cardinality(v_new_urls) > 10 THEN RAISE EXCEPTION 'Add no more than 10 receipt links at a time'; END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(v_new_urls) AS u(url)
    WHERE LENGTH(url) > 2048 OR url !~* '^https://[^[:space:]]+$'
  ) THEN RAISE EXCEPTION 'Receipt links must be valid-length HTTPS URLs'; END IF;

  v_existing := COALESCE(v_claim.receipt_urls, '{}'::TEXT[]);
  SELECT COALESCE(array_agg(url ORDER BY first_position), '{}'::TEXT[])
  INTO v_merged
  FROM (
    SELECT BTRIM(value) AS url, MIN(position) AS first_position
    FROM unnest(v_existing || v_new_urls) WITH ORDINALITY AS item(value, position)
    GROUP BY BTRIM(value)
  ) AS deduplicated;
  IF cardinality(v_merged) > 10 THEN RAISE EXCEPTION 'A claim can contain no more than 10 receipt links'; END IF;
  IF v_merged = v_existing THEN RAISE EXCEPTION 'These receipt links are already attached'; END IF;

  UPDATE public.expense_claims SET receipt_urls = v_merged WHERE id = v_claim.id;
  INSERT INTO public.expense_claim_actions (
    claim_id, business_id, claimant_staff_id, actor_id, previous_status, decision, reason
  ) VALUES (
    v_claim.id, v_claim.business_id, v_claim.staff_id, v_actor_id, v_claim.status,
    'receipt_added', 'Claimant attached receipt link(s)'
  );
  RETURN QUERY SELECT v_claim.id, cardinality(v_merged);
END;
$$;

CREATE OR REPLACE FUNCTION public.cancel_expense_claim(
  p_claim_id UUID,
  p_reason TEXT
)
RETURNS TABLE (claim_id UUID, status TEXT, cancelled_at TIMESTAMPTZ)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
  v_reason TEXT := NULLIF(BTRIM(COALESCE(p_reason, '')), '');
  v_cancelled_at TIMESTAMPTZ := now();
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF v_reason IS NULL OR LENGTH(v_reason) < 3 OR LENGTH(v_reason) > 500 THEN
    RAISE EXCEPTION 'Cancellation reason must contain 3 to 500 characters';
  END IF;

  SELECT ec.* INTO v_claim
  FROM public.expense_claims ec
  WHERE ec.id = p_claim_id
  FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expense claim not found'; END IF;
  IF v_claim.status <> 'pending' THEN
    RAISE EXCEPTION 'Only pending expense claims can be cancelled';
  END IF;

  SELECT s.id INTO v_actor_id
  FROM public.staff s
  WHERE s.id = v_claim.staff_id
    AND s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN
    RAISE EXCEPTION 'Only the active claimant can cancel this expense claim';
  END IF;

  UPDATE public.expense_claims SET status = 'cancelled' WHERE id = v_claim.id;
  INSERT INTO public.expense_claim_actions (
    claim_id, business_id, claimant_staff_id, actor_id, previous_status, decision, reason, created_at
  ) VALUES (
    v_claim.id, v_claim.business_id, v_claim.staff_id, v_actor_id, v_claim.status,
    'cancelled', v_reason, v_cancelled_at
  );
  RETURN QUERY SELECT v_claim.id, 'cancelled'::TEXT, v_cancelled_at;
END;
$$;

-- A category that requires receipts cannot be approved without at least one
-- attached link. The link remains an external reference, not verified evidence.
CREATE OR REPLACE FUNCTION public.decide_expense_claim(
  p_claim_id UUID,
  p_decision TEXT,
  p_reason TEXT DEFAULT NULL
)
RETURNS TABLE (claim_id UUID, status TEXT, decided_by UUID, decided_at TIMESTAMPTZ)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_actor_id UUID;
  v_actor_role TEXT;
  v_reason TEXT;
  v_decided_at TIMESTAMPTZ := now();
  v_requires_receipt BOOLEAN := false;
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_decision IS NULL OR p_decision NOT IN ('approve', 'reject') THEN RAISE EXCEPTION 'Decision must be approve or reject'; END IF;
  v_reason := NULLIF(BTRIM(COALESCE(p_reason, '')), '');
  IF p_decision = 'reject' AND v_reason IS NULL THEN RAISE EXCEPTION 'A rejection reason is required'; END IF;

  SELECT ec.* INTO v_claim FROM public.expense_claims ec WHERE ec.id = p_claim_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Expense claim not found'; END IF;
  IF v_claim.status <> 'pending' THEN RAISE EXCEPTION 'Expense claim is no longer pending'; END IF;

  SELECT s.id, s.role INTO v_actor_id, v_actor_role
  FROM public.staff s
  WHERE s.user_id = auth.uid() AND s.business_id = v_claim.business_id
    AND COALESCE(s.active, true) = true AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_actor_id IS NULL THEN RAISE EXCEPTION 'You are not an active member of this expense-claim business'; END IF;
  IF COALESCE(v_actor_role, '') NOT IN ('owner', 'admin', 'manager') THEN
    RAISE EXCEPTION 'Only an owner, admin, or manager can decide expense claims';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.staff claimant
    WHERE claimant.id = v_claim.staff_id AND claimant.user_id = auth.uid()
  ) THEN RAISE EXCEPTION 'You cannot approve or reject your own expense claim'; END IF;

  SELECT COALESCE(ec.requires_receipt, false) INTO v_requires_receipt
  FROM public.expense_categories ec
  WHERE ec.id = v_claim.category_id AND ec.business_id = v_claim.business_id;
  IF p_decision = 'approve' AND v_requires_receipt
     AND cardinality(COALESCE(v_claim.receipt_urls, '{}'::TEXT[])) = 0 THEN
    RAISE EXCEPTION 'A receipt link is required before this claim can be approved';
  END IF;

  INSERT INTO public.expense_claim_actions (
    claim_id, business_id, claimant_staff_id, actor_id, previous_status, decision, reason, created_at
  ) VALUES (
    v_claim.id, v_claim.business_id, v_claim.staff_id, v_actor_id, v_claim.status,
    CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
    v_reason, v_decided_at
  );
  UPDATE public.expense_claims
  SET status = CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
      approved_by = v_actor_id, approved_at = v_decided_at,
      rejection_reason = CASE WHEN p_decision = 'reject' THEN v_reason ELSE NULL END
  WHERE id = v_claim.id;
  RETURN QUERY SELECT v_claim.id,
    CASE p_decision WHEN 'approve' THEN 'approved' ELSE 'rejected' END,
    v_actor_id, v_decided_at;
END;
$$;

REVOKE ALL ON FUNCTION public.attach_expense_claim_receipts(UUID, TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.attach_expense_claim_receipts(UUID, TEXT[]) TO authenticated;
REVOKE ALL ON FUNCTION public.cancel_expense_claim(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_expense_claim(UUID, TEXT) TO authenticated;
REVOKE ALL ON FUNCTION public.decide_expense_claim(UUID, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.decide_expense_claim(UUID, TEXT, TEXT) TO authenticated;
