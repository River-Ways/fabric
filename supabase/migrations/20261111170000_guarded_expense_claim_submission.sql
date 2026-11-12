-- Expense-claim submission is a guarded, tenant-scoped operation.
CREATE OR REPLACE FUNCTION public.submit_expense_claim(
  p_business_id UUID,
  p_category_id UUID,
  p_amount NUMERIC,
  p_currency TEXT,
  p_description TEXT,
  p_expense_date DATE,
  p_receipt_urls TEXT[] DEFAULT '{}'::TEXT[]
)
RETURNS TABLE (claim_id UUID, status TEXT, requires_receipt BOOLEAN)
LANGUAGE plpgsql SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_staff_id UUID;
  v_category public.expense_categories%ROWTYPE;
  v_claim_id UUID;
  v_currency TEXT := UPPER(BTRIM(COALESCE(p_currency, '')));
  v_description TEXT := BTRIM(COALESCE(p_description, ''));
  v_receipts TEXT[];
BEGIN
  IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 9999999999999.99 THEN
    RAISE EXCEPTION 'Enter an amount greater than zero and within the supported limit';
  END IF;
  IF v_currency !~ '^[A-Z]{3}$' THEN RAISE EXCEPTION 'Currency must be a three-letter currency code'; END IF;
  IF LENGTH(v_description) < 3 OR LENGTH(v_description) > 2000 THEN
    RAISE EXCEPTION 'Description must contain 3 to 2000 characters';
  END IF;
  IF p_expense_date IS NULL OR p_expense_date > CURRENT_DATE THEN
    RAISE EXCEPTION 'Expense date is required and cannot be in the future';
  END IF;

  SELECT s.id INTO v_staff_id
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.active, true) = true
    AND COALESCE(s.is_active, true) = true
  LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Active membership in this expense business is required'; END IF;

  SELECT ec.* INTO v_category
  FROM public.expense_categories ec
  WHERE ec.id = p_category_id
    AND ec.business_id = p_business_id
    AND COALESCE(ec.is_active, true) = true;
  IF NOT FOUND THEN RAISE EXCEPTION 'Choose an active expense category in this business'; END IF;
  IF v_category.max_amount IS NOT NULL AND p_amount > v_category.max_amount THEN
    RAISE EXCEPTION 'Amount exceeds this category''s limit';
  END IF;

  SELECT COALESCE(array_agg(BTRIM(u.url)), '{}'::TEXT[])
  INTO v_receipts
  FROM unnest(COALESCE(p_receipt_urls, '{}'::TEXT[])) AS u(url)
  WHERE BTRIM(COALESCE(u.url, '')) <> '';
  IF v_category.requires_receipt AND cardinality(v_receipts) = 0 THEN
    RAISE EXCEPTION 'This expense category requires at least one receipt link';
  END IF;
  IF EXISTS (SELECT 1 FROM unnest(v_receipts) AS u(url) WHERE url !~* '^https://[^[:space:]]+$') THEN
    RAISE EXCEPTION 'Receipt links must use HTTPS';
  END IF;

  v_claim_id := gen_random_uuid();
  INSERT INTO public.expense_claims (
    id, business_id, staff_id, category_id, amount, currency,
    description, expense_date, status, receipt_urls
  ) VALUES (
    v_claim_id, p_business_id, v_staff_id, p_category_id, p_amount,
    v_currency, v_description, p_expense_date, 'pending', v_receipts
  );
  RETURN QUERY SELECT v_claim_id, 'pending'::TEXT, COALESCE(v_category.requires_receipt, false);
END;
$$;
REVOKE ALL ON FUNCTION public.submit_expense_claim(UUID, UUID, NUMERIC, TEXT, TEXT, DATE, TEXT[])
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_expense_claim(UUID, UUID, NUMERIC, TEXT, TEXT, DATE, TEXT[])
  TO authenticated;
REVOKE INSERT ON public.expense_claims FROM PUBLIC, anon, authenticated;
