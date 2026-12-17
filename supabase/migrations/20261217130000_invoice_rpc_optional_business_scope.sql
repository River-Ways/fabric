-- 20261217130000_invoice_rpc_optional_business_scope.sql
--
-- Two invoice RPCs declare p_business_id with DEFAULT NULL and then resolve the
-- caller's business from get_current_staff(). Both nevertheless called
-- assert_business_access(p_business_id) unconditionally as their first statement,
-- and that function raises NOT_AUTHORIZED whenever its argument is NULL.
--
-- Net effect: the documented optional call could never succeed in either RPC.
-- The exception was then swallowed by each function's own WHEN OTHERS handler
-- and reported as INVOICE_CREATE_FAILED / PAYMENT_RECORD_FAILED, so an
-- authorization decision surfaced as a generic write failure.
--
--   create_invoice        -- raised on every call that omitted p_business_id
--   record_invoice_payment -- same, and on the invoice payment path
--
-- Fix: only assert when a business scope was actually supplied. Authorization is
-- unchanged for every other case, because both bodies already return
-- NOT_AUTHORIZED when the caller has no staff row, and when p_business_id differs
-- from the caller's own business. Tenant isolation is preserved, not relaxed.
--
-- Detected by tests/database/14_operational_business_graph_e2e.sql (legs 4 and 5).
-- Regression: tests/database/65_invoice_rpc_optional_business_scope.sql

CREATE OR REPLACE FUNCTION public.create_invoice(p_client_name text, p_items jsonb, p_vat_rate numeric DEFAULT 0, p_apply_wht boolean DEFAULT false, p_wht_rate numeric DEFAULT 0.05, p_client_email text DEFAULT NULL::text, p_client_address text DEFAULT NULL::text, p_job_reference text DEFAULT NULL::text, p_invoice_number text DEFAULT NULL::text, p_due_date timestamp with time zone DEFAULT NULL::timestamp with time zone, p_is_proforma boolean DEFAULT false, p_notes text DEFAULT NULL::text, p_currency text DEFAULT NULL::text, p_staff_id uuid DEFAULT NULL::uuid, p_business_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_staff RECORD; v_bid UUID; v_item JSONB; v_subtotal NUMERIC(12,2):=0; v_vat_amount NUMERIC(12,2):=0; v_wht_amount NUMERIC(12,2):=0; v_total NUMERIC(12,2):=0; v_invoice_id UUID; v_invoice_number TEXT; v_qty INT; v_unit_price NUMERIC(12,2); v_line_total NUMERIC(12,2);
BEGIN
  -- p_business_id is optional (DEFAULT NULL); the caller's business is resolved
  -- from get_current_staff() immediately below. Asserting on a NULL argument
  -- raised NOT_AUTHORIZED before that resolution could run, so the documented
  -- optional call could never succeed.
  IF p_business_id IS NOT NULL THEN
    PERFORM public.assert_business_access(p_business_id);
  END IF;
 SELECT * INTO v_staff FROM get_current_staff(); IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 v_bid:=v_staff.business_id; IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_bid THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 IF p_staff_id IS NOT NULL AND NOT EXISTS(SELECT 1 FROM public.staff s WHERE s.id=p_staff_id AND s.business_id=v_bid AND COALESCE(s.is_active,s.active,true)) THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 IF COALESCE(p_client_name,'')='' THEN RETURN jsonb_build_object('ok',false,'error','CLIENT_REQUIRED'); END IF; IF COALESCE(jsonb_array_length(p_items),0)=0 THEN RETURN jsonb_build_object('ok',false,'error','ITEMS_REQUIRED'); END IF;
 FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP v_qty:=COALESCE((v_item->>'quantity')::int,1); v_unit_price:=COALESCE((v_item->>'unit_price')::numeric,0); v_line_total:=GREATEST(v_qty*v_unit_price,0); v_subtotal:=v_subtotal+v_line_total; END LOOP;
 v_vat_amount:=ROUND(v_subtotal*COALESCE(p_vat_rate,0),2); v_wht_amount:=CASE WHEN p_apply_wht THEN ROUND(v_subtotal*COALESCE(p_wht_rate,0),2) ELSE 0 END; v_total:=v_subtotal+v_vat_amount; IF v_total<0 THEN RETURN jsonb_build_object('ok',false,'error','INVALID_TOTAL'); END IF;
 v_invoice_number:=COALESCE(p_invoice_number,'INV-'||to_char(NOW(),'YYMMDDHHMISS'));
 INSERT INTO public.invoices(business_id,invoice_number,client_name,client_email,client_address,job_reference,subtotal,vat_rate,vat_amount,wht_rate,wht_amount,total,amount_paid,balance,status,issue_date,due_date,is_proforma,notes,currency,staff_id) VALUES(v_bid,v_invoice_number,p_client_name,p_client_email,p_client_address,p_job_reference,v_subtotal,COALESCE(p_vat_rate,0),v_vat_amount,CASE WHEN p_apply_wht THEN COALESCE(p_wht_rate,0) ELSE 0 END,v_wht_amount,v_total,0,v_total,'draft',CURRENT_DATE,p_due_date,p_is_proforma,p_notes,p_currency,COALESCE(p_staff_id,v_staff.id)) RETURNING id INTO v_invoice_id;
 FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP v_qty:=COALESCE((v_item->>'quantity')::int,1); v_unit_price:=COALESCE((v_item->>'unit_price')::numeric,0); v_line_total:=GREATEST(v_qty*v_unit_price,0); INSERT INTO public.invoice_items(invoice_id,description,quantity,unit_price,total) VALUES(v_invoice_id,v_item->>'description',v_qty,v_unit_price,v_line_total); END LOOP;
 RETURN jsonb_build_object('ok',true,'invoice_id',v_invoice_id,'invoice_number',v_invoice_number,'subtotal',v_subtotal,'vat_amount',v_vat_amount,'wht_amount',v_wht_amount,'total',v_total,'balance',v_total);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'create_invoice failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','INVOICE_CREATE_FAILED'); END; $function$;

