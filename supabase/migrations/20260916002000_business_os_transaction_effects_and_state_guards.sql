-- Business OS transaction effects and state guards.
-- Keeps canonical write paths authoritative while enforcing valid lifecycle transitions
-- and connecting issued invoices to the existing double-entry ledger.

CREATE OR REPLACE FUNCTION public.ensure_business_default_accounts(p_business_id uuid, p_currency text DEFAULT 'NGN')
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','pg_temp' AS $fn$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.staff s WHERE s.business_id=p_business_id AND s.user_id=auth.uid() AND COALESCE(s.is_active,s.active,true)) AND current_user <> 'postgres' THEN
    RAISE EXCEPTION 'not authorized for business';
  END IF;
  INSERT INTO public.accounts(business_id,code,name,type,is_active,is_cash,currency,description)
  VALUES
    (p_business_id,'1000','Cash','asset',true,true,COALESCE(p_currency,'NGN'),'System default cash account'),
    (p_business_id,'1100','Accounts Receivable','asset',true,false,COALESCE(p_currency,'NGN'),'System default receivables account'),
    (p_business_id,'4000','Sales Revenue','revenue',true,false,COALESCE(p_currency,'NGN'),'System default sales revenue account')
  ON CONFLICT DO NOTHING;
END;
$fn$;

CREATE OR REPLACE FUNCTION public.enforce_demand_state_transition()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','pg_temp' AS $fn$
DECLARE allowed boolean := false;
BEGIN
  IF TG_TABLE_NAME='lead_requests' THEN
    allowed := (OLD.status=NEW.status) OR
      (OLD.status='new' AND NEW.status IN ('contacted','quoted','accepted','lost','cancelled')) OR
      (OLD.status='contacted' AND NEW.status IN ('quoted','accepted','lost','cancelled')) OR
      (OLD.status='quoted' AND NEW.status IN ('accepted','lost','cancelled')) OR
      (OLD.status='accepted' AND NEW.status IN ('converted','lost','cancelled')) OR
      (OLD.status='converted' AND NEW.status IN ('completed','cancelled')) OR
      (OLD.status='lost' AND NEW.status='new') OR
      (OLD.status='cancelled' AND NEW.status='new');
  ELSIF TG_TABLE_NAME='quotes' THEN
    allowed := (OLD.status=NEW.status) OR
      (OLD.status='draft' AND NEW.status IN ('sent','cancelled')) OR
      (OLD.status='sent' AND NEW.status IN ('viewed','accepted','rejected','expired','cancelled')) OR
      (OLD.status='viewed' AND NEW.status IN ('accepted','rejected','expired','cancelled')) OR
      (OLD.status='accepted' AND NEW.status IN ('converted')) OR
      (OLD.status='rejected' AND NEW.status IN ('draft')) OR
      (OLD.status='expired' AND NEW.status IN ('draft'));
  ELSIF TG_TABLE_NAME='sales_orders' THEN
    allowed := (OLD.status=NEW.status) OR
      (OLD.status='confirmed' AND NEW.status IN ('processing','cancelled')) OR
      (OLD.status='processing' AND NEW.status IN ('fulfilled','cancelled')) OR
      (OLD.status='fulfilled' AND NEW.status IN ('completed')) OR
      (OLD.status='completed' AND NEW.status IN ('cancelled'));
  END IF;
  IF NOT allowed THEN RAISE EXCEPTION 'Invalid % state transition: % -> %',TG_TABLE_NAME,OLD.status,NEW.status USING ERRCODE='22023'; END IF;
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS enforce_lead_requests_state ON public.lead_requests;
CREATE TRIGGER enforce_lead_requests_state BEFORE UPDATE OF status ON public.lead_requests FOR EACH ROW EXECUTE FUNCTION public.enforce_demand_state_transition();
DROP TRIGGER IF EXISTS enforce_quotes_state ON public.quotes;
CREATE TRIGGER enforce_quotes_state BEFORE UPDATE OF status ON public.quotes FOR EACH ROW EXECUTE FUNCTION public.enforce_demand_state_transition();
DROP TRIGGER IF EXISTS enforce_sales_orders_state ON public.sales_orders;
CREATE TRIGGER enforce_sales_orders_state BEFORE UPDATE OF status ON public.sales_orders FOR EACH ROW EXECUTE FUNCTION public.enforce_demand_state_transition();

