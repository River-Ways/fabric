-- Contract regression for the final SECURITY DEFINER invoice RPC capability closure.
-- This verifies the database definitions and grants, not merely the frontend gate.

BEGIN;

DO $test$
DECLARE
  v_create_oid oid;
  v_payment_oid oid;
  v_create_definition text;
  v_payment_definition text;
BEGIN
  v_create_oid := to_regprocedure(
    'public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid)'
  );
  v_payment_oid := to_regprocedure(
    'public.record_invoice_payment(uuid,numeric,text,text,uuid)'
  );

  IF v_create_oid IS NULL OR v_payment_oid IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: expected invoice RPC signature is missing';
  END IF;

  v_create_definition := upper(pg_get_functiondef(v_create_oid));
  v_payment_definition := upper(pg_get_functiondef(v_payment_oid));

  IF position('V_STAFF.ROLE NOT IN (''OWNER'', ''ADMIN'', ''MANAGER'')' IN v_create_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invoice does not enforce invoices.create capability';
  END IF;

  IF position('V_STAFF.ROLE NOT IN (''OWNER'', ''ADMIN'')' IN v_payment_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: record_invoice_payment does not enforce invoices.approve capability';
  END IF;

  IF position('P_STAFF_ID IS DISTINCT FROM V_STAFF.ID' IN v_create_definition) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: create_invoice permits unguarded staff attribution';
  END IF;

  IF has_function_privilege('anon', v_create_oid, 'EXECUTE')
     OR has_function_privilege('anon', v_payment_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anon retains invoice mutation RPC execution';
  END IF;

  IF NOT has_function_privilege('authenticated', v_create_oid, 'EXECUTE')
     OR NOT has_function_privilege('authenticated', v_payment_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: authenticated invoice RPC grants were removed unexpectedly';
  END IF;

  RAISE NOTICE 'PASS: invoice RPC capability and execute-grant contracts';
END;
$test$;

ROLLBACK;
