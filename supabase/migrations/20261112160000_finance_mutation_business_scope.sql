-- Finance mutations must bind active caller authority to the tenant owning the target row.
-- Preserve the established approval and OCR write contracts; only actor resolution changes.
CREATE OR REPLACE FUNCTION public.approve_expense_claim(
  p_claim_id uuid,
  p_approved_by uuid,
  p_comments text DEFAULT NULL
)
RETURNS public.expense_claims
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $$
DECLARE
  v_claim public.expense_claims%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_claim
  FROM public.expense_claims
  WHERE id = p_claim_id
  FOR UPDATE;

  IF v_claim.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  -- expense_claims has its own business_id; do not infer tenant through the
  -- claimant's mutable staff relationship.
  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_claim.business_id
    AND s.is_active IS TRUE
    AND s.active IS TRUE
  LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role IS NULL OR v_staff.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_staff.id
     OR NOT EXISTS (
       SELECT 1 FROM public.staff claimant
       WHERE claimant.id = v_claim.staff_id
         AND claimant.business_id = v_claim.business_id
     ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  -- Preserve the existing approval state transition and audit columns.
  UPDATE public.expense_claims
  SET status = 'approved',
      approved_by = v_staff.id,
      approved_at = now(),
      approver_comments = p_comments,
      updated_at = now()
  WHERE id = p_claim_id;

  RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id = p_claim_id);
END;
$$;

CREATE OR REPLACE FUNCTION public.finalize_receipt_extraction(
  p_receipt_id uuid,
  p_raw_text text,
  p_fields jsonb
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public','extensions','auth','pg_temp'
AS $$
DECLARE
  v_receipt public.receipt_documents%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_receipt
  FROM public.receipt_documents
  WHERE id = p_receipt_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.'
      USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND s.is_active IS TRUE
    AND s.active IS TRUE
  LIMIT 1;

  -- Keep missing and cross-tenant receipt IDs indistinguishable.
  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.'
      USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.receipt_documents
  SET status = 'extracted',
      raw_text = p_raw_text,
      vendor = NULLIF(p_fields->>'vendor',''),
      receipt_number = NULLIF(p_fields->>'receipt_number',''),
      receipt_date = NULLIF(p_fields->>'receipt_date','')::date,
      currency = COALESCE(NULLIF(p_fields->>'currency',''),'NGN'),
      subtotal = NULLIF(p_fields->>'subtotal','')::numeric,
      tax = NULLIF(p_fields->>'tax','')::numeric,
      discount = NULLIF(p_fields->>'discount','')::numeric,
      total = NULLIF(p_fields->>'total','')::numeric,
      payment_method = NULLIF(p_fields->>'payment_method',''),
      category = NULLIF(p_fields->>'category',''),
      expense_account = NULLIF(p_fields->>'expense_account',''),
      line_items = COALESCE(p_fields->'line_items','[]'::jsonb),
      field_confidence = COALESCE(p_fields->'field_confidence','{}'::jsonb),
      overall_confidence = NULLIF(p_fields->>'overall_confidence','')::numeric
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id
    AND status IN ('uploaded','processing','extracted');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.'
      USING ERRCODE = 'P0002';
  END IF;

  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.approve_expense_claim(uuid,uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.approve_expense_claim(uuid,uuid,text) TO authenticated;
REVOKE ALL ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) TO authenticated;
