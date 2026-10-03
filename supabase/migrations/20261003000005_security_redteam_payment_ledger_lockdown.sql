-- SECURITY RED TEAM — payment ledger mutation boundary
CREATE OR REPLACE FUNCTION public.record_manual_payment(
  p_type TEXT, p_amount NUMERIC, p_method TEXT DEFAULT 'bank_transfer',
  p_reference TEXT DEFAULT NULL, p_description TEXT DEFAULT NULL,
  p_category TEXT DEFAULT NULL, p_invoice_id UUID DEFAULT NULL,
  p_invoice_number TEXT DEFAULT NULL, p_client_name TEXT DEFAULT NULL,
  p_date DATE DEFAULT CURRENT_DATE, p_notes TEXT DEFAULT NULL,
  p_currency TEXT DEFAULT 'NGN'
) RETURNS JSONB
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE v_staff RECORD; v_payment_id UUID; v_ref TEXT;
BEGIN
  SELECT * INTO v_staff FROM public.get_current_staff();
  IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
  IF p_type NOT IN ('income','expense') THEN RETURN jsonb_build_object('ok',false,'error','INVALID_TYPE'); END IF;
  IF p_amount IS NULL OR p_amount <= 0 OR p_amount > 999999999999 THEN RETURN jsonb_build_object('ok',false,'error','INVALID_AMOUNT'); END IF;
  IF COALESCE(btrim(p_description),'')='' THEN RETURN jsonb_build_object('ok',false,'error','DESCRIPTION_REQUIRED'); END IF;
  v_ref:=NULLIF(btrim(p_reference),'');
  IF v_ref IS NOT NULL AND EXISTS (SELECT 1 FROM public.payments WHERE business_id=v_staff.business_id AND reference=v_ref) THEN
    RETURN jsonb_build_object('ok',false,'error','PAYMENT_REFERENCE_EXISTS');
  END IF;
  IF p_invoice_id IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.invoices i WHERE i.id=p_invoice_id AND i.business_id=v_staff.business_id) THEN
    RETURN jsonb_build_object('ok',false,'error','INVOICE_NOT_FOUND');
  END IF;
  INSERT INTO public.payments(business_id,staff_id,type,payment_type,amount,method,reference,description,category,invoice_id,invoice_number,client_name,date,notes,status,provider,provider_reference,allocation_status,currency)
  VALUES(v_staff.business_id,v_staff.id,p_type,CASE WHEN p_type='income' THEN 'receive' ELSE 'pay' END,p_amount,COALESCE(NULLIF(btrim(p_method),''),'bank_transfer'),v_ref,btrim(p_description),NULLIF(btrim(p_category),''),p_invoice_id,NULLIF(btrim(p_invoice_number),''),NULLIF(btrim(p_client_name),''),COALESCE(p_date,CURRENT_DATE),NULLIF(btrim(p_notes),''),'pending',NULL,NULL,'unallocated',COALESCE(NULLIF(btrim(p_currency),''),'NGN'))
  RETURNING id INTO v_payment_id;
  RETURN jsonb_build_object('ok',true,'payment_id',v_payment_id);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'record_manual_payment failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED'); END; $$;
REVOKE EXECUTE ON FUNCTION public.record_manual_payment(TEXT,NUMERIC,TEXT,TEXT,TEXT,TEXT,UUID,TEXT,TEXT,DATE,TEXT,TEXT) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.record_manual_payment(TEXT,NUMERIC,TEXT,TEXT,TEXT,TEXT,UUID,TEXT,TEXT,DATE,TEXT,TEXT) TO authenticated;
REVOKE INSERT,UPDATE,DELETE ON TABLE public.payments FROM authenticated;
REVOKE ALL ON TABLE public.payments FROM anon;
GRANT SELECT ON TABLE public.payments TO authenticated;
GRANT ALL ON TABLE public.payments TO service_role;
COMMENT ON TABLE public.payments IS 'Financial ledger. Authenticated clients are read-only; manual entries use record_manual_payment and trusted provider workflows use service_role.';