CREATE OR REPLACE FUNCTION public.record_invoice_payment(p_invoice_id uuid, p_amount numeric, p_payment_method text DEFAULT 'manual'::text, p_reference text DEFAULT NULL::text, p_business_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_staff RECORD; v_bid UUID; v_invoice RECORD; v_existing RECORD; v_new_paid NUMERIC(12,2); v_new_balance NUMERIC(12,2); v_new_status TEXT; v_payment_id UUID;
BEGIN
  -- p_business_id is optional (DEFAULT NULL); the caller's business is resolved
  -- from get_current_staff() immediately below. Asserting on a NULL argument
  -- raised NOT_AUTHORIZED before that resolution could run, so the documented
  -- optional call could never succeed.
  IF p_business_id IS NOT NULL THEN
    PERFORM public.assert_business_access(p_business_id);
  END IF;
 SELECT * INTO v_staff FROM get_current_staff(); IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF; v_bid:=v_staff.business_id;
 IF p_business_id IS NOT NULL AND p_business_id IS DISTINCT FROM v_bid THEN RETURN jsonb_build_object('ok',false,'error','NOT_AUTHORIZED'); END IF;
 SELECT * INTO v_invoice FROM public.invoices WHERE id=p_invoice_id AND business_id=v_bid FOR UPDATE; IF NOT FOUND THEN RETURN jsonb_build_object('ok',false,'error','INVOICE_NOT_FOUND'); END IF;
 IF p_amount IS NULL OR p_amount<=0 THEN RETURN jsonb_build_object('ok',false,'error','INVALID_AMOUNT'); END IF;
 IF NULLIF(btrim(p_reference),'') IS NOT NULL THEN SELECT id,amount,payment_method,reference INTO v_existing FROM public.payments WHERE business_id=v_bid AND invoice_id=p_invoice_id AND reference=btrim(p_reference) ORDER BY date DESC,id DESC LIMIT 1; IF FOUND THEN IF v_existing.amount IS DISTINCT FROM p_amount OR v_existing.payment_method IS DISTINCT FROM p_payment_method THEN RETURN jsonb_build_object('ok',false,'error','PAYMENT_REFERENCE_CONFLICT'); END IF; RETURN jsonb_build_object('ok',true,'idempotent',true,'payment_id',v_existing.id,'amount_paid',v_invoice.amount_paid,'balance',v_invoice.balance,'status',v_invoice.status); END IF; END IF;
 IF p_amount>GREATEST(COALESCE(v_invoice.total,0)-COALESCE(v_invoice.amount_paid,0),0) THEN RETURN jsonb_build_object('ok',false,'error','PAYMENT_EXCEEDS_BALANCE'); END IF;
 v_new_paid:=COALESCE(v_invoice.amount_paid,0)+p_amount; v_new_balance:=v_invoice.total-v_new_paid; v_new_status:=CASE WHEN v_new_balance<=0 THEN 'paid' WHEN v_new_balance<v_invoice.total THEN 'sent' ELSE v_invoice.status END;
 UPDATE public.invoices SET amount_paid=v_new_paid,balance=v_new_balance,status=v_new_status WHERE id=p_invoice_id AND business_id=v_bid;
 INSERT INTO public.payments(business_id,invoice_id,amount,payment_method,reference,date) VALUES(v_bid,p_invoice_id,p_amount,p_payment_method,NULLIF(btrim(p_reference),''),CURRENT_DATE) RETURNING id INTO v_payment_id;
 RETURN jsonb_build_object('ok',true,'payment_id',v_payment_id,'amount_paid',v_new_paid,'balance',v_new_balance,'status',v_new_status);
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'record_invoice_payment failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED'); END; $function$;
