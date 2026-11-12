-- Receipt lifecycle RPCs must bind every operation to the target business.
BEGIN;

DO $receipt_business_scope$
DECLARE
  v_upload text;
  v_extract text;
  v_confirm text;
  v_reject text;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_receipt_upload_path(text,uuid)'::regprocedure
  ) INTO v_upload;
  SELECT pg_get_functiondef(
    'public.finalize_receipt_extraction(uuid,text,jsonb)'::regprocedure
  ) INTO v_extract;
  SELECT pg_get_functiondef(
    'public.confirm_receipt(uuid)'::regprocedure
  ) INTO v_confirm;
  SELECT pg_get_functiondef(
    'public.reject_receipt(uuid)'::regprocedure
  ) INTO v_reject;

  IF to_regprocedure('public.create_receipt_upload_path(text)') IS NOT NULL
     OR position('p_business_id' IN v_upload) = 0
     OR position('s.user_id = auth.uid()' IN v_upload) = 0
     OR position('s.business_id = p_business_id' IN v_upload) = 0
     OR position('COALESCE(s.is_active, true)' IN v_upload) = 0
     OR position('COALESCE(s.active, true)' IN v_upload) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: receipt upload must require an explicit business and active caller membership';
  END IF;

  IF position('FROM public.receipt_documents' IN v_extract) = 0
     OR position('FOR UPDATE' IN v_extract) = 0
     OR position('s.business_id = v_receipt.business_id' IN v_extract) = 0
     OR position('s.user_id = auth.uid()' IN v_extract) = 0
     OR position('COALESCE(s.is_active, true)' IN v_extract) = 0
     OR position('status IN (''uploaded'', ''processing'', ''extracted'')' IN v_extract) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: receipt extraction must lock target and authorize active tenant membership';
  END IF;

  IF position('FOR UPDATE' IN v_confirm) = 0
     OR position('s.business_id = v_receipt.business_id' IN v_confirm) = 0
     OR position('s.user_id = auth.uid()' IN v_confirm) = 0
     OR position('COALESCE(s.is_active, true)' IN v_confirm) = 0
     OR position('linked_transaction_id = v_entry_id' IN v_confirm) = 0
     OR position('status = ''confirmed''' IN v_confirm) = 0
     OR position('v_receipt.status = ''confirmed''' IN v_confirm) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: receipt confirmation must be tenant-authorized, locked and idempotent';
  END IF;

  IF position('FOR UPDATE' IN v_reject) = 0
     OR position('s.business_id = v_receipt.business_id' IN v_reject) = 0
     OR position('s.user_id = auth.uid()' IN v_reject) = 0
     OR position('COALESCE(s.is_active, true)' IN v_reject) = 0
     OR position('status IN (''uploaded'', ''processing'', ''extracted'')' IN v_reject) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: receipt rejection must lock target and authorize active tenant membership';
  END IF;

  RAISE NOTICE 'PASS: receipt lifecycle RPCs are scoped to the target business';
END
$receipt_business_scope$;

ROLLBACK;
