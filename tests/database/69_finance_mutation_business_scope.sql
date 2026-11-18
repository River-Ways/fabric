-- Contract tests for finance RPC tenant and active-membership resolution.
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
     OR position('FROM public.staff s' IN v_approve) = 0
     OR position('s.business_id = v_claim.business_id' IN v_approve) = 0
     OR position('s.user_id = auth.uid()' IN v_approve) = 0
     OR position('s.is_active IS TRUE' IN v_approve) = 0
     OR position('s.active IS TRUE' IN v_approve) = 0
     OR position('p_approved_by IS DISTINCT FROM v_staff.id' IN v_approve) = 0
     OR position('approved_by = v_staff.id' IN v_approve) = 0
     OR position('v_staff.role IS NULL' IN v_approve) = 0
     OR position('claimant.business_id = v_claim.business_id' IN v_approve) = 0
     OR position('claimant.id = v_claim.staff_id' IN v_approve) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: expense approval must preserve writes and resolve an active actor in the claim business';
  END IF;

  IF position('FROM public.receipt_documents' IN v_receipt) = 0
     OR position('FROM public.staff s' IN v_receipt) = 0
     OR position('s.business_id = v_receipt.business_id' IN v_receipt) = 0
     OR position('s.user_id = auth.uid()' IN v_receipt) = 0
     OR position('s.is_active IS TRUE' IN v_receipt) = 0
     OR position('s.active IS TRUE' IN v_receipt) = 0
     OR position('status IN (''uploaded'',''processing'',''extracted'')' IN v_receipt) = 0
     OR position('Receipt not found or already confirmed.' IN v_receipt) = 0 THEN
    RAISE EXCEPTION
      'TEST FAIL: receipt extraction must preserve status contract and conceal cross-tenant receipt existence';
  END IF;

  RAISE NOTICE
    'PASS: finance RPCs resolve active actors in the target tenant and preserve existing write contracts';
END
$finance_contract$;

ROLLBACK;
