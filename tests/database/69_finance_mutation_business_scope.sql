-- Contract tests for finance RPC tenant resolution.
BEGIN;

DO $finance_contract$
DECLARE
  v_approve text;
  v_receipt text;
BEGIN
  SELECT pg_get_functiondef(
    'public.approve_expense_claim(uuid,uuid,text)'::regprocedure
  ) INTO v_approve;
  SELECT pg_get_functiondef(
    'public.finalize_receipt_extraction(uuid,text,jsonb)'::regprocedure
  ) INTO v_receipt;

  IF position('FROM public.expense_claims' IN v_approve) = 0
     OR position('FROM public.get_current_staff() cs' IN v_approve) = 0
     OR position('cs.business_id' IN v_approve) = 0
     OR position('v_claim.staff_id' IN v_approve) = 0
     OR position('FROM public.expense_claims' IN v_approve)
        >= position('FROM public.get_current_staff() cs' IN v_approve) THEN
    RAISE EXCEPTION
      'TEST FAIL: expense approval must resolve claim tenant before actor authority';
  END IF;

  IF position('FROM public.receipt_documents' IN v_receipt) = 0
     OR position('FROM public.get_current_staff() cs' IN v_receipt) = 0
     OR position('cs.business_id = v_receipt.business_id' IN v_receipt) = 0
     OR position('FROM public.receipt_documents' IN v_receipt)
        >= position('FROM public.get_current_staff() cs' IN v_receipt) THEN
    RAISE EXCEPTION
      'TEST FAIL: receipt extraction must resolve receipt tenant before actor authority';
  END IF;

  RAISE NOTICE
    'PASS: finance mutation actor lookups are bound to target business';
END
$finance_contract$;

ROLLBACK;