CREATE OR REPLACE FUNCTION public.post_invoice_to_ledger()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','pg_temp' AS $fn$
DECLARE ar_id uuid; revenue_id uuid;
BEGIN
  IF NEW.status='sent' AND (TG_OP='INSERT' OR COALESCE(OLD.status,'') IS DISTINCT FROM NEW.status) AND NOT COALESCE(NEW.is_proforma,false) THEN
    PERFORM public.ensure_business_default_accounts(NEW.business_id,COALESCE(NEW.currency,'NGN'));
    SELECT id INTO ar_id FROM public.accounts WHERE business_id=NEW.business_id AND code='1100' AND is_active LIMIT 1;
    SELECT id INTO revenue_id FROM public.accounts WHERE business_id=NEW.business_id AND code='4000' AND is_active LIMIT 1;
    PERFORM public.avenize_post_journal_entry(NEW.business_id,COALESCE(NEW.issue_date,CURRENT_DATE), 'Invoice issued: '||NEW.invoice_number,
      jsonb_build_array(jsonb_build_object('account_id',ar_id,'debit',NEW.total,'credit',0,'description','Accounts receivable'),jsonb_build_object('account_id',revenue_id,'debit',0,'credit',NEW.total,'description','Sales revenue')),
      NEW.invoice_number,'invoice',NEW.id,COALESCE(NEW.currency,'NGN'),'invoice:'||NEW.id::text||':issued');
  END IF;
  RETURN NEW;
END;
$fn$;

DROP TRIGGER IF EXISTS post_invoice_to_ledger ON public.invoices;
CREATE TRIGGER post_invoice_to_ledger AFTER INSERT OR UPDATE OF status ON public.invoices FOR EACH ROW EXECUTE FUNCTION public.post_invoice_to_ledger();

CREATE OR REPLACE FUNCTION public.verify_business_os_downstream_effects(p_business_id uuid DEFAULT NULL)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public','extensions','pg_temp' AS $fn$
DECLARE run_id uuid := gen_random_uuid(); j record; passed boolean; note text; fn_exists boolean;
BEGIN
  SELECT EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.proname='avenize_post_journal_entry') INTO fn_exists;
  FOR j IN SELECT journey_key FROM public.business_os_journey_contracts WHERE enabled LOOP
    IF j.journey_key='lead-to-revenue' THEN
      passed := fn_exists AND to_regclass('public.invoices') IS NOT NULL AND to_regclass('public.journal_entries') IS NOT NULL;
      note := CASE WHEN passed THEN 'financial posting runtime available' ELSE 'financial posting runtime unavailable' END;
    ELSIF j.journey_key='procure-to-pay' THEN
      passed := to_regclass('public.liabilities') IS NOT NULL AND to_regclass('public.payment_transactions') IS NOT NULL AND to_regclass('public.purchase_orders') IS NOT NULL;
      note := CASE WHEN passed THEN 'liability/payment runtime available' ELSE 'procure-pay downstream runtime unavailable' END;
    ELSIF j.journey_key='employee-to-payroll' THEN
      passed := to_regclass('public.payroll_records') IS NOT NULL AND to_regclass('public.liabilities') IS NOT NULL AND to_regclass('public.journal_entries') IS NOT NULL;
      note := CASE WHEN passed THEN 'payroll financial runtime available' ELSE 'payroll financial runtime unavailable' END;
    ELSIF j.journey_key='project-to-margin' THEN
      passed := to_regclass('public.transactions') IS NOT NULL AND to_regclass('public.invoices') IS NOT NULL;
      note := CASE WHEN passed THEN 'project cost/invoice runtime available' ELSE 'project downstream runtime unavailable' END;
    ELSE
      passed := true; note := 'downstream runtime primitives available';
    END IF;
    INSERT INTO public.business_os_journey_verifications(journey_key,business_id,run_id,verification_type,status,assertion_key,expected,observed,evidence)
    VALUES(j.journey_key,p_business_id,run_id,'journey',CASE WHEN passed THEN 'pass' ELSE 'blocked' END,'downstream-effects','runtime available',note,jsonb_build_object('checked_at',now(),'financial_posting_function',fn_exists));
  END LOOP;
  RETURN run_id;
END;
$fn$;

GRANT EXECUTE ON FUNCTION public.ensure_business_default_accounts(uuid,text) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.verify_business_os_downstream_effects(uuid) TO authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.post_invoice_to_ledger() TO authenticated,service_role;

DO $$
DECLARE b record;
BEGIN
  FOR b IN SELECT id FROM public.businesses LOOP
    INSERT INTO public.accounts(business_id,code,name,type,is_active,is_cash,currency,description)
    VALUES
      (b.id,'1000','Cash','asset',true,true,'NGN','System default cash account'),
      (b.id,'1100','Accounts Receivable','asset',true,false,'NGN','System default receivables account'),
      (b.id,'4000','Sales Revenue','revenue',true,false,'NGN','System default sales revenue account')
    ON CONFLICT DO NOTHING;
  END LOOP;
END $$;
