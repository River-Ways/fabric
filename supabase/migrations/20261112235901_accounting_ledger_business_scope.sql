-- Resolve accounting-ledger actors inside the explicitly requested business.
-- get_current_staff() returns every membership for the caller, including inactive rows;
-- never use its unordered first row as proof of active authority or audit identity.

CREATE OR REPLACE FUNCTION public.avenize_post_journal_entry(
  p_business_id uuid, p_entry_date date, p_description text, p_lines jsonb,
  p_reference text DEFAULT NULL, p_source_type text DEFAULT NULL,
  p_source_id uuid DEFAULT NULL, p_currency text DEFAULT 'NGN',
  p_idempotency_key text DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_actor public.staff%ROWTYPE; v_id uuid;
  v_total_debit numeric := 0; v_total_credit numeric := 0;
  v_account uuid; v_debit numeric; v_credit numeric; v_period_status text;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  IF p_lines IS NULL OR jsonb_typeof(p_lines)<>'array' OR jsonb_array_length(p_lines)<2 THEN
    RAISE EXCEPTION 'At least two journal lines are required';
  END IF;
  SELECT status INTO v_period_status FROM public.avenize_fiscal_periods
  WHERE business_id=p_business_id AND p_entry_date BETWEEN period_start AND period_end
  ORDER BY period_start DESC LIMIT 1;
  IF v_period_status='closed' THEN RAISE EXCEPTION 'Fiscal period is closed'; END IF;
  IF p_idempotency_key IS NOT NULL THEN
    SELECT id INTO v_id FROM public.journal_entries
    WHERE business_id=p_business_id AND source_type='avenize_post_journal_entry'
      AND reference=p_idempotency_key LIMIT 1;
    IF v_id IS NOT NULL THEN RETURN v_id; END IF;
  END IF;
  FOR v_account,v_debit,v_credit IN
    SELECT (x->>'account_id')::uuid,COALESCE((x->>'debit')::numeric,0),COALESCE((x->>'credit')::numeric,0)
    FROM jsonb_array_elements(p_lines) x
  LOOP
    IF v_debit<0 OR v_credit<0 OR (v_debit=0 AND v_credit=0) OR (v_debit>0 AND v_credit>0) THEN
      RAISE EXCEPTION 'Invalid journal line';
    END IF;
    IF NOT EXISTS(SELECT 1 FROM public.accounts WHERE id=v_account AND business_id=p_business_id AND COALESCE(is_active,true)) THEN
      RAISE EXCEPTION 'Account does not belong to business';
    END IF;
    v_total_debit:=v_total_debit+v_debit; v_total_credit:=v_total_credit+v_credit;
  END LOOP;
  IF v_total_debit<=0 OR v_total_debit<>v_total_credit THEN RAISE EXCEPTION 'Journal is not balanced'; END IF;
  INSERT INTO public.journal_entries(
    business_id,date,description,status,posted_by,posted_at,reference,source_type,source_id,currency
  ) VALUES(
    p_business_id,p_entry_date,p_description,'posted',v_actor.user_id,now(),p_idempotency_key,
    COALESCE(p_source_type,'avenize_post_journal_entry'),p_source_id,p_currency
  ) RETURNING id INTO v_id;
  INSERT INTO public.journal_lines(business_id,journal_entry_id,account_id,debit,credit,description,currency)
  SELECT p_business_id,v_id,(x->>'account_id')::uuid,
    COALESCE((x->>'debit')::numeric,0),COALESCE((x->>'credit')::numeric,0),
    COALESCE(x->>'description',p_description),p_currency
  FROM jsonb_array_elements(p_lines) x;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_post_inventory_movement(
  p_business_id uuid,p_product_id uuid,p_location_id uuid,p_movement_type text,
  p_quantity numeric,p_unit_cost numeric DEFAULT 0,p_reference_type text DEFAULT NULL,p_reference_id uuid DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER
SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE; v_id uuid; v_balance numeric;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  IF p_quantity=0 THEN RAISE EXCEPTION 'Quantity cannot be zero'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.products WHERE id=p_product_id AND business_id=p_business_id) THEN RAISE EXCEPTION 'Product does not belong to business'; END IF;
  IF NOT EXISTS(SELECT 1 FROM public.avenize_stock_locations WHERE id=p_location_id AND business_id=p_business_id) THEN RAISE EXCEPTION 'Location does not belong to business'; END IF;
  IF p_movement_type IN('out','sale','issue','delivery','adjustment_out') THEN
    SELECT public.get_stock_balance(p_business_id,p_product_id,p_location_id) INTO v_balance;
    IF v_balance+p_quantity<0 THEN RAISE EXCEPTION 'Insufficient stock'; END IF;
  END IF;
  INSERT INTO public.avenize_inventory_ledger(
    business_id,product_id,location_id,movement_type,quantity,unit_cost,reference_type,reference_id,occurred_at
  ) VALUES(p_business_id,p_product_id,p_location_id,p_movement_type,p_quantity,p_unit_cost,p_reference_type,p_reference_id,now())
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_reserve_stock(
  p_business_id uuid,p_product_id uuid,p_location_id uuid,p_quantity numeric,
  p_reference_type text DEFAULT NULL,p_reference_id uuid DEFAULT NULL,p_expires_at timestamptz DEFAULT NULL
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER
SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE; v_id uuid; v_available numeric; v_reserved numeric;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  IF p_quantity<=0 THEN RAISE EXCEPTION 'Quantity must be positive'; END IF;
  SELECT public.get_stock_balance(p_business_id,p_product_id,p_location_id) INTO v_available;
  SELECT COALESCE(sum(quantity),0) INTO v_reserved FROM public.avenize_stock_reservations
  WHERE business_id=p_business_id AND product_id=p_product_id AND location_id=p_location_id
    AND status='reserved' AND (expires_at IS NULL OR expires_at>now());
  IF v_available-v_reserved<p_quantity THEN RAISE EXCEPTION 'Insufficient available stock'; END IF;
  INSERT INTO public.avenize_stock_reservations(
    business_id,product_id,location_id,reference_type,reference_id,quantity,status,expires_at
  ) VALUES(p_business_id,p_product_id,p_location_id,p_reference_type,p_reference_id,p_quantity,'reserved',p_expires_at)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_release_stock_reservation(p_business_id uuid,p_reservation_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  UPDATE public.avenize_stock_reservations SET status='released',released_at=now()
  WHERE id=p_reservation_id AND business_id=p_business_id AND status='reserved';
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_allocate_payment(
  p_business_id uuid,p_payment_reference text,p_invoice_id uuid,p_amount numeric,p_currency text DEFAULT 'NGN'
) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE; v_id uuid; v_balance numeric;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  IF p_amount<=0 THEN RAISE EXCEPTION 'Allocation must be positive'; END IF;
  SELECT GREATEST(COALESCE(balance,total),0) INTO v_balance FROM public.invoices
  WHERE id=p_invoice_id AND business_id=p_business_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Invoice not found'; END IF;
  IF p_amount>v_balance THEN RAISE EXCEPTION 'Allocation exceeds invoice balance'; END IF;
  INSERT INTO public.avenize_payment_allocations(
    business_id,payment_reference,invoice_id,allocated_amount,currency,allocated_at
  ) VALUES(p_business_id,p_payment_reference,p_invoice_id,p_amount,p_currency,now()) RETURNING id INTO v_id;
  UPDATE public.invoices SET amount_paid=COALESCE(amount_paid,0)+p_amount,
    balance=GREATEST(COALESCE(balance,total)-p_amount,0),
    status=CASE WHEN GREATEST(COALESCE(balance,total)-p_amount,0)=0 THEN 'paid' ELSE status END,
    updated_at=now()
  WHERE id=p_invoice_id AND business_id=p_business_id;
  RETURN v_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_close_fiscal_period(p_business_id uuid,p_period_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  UPDATE public.avenize_fiscal_periods SET status='closed',closed_at=now(),closed_by=v_actor.user_id
  WHERE id=p_period_id AND business_id=p_business_id AND status<>'closed';
  RETURN FOUND;
END;
$$;

CREATE OR REPLACE FUNCTION public.avenize_reconcile_bank_account(p_business_id uuid,p_reconciliation_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY INVOKER SET search_path=public,extensions,pg_temp
AS $$
DECLARE v_actor public.staff%ROWTYPE; v_difference numeric;
BEGIN
  SELECT * INTO v_actor FROM public.staff s
  WHERE s.user_id=auth.uid() AND s.business_id=p_business_id
    AND s.is_active IS TRUE AND s.active IS TRUE LIMIT 1;
  IF v_actor.id IS NULL THEN RAISE EXCEPTION 'Business access denied'; END IF;
  SELECT statement_closing_balance-ledger_closing_balance INTO v_difference
  FROM public.avenize_bank_reconciliations
  WHERE id=p_reconciliation_id AND business_id=p_business_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Reconciliation not found'; END IF;
  UPDATE public.avenize_bank_reconciliations SET difference=v_difference,
    status=CASE WHEN v_difference=0 THEN 'reconciled' ELSE 'exception' END,
    reconciled_by=CASE WHEN v_difference=0 THEN v_actor.user_id ELSE NULL END,
    reconciled_at=CASE WHEN v_difference=0 THEN now() ELSE NULL END
  WHERE id=p_reconciliation_id AND business_id=p_business_id;
  RETURN v_difference=0;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_post_inventory_movement(uuid,uuid,uuid,text,numeric,numeric,text,uuid) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_reserve_stock(uuid,uuid,uuid,numeric,text,uuid,timestamptz) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_release_stock_reservation(uuid,uuid) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_allocate_payment(uuid,text,uuid,numeric,text) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_close_fiscal_period(uuid,uuid) FROM PUBLIC,anon;
REVOKE EXECUTE ON FUNCTION public.avenize_reconcile_bank_account(uuid,uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_post_inventory_movement(uuid,uuid,uuid,text,numeric,numeric,text,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_reserve_stock(uuid,uuid,uuid,numeric,text,uuid,timestamptz) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_release_stock_reservation(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_allocate_payment(uuid,text,uuid,numeric,text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_close_fiscal_period(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.avenize_reconcile_bank_account(uuid,uuid) TO authenticated;
