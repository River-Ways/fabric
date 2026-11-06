-- AVZ-29 Option A — ROLLBACK ARTIFACT
-- Captured from LIVE via pg_get_functiondef on 2026-11-06.
-- Restores the exact pre-change state of every object Option A touches.
-- NOT to be executed unless a rollback is required.
-- psql "$SUPABASE_DB_URL" -v ON_ERROR_STOP=1 -f AVZ-29_ROLLBACK_ARTIFACT.sql
-- Scope: three function bodies + two optional grant revocations.
-- No table, column, index, trigger, bucket or row is touched.


-- ===== create_invoice =====
CREATE OR REPLACE FUNCTION public.create_invoice(p_client_name text, p_items jsonb, p_vat_rate numeric DEFAULT 0, p_apply_wht boolean DEFAULT false, p_wht_rate numeric DEFAULT 0.05, p_client_email text DEFAULT NULL::text, p_client_address text DEFAULT NULL::text, p_job_reference text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_due_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_is_proforma boolean DEFAULT false, p_notes text DEFAULT NULL::text, p_currency text DEFAULT NULL::text, p_staff_id uuid DEFAULT NULL::uuid, p_business_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_staff RECORD; v_bid UUID; v_item JSONB;
  v_subtotal NUMERIC(12,2):=0; v_vat_amount NUMERIC(12,2):=0;
  v_wht_amount NUMERIC(12,2):=0; v_total NUMERIC(12,2):=0;
  v_invoice_id UUID; v_invoice_number TEXT; v_qty INT;
  v_unit_price NUMERIC(12,2); v_line_total NUMERIC(12,2);
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  SELECT * INTO v_staff FROM public.get_current_staff();
  IF NOT FOUND OR v_staff.business_id IS NULL THEN
    RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED');
  END IF;
  v_bid := COALESCE(p_business_id,v_staff.business_id);
  IF v_bid IS DISTINCT FROM v_staff.business_id THEN
    RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED');
  END IF;
  IF p_staff_id IS NOT NULL AND p_staff_id IS DISTINCT FROM v_staff.id THEN
    IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id=p_staff_id AND s.business_id=v_staff.business_id) THEN
      RETURN jsonb_build_object('ok',false,'error','STAFF_NOT_IN_BUSINESS');
    END IF;
  END IF;
  IF COALESCE(p_client_name,'')='' THEN RETURN jsonb_build_object('ok',false,'error','CLIENT_REQUIRED'); END IF;
  IF COALESCE(jsonb_array_length(p_items),0)=0 THEN RETURN jsonb_build_object('ok',false,'error','ITEMS_REQUIRED'); END IF;
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty:=COALESCE((v_item->>'quantity')::int,1);
    v_unit_price:=COALESCE((v_item->>'unit_price')::numeric,0);
    v_line_total:=GREATEST(v_qty*v_unit_price,0); v_subtotal:=v_subtotal+v_line_total;
  END LOOP;
  v_vat_amount:=ROUND(v_subtotal*COALESCE(p_vat_rate,0),2);
  v_wht_amount:=CASE WHEN p_apply_wht THEN ROUND(v_subtotal*COALESCE(p_wht_rate,0),2) ELSE 0 END;
  v_total:=v_subtotal+v_vat_amount;
  IF v_total<0 THEN RETURN jsonb_build_object('ok',false,'error','INVALID_TOTAL'); END IF;
  v_invoice_number:=COALESCE(p_invoice_number,'INV-'||to_char(NOW(),'YYMMDDHHMISS'));
  INSERT INTO public.invoices(business_id,invoice_number,client_name,client_email,client_address,job_reference,subtotal,vat_rate,vat_amount,wht_rate,wht_amount,total,amount_paid,balance,status,issue_date,due_date,is_proforma,notes,currency,staff_id)
  VALUES(v_bid,v_invoice_number,p_client_name,p_client_email,p_client_address,p_job_reference,v_subtotal,COALESCE(p_vat_rate,0),v_vat_amount,CASE WHEN p_apply_wht THEN COALESCE(p_wht_rate,0) ELSE 0 END,v_wht_amount,v_total,0,v_total,'draft',CURRENT_DATE,p_due_date,p_is_proforma,p_notes,p_currency,COALESCE(p_staff_id,v_staff.id))
  RETURNING id INTO v_invoice_id;
  FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
    v_qty:=COALESCE((v_item->>'quantity')::int,1); v_unit_price:=COALESCE((v_item->>'unit_price')::numeric,0); v_line_total:=GREATEST(v_qty*v_unit_price,0);
    INSERT INTO public.invoice_items(invoice_id,description,quantity,unit_price,total) VALUES(v_invoice_id,v_item->>'description',v_qty,v_unit_price,v_line_total);
  END LOOP;
  RETURN jsonb_build_object('ok',true,'invoice_id',v_invoice_id,'invoice_number',v_invoice_number,'subtotal',v_subtotal,'vat_amount',v_vat_amount,'wht_amount',v_wht_amount,'total',v_total,'balance',v_total);
