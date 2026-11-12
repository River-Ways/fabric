-- Invoice payment RPC must derive tenant from the locked invoice and require active authority.
BEGIN;

DO $invoice_payment_contract$
DECLARE
  v_definition text;
  v_invoice_lookup integer;
  v_actor_lookup integer;
BEGIN
  SELECT pg_get_functiondef(
    'public.record_invoice_payment(uuid,numeric,text,text,uuid)'::regprocedure
  ) INTO v_definition;

  v_invoice_lookup := position('FROM public.invoices' IN v_definition);
  v_actor_lookup := position('FROM public.staff s' IN v_definition);

  IF v_invoice_lookup = 0 OR v_actor_lookup = 0
     OR v_invoice_lookup >= v_actor_lookup
     OR position('FOR UPDATE' IN v_definition) = 0
     OR position('v_bid := v_invoice.business_id' IN v_definition) = 0
     OR position('s.user_id = auth.uid()' IN v_definition) = 0
     OR position('s.business_id = v_bid' IN v_definition) = 0
     OR position('COALESCE(s.is_active, s.active, true)' IN v_definition) = 0
     OR position('COALESCE(s.active, s.is_active, true)' IN v_definition) = 0
     OR position('v_staff.role NOT IN (''owner'',''admin'',''manager'')' IN v_definition) = 0
     OR position('OVERPAYMENT_NOT_ALLOWED' IN v_definition) = 0
     OR position('DUPLICATE_PAYMENT_REFERENCE' IN v_definition) = 0
     OR position('AND invoice_id = p_invoice_id' IN v_definition) = 0
     OR position('PAYMENT_REFERENCE_CONFLICT' IN v_definition) = 0
     OR position('v_existing.amount IS DISTINCT FROM p_amount' IN v_definition) = 0
     OR position('v_existing.payment_method IS DISTINCT FROM v_method' IN v_definition) = 0
     OR position('idempotent' IN v_definition) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: invoice payment must lock target first, authorize active tenant finance actor and preserve payment controls';
  END IF;

  RAISE NOTICE
    'PASS: invoice payment actor authority is scoped to the locked invoice business';
END
$invoice_payment_contract$;

ROLLBACK;
