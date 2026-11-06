-- Align invoice-accounting RPCs with live NOT NULL/check constraints.
-- Original definitions derived from live schema on 2026-10-21; no live DDL performed.
-- Manual invoice entry must supply mandatory payment method and description,
-- and must use type=income / payment_type=receive (the actual table enums).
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
   IF FOUND THEN
     IF v_existing.invoice_id IS DISTINCT FROM p_invoice_id OR v_existing.amount IS DISTINCT FROM p_amount OR v_existing.currency IS DISTINCT FROM v_invoice.currency OR lower(coalesce(v_existing.payment_method,v_existing.method,'')) <> v_method THEN
       RETURN jsonb_build_object('ok',false,'error','PAYMENT_REFERENCE_CONFLICT');
     END IF;
     RETURN jsonb_build_object('ok',true,'already',true,'payment_id',v_existing.id,'amount',v_existing.amount);
   END IF;
 END IF;
 IF p_amount > GREATEST(v_invoice.total-COALESCE(v_invoice.amount_paid,0),0) THEN RETURN jsonb_build_object('ok',false,'error','OVERPAYMENT_NOT_ALLOWED'); END IF;
 v_new_paid:=COALESCE(v_invoice.amount_paid,0)+p_amount; v_new_balance:=v_invoice.total-v_new_paid;
 v_new_status:=CASE WHEN v_new_balance<=0 THEN 'paid' WHEN v_new_balance<v_invoice.total THEN 'sent' ELSE v_invoice.status END;
 UPDATE public.invoices SET amount_paid=v_new_paid,balance=v_new_balance,status=v_new_status WHERE id=p_invoice_id;
 INSERT INTO public.payments(business_id,invoice_id,amount,type,payment_type,method,payment_method,description,reference,date,status,allocation_status,currency) VALUES(v_bid,p_invoice_id,p_amount,'income','receive',v_method,v_method,'Invoice payment',v_ref,CURRENT_DATE,'completed','allocated',v_invoice.currency) RETURNING id INTO v_payment_id;
 RETURN jsonb_build_object('ok',true,'payment_id',v_payment_id,'amount_paid',v_new_paid,'balance',v_new_balance,'status',v_new_status);
EXCEPTION WHEN unique_violation THEN RETURN jsonb_build_object('ok',false,'error','DUPLICATE_PAYMENT_REFERENCE');
WHEN OTHERS THEN RAISE NOTICE 'record_invoice_payment failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED'); END;
$function$;


-- Reconciliation must not emit statuses absent from invoices_status_check,
-- and must synchronize persisted invoice totals with its calculated ledger sum.
CREATE OR REPLACE FUNCTION public.reconcile_invoice_payment(p_invoice_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$ declare v public.invoices%rowtype; v_paid numeric; v_balance numeric; v_overpayment numeric; begin select * into v from public.invoices where id=p_invoice_id for update; if not found then raise exception 'Invoice not found'; end if; perform public.assert_business_access(v.business_id); select coalesce(sum(amount),0) into v_paid from public.payments where invoice_id=p_invoice_id and business_id=v.business_id and currency is not distinct from v.currency and lower(coalesce(status,'pending')) in ('paid','successful','completed'); v_balance:=coalesce(v.total,0)-v_paid; v_overpayment:=greatest(v_paid-coalesce(v.total,0),0); update public.invoices set status=case when v_overpayment>0 then 'paid' when v_balance<=0 then 'paid' when v_balance<coalesce(v.total,0) then 'sent' when due_date is not null and due_date<current_date then 'overdue' else coalesce(nullif(status,''),'sent') end,amount_paid=v_paid,balance=greatest(v_balance,0),updated_at=now() where id=p_invoice_id returning * into v; update public.payments set allocation_status=case when lower(coalesce(status,'pending')) in ('paid','successful','completed') then case when v_overpayment>0 then 'overpayment' else 'allocated' end else allocation_status end,reconciled_at=case when lower(coalesce(status,'pending')) in ('paid','successful','completed') then now() else reconciled_at end,reconciled_by=case when lower(coalesce(status,'pending')) in ('paid','successful','completed') then auth.uid() else reconciled_by end where invoice_id=p_invoice_id and business_id=v.business_id and currency is not distinct from v.currency; perform public.record_financial_audit(v.business_id,'invoice',v.id,'payment_reconciled',null,to_jsonb(v),jsonb_build_object('paid_amount',v_paid,'balance',v_balance,'overpayment',v_overpayment)); return jsonb_build_object('invoice',to_jsonb(v),'paid_amount',v_paid,'balance',v_balance,'overpayment',v_overpayment); end; $function$;