EXCEPTION WHEN SQLSTATE '42501' THEN RAISE;
  WHEN OTHERS THEN
  RAISE NOTICE 'create_invoice failed: %',SQLERRM;
  RETURN jsonb_build_object('ok',false,'error','INVOICE_CREATE_FAILED');
END;
$function$
;

-- ===== record_invoice_payment =====
CREATE OR REPLACE FUNCTION public.record_invoice_payment(p_invoice_id uuid, p_amount numeric, p_payment_method text DEFAULT 'manual'::text, p_reference text DEFAULT NULL::text, p_business_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_staff RECORD; v_bid UUID; v_invoice RECORD; v_existing RECORD; v_new_paid NUMERIC(12,2); v_new_balance NUMERIC(12,2); v_new_status TEXT; v_payment_id UUID; v_method TEXT; v_ref TEXT;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
 SELECT * INTO v_staff FROM public.get_current_staff();
 IF NOT FOUND OR v_staff.business_id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 v_bid:=COALESCE(p_business_id,v_staff.business_id);
 IF v_bid IS DISTINCT FROM v_staff.business_id THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 IF p_amount IS NULL OR p_amount<=0 OR p_amount>999999999999.99 THEN RETURN jsonb_build_object('ok',false,'error','INVALID_AMOUNT'); END IF;
 v_method:=lower(btrim(COALESCE(p_payment_method,'manual')));
 IF v_method NOT IN ('manual','cash','bank_transfer','card','paystack','flutterwave','transfer','pos','other') THEN RETURN jsonb_build_object('ok',false,'error','INVALID_PAYMENT_METHOD'); END IF;
 v_ref:=nullif(left(btrim(COALESCE(p_reference,'')),255),'');
 SELECT * INTO v_invoice FROM public.invoices WHERE id=p_invoice_id AND business_id=v_bid FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','INVOICE_NOT_FOUND'); END IF;
 IF v_ref IS NOT NULL THEN
   SELECT * INTO v_existing FROM public.payments WHERE business_id=v_bid AND reference=v_ref ORDER BY created_at DESC LIMIT 1;
   IF FOUND THEN RETURN jsonb_build_object('ok',true,'already',true,'payment_id',v_existing.id,'amount',v_existing.amount); END IF;
 END IF;
 IF p_amount > GREATEST(v_invoice.total-COALESCE(v_invoice.amount_paid,0),0) THEN RETURN jsonb_build_object('ok',false,'error','OVERPAYMENT_NOT_ALLOWED'); END IF;
 v_new_paid:=COALESCE(v_invoice.amount_paid,0)+p_amount; v_new_balance:=v_invoice.total-v_new_paid;
 v_new_status:=CASE WHEN v_new_balance<=0 THEN 'paid' WHEN v_new_balance<v_invoice.total THEN 'sent' ELSE v_invoice.status END;
 UPDATE public.invoices SET amount_paid=v_new_paid,balance=v_new_balance,status=v_new_status WHERE id=p_invoice_id;
 INSERT INTO public.payments(business_id,invoice_id,amount,payment_method,reference,date) VALUES(v_bid,p_invoice_id,p_amount,v_method,v_ref,CURRENT_DATE) RETURNING id INTO v_payment_id;
 RETURN jsonb_build_object('ok',true,'payment_id',v_payment_id,'amount_paid',v_new_paid,'balance',v_new_balance,'status',v_new_status);
EXCEPTION WHEN unique_violation THEN RETURN jsonb_build_object('ok',false,'error','DUPLICATE_PAYMENT_REFERENCE');
WHEN OTHERS THEN RAISE NOTICE 'record_invoice_payment failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED'); END;
$function$
;

-- ===== is_riverways_admin =====
CREATE OR REPLACE FUNCTION public.is_riverways_admin(p_user_id uuid DEFAULT auth.uid())
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
  select exists (
    select 1 from platform.riverways_admins a
    where a.user_id = coalesce(p_user_id, auth.uid())
      and a.active = true
  );
$function$
;

-- ===== Optional step 4 rollback =====
-- grant execute on function public.get_public_country_options() to anon;
-- grant execute on function public.get_public_regional_pricing(text, text) to anon;
