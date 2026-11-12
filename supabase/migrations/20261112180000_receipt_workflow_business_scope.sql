-- Receipt RPCs must bind the caller to the receipt's explicit business.
-- Upload creation receives an explicit workspace because no target row exists yet.
DROP FUNCTION IF EXISTS public.create_receipt_upload_path(text);
CREATE OR REPLACE FUNCTION public.create_receipt_upload_path(
  p_filename text,
  p_business_id uuid
)
RETURNS TABLE(p_receipt_id uuid, p_storage_path text)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_staff public.staff%ROWTYPE;
  v_receipt_id uuid;
  v_path text;
  v_ext text;
BEGIN
  IF auth.uid() IS NULL OR p_business_id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = p_business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE = '42501';
  END IF;

  v_ext := lower(COALESCE(NULLIF(split_part(p_filename, '.', -1), ''), 'jpg'));
  IF v_ext NOT IN ('jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp') THEN
    RAISE EXCEPTION 'Unsupported file type. Use a receipt image (jpg/png/webp).'
      USING ERRCODE = '23514';
  END IF;

  v_receipt_id := gen_random_uuid();
  v_path := p_business_id::text || '/' || v_receipt_id::text || '.' || v_ext;

  INSERT INTO public.receipt_documents
    (id, business_id, uploaded_by, storage_path, original_filename, status)
  VALUES
    (v_receipt_id, p_business_id, v_staff.id, v_path, p_filename, 'uploaded');

  RETURN QUERY SELECT v_receipt_id, v_path;
END;
$$;

REVOKE ALL ON FUNCTION public.create_receipt_upload_path(text,uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_receipt_upload_path(text,uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.finalize_receipt_extraction(
  p_receipt_id uuid,
  p_raw_text text,
  p_fields jsonb
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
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
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.receipt_documents SET
    status = 'extracted',
    raw_text = p_raw_text,
    vendor = NULLIF(p_fields->>'vendor', ''),
    receipt_number = NULLIF(p_fields->>'receipt_number', ''),
    receipt_date = NULLIF(p_fields->>'receipt_date', '')::date,
    currency = COALESCE(NULLIF(p_fields->>'currency', ''), 'NGN'),
    subtotal = NULLIF(p_fields->>'subtotal', '')::numeric,
    tax = NULLIF(p_fields->>'tax', '')::numeric,
    discount = NULLIF(p_fields->>'discount', '')::numeric,
    total = NULLIF(p_fields->>'total', '')::numeric,
    payment_method = NULLIF(p_fields->>'payment_method', ''),
    category = NULLIF(p_fields->>'category', ''),
    expense_account = NULLIF(p_fields->>'expense_account', ''),
    line_items = COALESCE(p_fields->'line_items', '[]'::jsonb),
    field_confidence = COALESCE(p_fields->'field_confidence', '{}'::jsonb),
    overall_confidence = NULLIF(p_fields->>'overall_confidence', '')::numeric
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id
    AND status IN ('uploaded', 'processing', 'extracted');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;
  RETURN TRUE;
END;
$$;

CREATE OR REPLACE FUNCTION public.confirm_receipt(p_receipt_id uuid)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
AS $$
DECLARE
  v_receipt public.receipt_documents%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_entry_id uuid;
BEGIN
  SELECT * INTO v_receipt
  FROM public.receipt_documents
  WHERE id = p_receipt_id
  FOR UPDATE;

  IF v_receipt.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found.' USING ERRCODE = 'P0002';
  END IF;

  IF v_receipt.status = 'confirmed' AND v_receipt.linked_transaction_id IS NOT NULL THEN
    RETURN v_receipt.linked_transaction_id;
  END IF;

  IF v_receipt.status <> 'extracted' THEN
    RAISE EXCEPTION 'Receipt must be extracted before confirmation.' USING ERRCODE = '23514';
  END IF;

  IF v_receipt.total IS NULL OR v_receipt.total <= 0 THEN
    RAISE EXCEPTION 'A receipt needs a total amount before it can be confirmed.' USING ERRCODE = '23514';
  END IF;

  INSERT INTO public.cashflow_entries
    (business_id, type, category, amount, description, date, staff_id)
  VALUES (
    v_receipt.business_id,
    'expense',
    COALESCE(v_receipt.category, 'operations'),
    v_receipt.total,
    COALESCE('Receipt: ' || v_receipt.vendor,
      'Receipt ' || COALESCE(v_receipt.receipt_number, p_receipt_id::text)),
    COALESCE(v_receipt.receipt_date, CURRENT_DATE),
    v_staff.id
  )
  RETURNING id INTO v_entry_id;

  UPDATE public.receipt_documents
  SET status = 'confirmed',
      linked_transaction_id = v_entry_id,
      confirmed_by = v_staff.id,
      confirmed_at = now()
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id;

  RETURN v_entry_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_receipt(p_receipt_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO public, pg_temp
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
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;

  SELECT * INTO v_staff
  FROM public.staff s
  WHERE s.user_id = auth.uid()
    AND s.business_id = v_receipt.business_id
    AND COALESCE(s.is_active, true)
    AND COALESCE(s.active, true)
  LIMIT 1;

  IF v_staff.id IS NULL THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;

  UPDATE public.receipt_documents
  SET status = 'rejected'
  WHERE id = p_receipt_id
    AND business_id = v_receipt.business_id
    AND status IN ('uploaded', 'processing', 'extracted');

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Receipt not found or already confirmed.' USING ERRCODE = 'P0002';
  END IF;
  RETURN TRUE;
END;
$$;

REVOKE ALL ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.confirm_receipt(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_receipt(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finalize_receipt_extraction(uuid,text,jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.confirm_receipt(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_receipt(uuid) TO authenticated;
