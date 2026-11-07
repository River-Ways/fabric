-- Require AAL2 for users who have opted into native MFA on sensitive data
-- and high-impact SECURITY DEFINER mutations. Users without a verified factor
-- retain existing access; users with a verified factor must present an AAL2 JWT.
-- This is a staged opt-in policy, not a forced enrollment rollout.

-- Supabase-native opt-in MFA enforcement for SECURITY DEFINER mutation RPCs.
CREATE OR REPLACE FUNCTION public.assert_aal2_if_mfa_enrolled()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF auth.uid() IS NULL THEN RETURN; END IF;
  IF EXISTS (
    SELECT 1 FROM auth.mfa_factors
    WHERE user_id = auth.uid() AND status = 'verified'
  ) AND COALESCE(auth.jwt()->>'aal', 'aal1') <> 'aal2' THEN
    RAISE EXCEPTION 'Second-factor verification required' USING ERRCODE = '42501';
  END IF;
END;
$function$;

REVOKE ALL ON FUNCTION public.assert_aal2_if_mfa_enrolled()
  FROM PUBLIC, anon, authenticated;

DO $policies$
DECLARE v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY['api_keys', 'avenize_bank_accounts', 'avenize_bank_reconciliations', 'avenize_document_links', 'avenize_goods_receipts', 'avenize_payment_allocations', 'avenize_payroll_lines', 'avenize_payroll_runs', 'bank_accounts', 'bank_transactions', 'company_documents', 'document_folders', 'documents', 'e_invoices', 'invoice_items', 'loan_repayments', 'payment_gateways', 'payment_links', 'payment_providers', 'purchase_order_items', 'purchase_orders', 'quotes', 'recurring_expenses', 'rent_payments', 'sales_orders', 'subscription_invoices', 'subscription_payments', 'webhook_deliveries', 'expense_claims', 'goods_receipt_lines', 'goods_receipts', 'invoices', 'legal_contracts', 'payment_refunds', 'payment_requests', 'payment_transactions', 'payments', 'payroll_items', 'payroll_records', 'payroll_runs', 'portal_sessions', 'receipt_documents', 'signature_requests', 'signature_signers', 'sso_sessions', 'staff', 'staff_assignments', 'staff_benefits', 'staff_commissions', 'staff_contracts', 'staff_functional_roles', 'staff_offboarding_cases', 'staff_offboarding_items', 'staff_secondary_roles', 'tax_configurations', 'tax_rules', 'webauthn_credentials', 'webhooks'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS require_aal2_for_enrolled_users ON public.%I', v_table);
    EXECUTE format(
      'CREATE POLICY require_aal2_for_enrolled_users ON public.%I AS RESTRICTIVE FOR ALL TO authenticated USING (array[coalesce((select auth.jwt()->>''aal''), ''aal1'')] <@ (select case when count(id) > 0 then array[''aal2''] else array[''aal1'', ''aal2''] end from auth.mfa_factors where (select auth.uid()) = user_id and status = ''verified'')) WITH CHECK (array[coalesce((select auth.jwt()->>''aal''), ''aal1'')] <@ (select case when count(id) > 0 then array[''aal2''] else array[''aal1'', ''aal2''] end from auth.mfa_factors where (select auth.uid()) = user_id and status = ''verified''))',
      v_table
    );
  END LOOP;
END;
$policies$;

-- SECURITY DEFINER RPCs bypass table RLS, so enforce the same opt-in AAL2
-- boundary inside the high-impact mutation entrypoints.
CREATE OR REPLACE FUNCTION public.adjust_inventory_stock(p_business_id uuid, p_product_id uuid, p_change integer, p_reason text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
declare v_stock integer;v_new integer;v_staff_id uuid;
begin
  PERFORM public.assert_aal2_if_mfa_enrolled();
 if not exists(select 1 from public.staff s where s.business_id=p_business_id and s.user_id=auth.uid() and coalesce(s.active,true)=true) then raise exception 'not authorized for business';end if;
 select coalesce(stock,0) into v_stock from public.products where id=p_product_id and business_id=p_business_id for update;if not found then raise exception 'product not found';end if;
 v_new:=v_stock+coalesce(p_change,0);if v_new<0 then raise exception 'insufficient stock';end if;
 select id into v_staff_id from public.staff where business_id=p_business_id and user_id=auth.uid() and coalesce(active,true)=true limit 1;
 update public.products set stock=v_new,updated_at=now() where id=p_product_id and business_id=p_business_id;
 insert into public.stock_movements(business_id,product_id,change,reason,staff_id,created_at) values(p_business_id,p_product_id,p_change,p_reason,v_staff_id,now());return v_new;
end;$function$;


CREATE OR REPLACE FUNCTION public.approve_expense_claim(p_claim_id uuid, p_approved_by uuid, p_comments text DEFAULT NULL::text)
 RETURNS expense_claims
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'pg_temp'
AS $function$ DECLARE v_staff public.staff%ROWTYPE; v_claim public.expense_claims%ROWTYPE; BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled(); SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND COALESCE(is_active,active,true) LIMIT 1; IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') OR p_approved_by IS DISTINCT FROM v_staff.id THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF; SELECT * INTO v_claim FROM public.expense_claims WHERE id=p_claim_id FOR UPDATE; IF v_claim.id IS NULL OR NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.id=v_claim.staff_id AND s.business_id=v_staff.business_id) THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF; UPDATE public.expense_claims SET status='approved',approved_by=v_staff.id,approved_at=now(),approver_comments=p_comments,updated_at=now() WHERE id=p_claim_id; RETURN (SELECT ec FROM public.expense_claims ec WHERE ec.id=p_claim_id); END $function$;


CREATE OR REPLACE FUNCTION public.approve_leave_request(p_request_id uuid, p_approved_by uuid, p_comments text DEFAULT NULL::text)
 RETURNS leave_requests
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_request public.leave_requests%ROWTYPE;
  v_staff public.staff%ROWTYPE;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL
     OR v_staff.role NOT IN ('owner','admin','manager')
     OR p_approved_by IS DISTINCT FROM v_staff.id THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_request
  FROM public.leave_requests
  WHERE id = p_request_id
  FOR UPDATE;

  IF v_request.id IS NULL OR v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'Leave request is not pending';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.id = v_request.staff_id
      AND s.business_id = v_staff.business_id
  ) THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  UPDATE public.leave_requests
  SET status='approved',
      approved_by=v_staff.id,
      approved_at=now(),
      rejection_reason=p_comments,
      updated_at=now()
  WHERE id=p_request_id;

  UPDATE public.leave_balances
  SET used_days=used_days+v_request.total_days,
      pending_days=greatest(pending_days-v_request.total_days,0),
      updated_at=now()
  WHERE staff_id=v_request.staff_id
    AND leave_type_id=v_request.leave_type_id;

  RETURN (SELECT lr FROM public.leave_requests lr WHERE lr.id=p_request_id);
END;
$function$;


CREATE OR REPLACE FUNCTION public.approve_requisition(p_requisition_id uuid, p_amount_approved numeric DEFAULT NULL::numeric, p_comments text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_req public.requisitions%ROWTYPE;
  v_staff public.staff%ROWTYPE;
  v_level integer;
  v_amount numeric;
  v_verdict record;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
  SELECT * INTO v_staff
  FROM public.staff
  WHERE user_id = auth.uid()
    AND COALESCE(is_active, active, true)
  LIMIT 1;

  IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin','manager') THEN
    RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501';
  END IF;

  SELECT * INTO v_req
  FROM public.requisitions
  WHERE id = p_requisition_id
    AND business_id = v_staff.business_id
  FOR UPDATE;

  IF v_req.id IS NULL THEN
    RAISE EXCEPTION 'Requisition not found' USING ERRCODE='P0002';
  END IF;

  IF v_req.status <> 'pending_approval' THEN
    RAISE EXCEPTION 'Requisition is not pending approval' USING ERRCODE='P0001';
  END IF;

  IF v_req.requester_id = v_staff.id THEN
    RAISE EXCEPTION 'Approval blocked: separation of duties violation' USING ERRCODE='42501';
  END IF;

  v_level := COALESCE(v_req.current_approval_level, 0) + 1;
  IF COALESCE(v_req.max_approval_levels, 1) < v_level THEN
    RAISE EXCEPTION 'Approval blocked: no approval level remaining' USING ERRCODE='42501';
  END IF;

  v_amount := COALESCE(p_amount_approved, v_req.amount);
  IF v_amount IS NULL OR v_amount <= 0 THEN
    RAISE EXCEPTION 'Approval amount must be positive' USING ERRCODE='22023';
  END IF;
  IF v_req.amount IS NOT NULL AND v_amount > v_req.amount THEN
    RAISE EXCEPTION 'Approval amount cannot exceed requisition amount' USING ERRCODE='22023';
  END IF;

  SELECT * INTO v_verdict
  FROM public.enforce_approval(
    v_req.business_id,
    v_staff.id,
    'requisition',
    v_req.id,
    v_amount,
    TRUE
  );

  INSERT INTO public.approval_decisions(
    requisition_id, approver_id, level, decision, amount_approved, comments
  ) VALUES (
    v_req.id, v_staff.id, v_level, 'approved', v_amount, p_comments
  );

  UPDATE public.requisitions
  SET status = 'approved',
      approved_amount = v_amount,
      current_approval_level = v_level,
      resolved_at = now(),
      updated_at = now()
  WHERE id = v_req.id;
END;
$function$;


CREATE OR REPLACE FUNCTION public.approve_sarah_action(p_run_id uuid)
 RETURNS TABLE(run_id uuid, status text, approver_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ DECLARE v_run sarah_action_runs%ROWTYPE; v_approver_id UUID; v_role TEXT; BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled(); SELECT * INTO v_run FROM sarah_action_runs WHERE id=p_run_id FOR UPDATE; IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF; SELECT id,role INTO v_approver_id,v_role FROM staff WHERE business_id=v_run.business_id AND user_id=auth.uid() AND is_active=TRUE LIMIT 1; IF v_approver_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF; IF v_approver_id=v_run.requester_id THEN RAISE EXCEPTION 'Requester cannot approve their own Sarah action'; END IF; IF v_run.expires_at IS NOT NULL AND v_run.expires_at<=NOW() THEN UPDATE sarah_action_runs SET status='expired',updated_at=NOW() WHERE id=v_run.id; UPDATE sarah_action_approvals SET status='expired',decided_at=NOW() WHERE run_id=v_run.id; RAISE EXCEPTION 'Sarah action approval expired'; END IF; IF v_run.status<>'awaiting_approval' THEN RAISE EXCEPTION 'Sarah action is not awaiting approval'; END IF; IF v_run.risk IN ('high','critical') AND v_role NOT IN ('owner','admin') THEN RAISE EXCEPTION 'High-impact Sarah actions require an owner or admin'; END IF; IF v_run.risk='medium' AND v_role NOT IN ('owner','admin','manager') THEN RAISE EXCEPTION 'Sarah action requires manager-level approval'; END IF; UPDATE sarah_action_approvals SET status='approved',approver_id=v_approver_id,decided_at=NOW() WHERE run_id=v_run.id; UPDATE sarah_action_runs SET status='approved',approved_by=v_approver_id,approved_at=NOW(),updated_at=NOW() WHERE id=v_run.id; RETURN QUERY SELECT v_run.id,'approved'::TEXT,v_approver_id; END; $function$;


CREATE OR REPLACE FUNCTION public.cancel_invoice(p_invoice_id uuid, p_reason text)
 RETURNS invoices
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$ declare v public.invoices%rowtype; v_before jsonb; begin
  PERFORM public.assert_aal2_if_mfa_enrolled(); select * into v from public.invoices where id=p_invoice_id for update; if not found then raise exception 'Invoice not found'; end if; perform public.assert_business_access(v.business_id); v_before:=to_jsonb(v); if lower(coalesce(v.status,''))='paid' then raise exception 'Paid invoices cannot be cancelled; issue a credit note instead'; end if; update public.invoices set status='cancelled',updated_at=now() where id=p_invoice_id returning * into v; perform public.record_financial_audit(v.business_id,'invoice',v.id,'cancelled',v_before,to_jsonb(v),jsonb_build_object('reason',coalesce(p_reason,''))); return v; end; $function$;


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
  PERFORM public.assert_aal2_if_mfa_enrolled();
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
$function$;


CREATE OR REPLACE FUNCTION public.create_sarah_action_run(p_business_id uuid, p_question text, p_node_id text, p_action_type text, p_action_payload jsonb, p_risk text, p_approval_required boolean)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_staff_id UUID;
  v_run_id UUID;
  v_status TEXT;
  v_expires TIMESTAMPTZ;
  v_effective_risk TEXT;
  v_effective_approval BOOLEAN;
  v_target_id UUID;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
  SELECT id INTO v_staff_id FROM staff
  WHERE business_id=p_business_id AND user_id=auth.uid() AND is_active=TRUE LIMIT 1;
  IF v_staff_id IS NULL THEN RAISE EXCEPTION 'Active business membership required' USING ERRCODE='42501'; END IF;
  IF p_question IS NULL OR length(trim(p_question))=0 OR length(p_question)>2000 THEN RAISE EXCEPTION 'Invalid Sarah action question' USING ERRCODE='22023'; END IF;
  IF p_node_id IS NULL OR length(trim(p_node_id))=0 OR length(p_node_id)>200 THEN RAISE EXCEPTION 'Invalid Sarah action node' USING ERRCODE='22023'; END IF;
  IF p_action_type NOT IN ('create_task','send_notification','update_deal') THEN RAISE EXCEPTION 'Unsupported Sarah action type' USING ERRCODE='22023'; END IF;

  -- Never trust browser-supplied risk/approval metadata. Derive the minimum
  -- server policy from the action type and consequential language.
  IF p_action_type='update_deal' THEN
    v_effective_risk:='medium';
    v_effective_approval:=TRUE;
    IF (p_action_payload->>'deal_id') IS NULL THEN RAISE EXCEPTION 'update_deal requires deal_id' USING ERRCODE='22023'; END IF;
    v_target_id:=(p_action_payload->>'deal_id')::UUID;
    IF NOT EXISTS (SELECT 1 FROM deals WHERE id=v_target_id AND business_id=p_business_id) THEN RAISE EXCEPTION 'Deal is not in the active business' USING ERRCODE='42501'; END IF;
  ELSIF p_action_type='create_task' THEN
    v_effective_risk:=CASE WHEN trim(p_question) ~* '\m(delete|remove|cancel|refund|pay|transfer|approve|reject|change permission|disable|send externally|close deal|move deal|update deal)\M' THEN 'medium' ELSE 'low' END;
    v_effective_approval:=v_effective_risk<>'low' OR COALESCE(p_approval_required,FALSE);
    IF (p_action_payload->>'assigned_to') IS NOT NULL AND NOT EXISTS (
      SELECT 1 FROM staff s WHERE s.id=(p_action_payload->>'assigned_to')::UUID AND s.business_id=p_business_id AND s.is_active=TRUE
    ) THEN RAISE EXCEPTION 'Task assignee is not in the active business' USING ERRCODE='42501'; END IF;
  ELSE
    v_effective_risk:=CASE WHEN trim(p_question) ~* '\m(delete|remove|cancel|refund|pay|transfer|approve|reject|change permission|disable|send externally|close deal|move deal|update deal)\M' THEN 'medium' ELSE 'low' END;
    v_effective_approval:=v_effective_risk<>'low' OR COALESCE(p_approval_required,FALSE);
    IF (p_action_payload->>'user_id') IS NULL THEN RAISE EXCEPTION 'send_notification requires user_id' USING ERRCODE='22023'; END IF;
    IF NOT EXISTS (
      SELECT 1 FROM staff s WHERE s.user_id=(p_action_payload->>'user_id')::UUID AND s.business_id=p_business_id AND s.is_active=TRUE
    ) THEN RAISE EXCEPTION 'Notification recipient is not in the active business' USING ERRCODE='42501'; END IF;
  END IF;

  -- Caller may request stricter approval, never weaker policy.
  v_status:=CASE WHEN v_effective_approval THEN 'awaiting_approval' ELSE 'requested' END;
  v_expires:=CASE WHEN v_effective_approval THEN NOW()+INTERVAL '30 minutes' ELSE NULL END;

  INSERT INTO sarah_action_runs(
    business_id,requester_id,question,node_id,action_type,action_payload,
    risk,status,approval_required,expires_at
  ) VALUES(
    p_business_id,v_staff_id,trim(p_question),p_node_id,p_action_type,
    COALESCE(p_action_payload,'{}'::JSONB),v_effective_risk,v_status,
    v_effective_approval,v_expires
  ) RETURNING id INTO v_run_id;

  IF v_effective_approval THEN
    INSERT INTO sarah_action_approvals(run_id,business_id,requester_id,expires_at)
    VALUES(v_run_id,p_business_id,v_staff_id,v_expires);
  END IF;
  RETURN v_run_id;
END;
$function$;


CREATE OR REPLACE FUNCTION public.generate_api_key(p_name text)
 RETURNS TABLE(key text, key_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_key text; v_key_id uuid; v_staff public.staff%ROWTYPE;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
 SELECT * INTO v_staff FROM public.staff WHERE user_id=auth.uid() AND coalesce(is_active,active,true) LIMIT 1;
 IF v_staff.id IS NULL OR v_staff.role NOT IN ('owner','admin') THEN RAISE EXCEPTION 'Not authorized' USING ERRCODE='42501'; END IF;
 v_key := 'aven_' || encode(gen_random_bytes(32),'hex');
 INSERT INTO public.api_keys(id,business_id,name,key_hash,key_prefix)
 VALUES(gen_random_uuid(),v_staff.business_id,p_name,encode(sha256(v_key::bytea),'hex'),substring(v_key,1,8)) RETURNING id INTO v_key_id;
 RETURN QUERY SELECT v_key,v_key_id;
END; $function$;


CREATE OR REPLACE FUNCTION public.issue_invoice(p_invoice_id uuid)
 RETURNS invoices
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$ declare v public.invoices%rowtype; begin
  PERFORM public.assert_aal2_if_mfa_enrolled(); select * into v from public.invoices where id=p_invoice_id for update; if not found then raise exception 'Invoice not found'; end if; perform public.assert_business_access(v.business_id); if v.status is null or lower(v.status) not in ('draft','issued') then raise exception 'Only draft invoices can be issued'; end if; if coalesce(v.total,0) < 0 then raise exception 'Invoice total cannot be negative'; end if; update public.invoices set status='issued',issued_at=coalesce(issued_at,now()),updated_at=now() where id=p_invoice_id returning * into v; perform public.record_financial_audit(v.business_id,'invoice',v.id,'issued',null,to_jsonb(v),jsonb_build_object('invoice_number',v.invoice_number)); return v; end; $function$;


CREATE OR REPLACE FUNCTION public.record_invoice_payment(p_invoice_id uuid, p_amount numeric, p_payment_method text DEFAULT 'manual'::text, p_reference text DEFAULT NULL::text, p_business_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE v_staff RECORD; v_bid UUID; v_invoice RECORD; v_existing RECORD; v_new_paid NUMERIC(12,2); v_new_balance NUMERIC(12,2); v_new_status TEXT; v_payment_id UUID; v_method TEXT; v_ref TEXT;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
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
$function$;


CREATE OR REPLACE FUNCTION public.record_manual_payment(p_type text, p_amount numeric, p_method text DEFAULT 'bank_transfer'::text, p_reference text DEFAULT NULL::text, p_description text DEFAULT NULL::text, p_category text DEFAULT NULL::text, p_invoice_id uuid DEFAULT NULL::uuid, p_invoice_number text DEFAULT NULL::text, p_client_name text DEFAULT NULL::text, p_date date DEFAULT CURRENT_DATE, p_notes text DEFAULT NULL::text, p_currency text DEFAULT 'NGN'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE v_staff RECORD; v_payment_id UUID; v_ref TEXT;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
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
EXCEPTION WHEN OTHERS THEN RAISE NOTICE 'record_manual_payment failed: %',SQLERRM; RETURN jsonb_build_object('ok',false,'error','PAYMENT_RECORD_FAILED'); END; $function$;


CREATE OR REPLACE FUNCTION public.reject_sarah_action(p_run_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS TABLE(run_id uuid, status text, approver_id uuid)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$ DECLARE v_run sarah_action_runs%ROWTYPE; v_approver_id UUID; BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled(); SELECT * INTO v_run FROM sarah_action_runs WHERE id=p_run_id FOR UPDATE; IF v_run.id IS NULL THEN RAISE EXCEPTION 'Sarah action run not found'; END IF; SELECT id INTO v_approver_id FROM staff WHERE business_id=v_run.business_id AND user_id=auth.uid() AND is_active=TRUE LIMIT 1; IF v_approver_id IS NULL THEN RAISE EXCEPTION 'Active business membership required'; END IF; IF v_approver_id=v_run.requester_id THEN RAISE EXCEPTION 'Requester cannot reject their own Sarah action'; END IF; IF v_run.status<>'awaiting_approval' THEN RAISE EXCEPTION 'Sarah action is not awaiting approval'; END IF; UPDATE sarah_action_approvals SET status='rejected',approver_id=v_approver_id,reason=NULLIF(trim(COALESCE(p_reason,'')),''),decided_at=NOW() WHERE run_id=v_run.id; UPDATE sarah_action_runs SET status='rejected',error=NULLIF(trim(COALESCE(p_reason,'')),''),updated_at=NOW() WHERE id=v_run.id; RETURN QUERY SELECT v_run.id,'rejected'::TEXT,v_approver_id; END; $function$;

-- Invite acceptance links an authenticated identity to a business membership.
CREATE OR REPLACE FUNCTION public.accept_invite(p_token text, p_staff_name text DEFAULT NULL::text)
 RETURNS TABLE(p_business_id uuid, p_staff_id uuid, p_role text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
DECLARE
  v_invite RECORD;
  v_staff_id uuid;
  v_user_email text;
  v_staff_name text;
BEGIN
  PERFORM public.assert_aal2_if_mfa_enrolled();
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE='42501';
  END IF;
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT * INTO v_invite
  FROM public.invites i
  WHERE i.token = btrim(p_token)
    AND i.used = false
    AND (i.expires_at IS NULL OR i.expires_at > now());

  IF v_invite IS NULL THEN
    RAISE EXCEPTION 'Invalid or expired invite';
  END IF;

  SELECT u.email INTO v_user_email FROM auth.users u WHERE u.id = auth.uid();
  IF lower(btrim(v_invite.email)) IS DISTINCT FROM lower(btrim(v_user_email)) THEN
    RAISE EXCEPTION 'Email mismatch - use the invited email address';
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.user_id = auth.uid() AND s.business_id = v_invite.business_id
  ) THEN
    RAISE EXCEPTION 'Already a member of this business';
  END IF;

  v_staff_name := COALESCE(
    NULLIF(trim(p_staff_name), ''),
    (SELECT raw_user_meta_data->>'full_name' FROM auth.users WHERE id = auth.uid()),
    'Team member'
  );

  INSERT INTO public.staff (
    business_id, user_id, name, full_name, email, role, member_kind, onboarding_completed
  ) VALUES (
    v_invite.business_id, auth.uid(), v_staff_name, v_staff_name, v_invite.email,
    CASE WHEN v_invite.role IN ('owner','admin','manager','team_lead','staff') THEN v_invite.role ELSE 'staff' END,
    CASE WHEN v_invite.member_kind IN ('staff','consultant','vendor','expert','partner') THEN v_invite.member_kind ELSE 'staff' END,
    false
  ) RETURNING id INTO v_staff_id;

  UPDATE public.invites SET used = true, used_at = now() WHERE id = v_invite.id AND used = false;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invite was already accepted';
  END IF;

  RETURN QUERY SELECT v_invite.business_id, v_staff_id, v_invite.role;
END;
$function$
;
