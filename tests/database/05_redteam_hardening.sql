-- Red-team hardening regression checks.
-- Run with: psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/05_redteam_hardening.sql
BEGIN;

DO $$
DECLARE v_ok boolean;
BEGIN
  SELECT has_function_privilege('authenticated','public.sector_module_usage()','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: authenticated can execute sector_module_usage'; END IF;
  SELECT has_function_privilege('anon','public.sector_module_usage()','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: anon can execute sector_module_usage'; END IF;
END $$;

DO $$
DECLARE v_ok boolean;
BEGIN
  SELECT has_function_privilege('authenticated','public.generate_api_key(text)','EXECUTE') INTO v_ok;
  IF NOT v_ok THEN RAISE EXCEPTION 'FAIL: authenticated cannot invoke guarded generate_api_key'; END IF;
  SELECT has_function_privilege('anon','public.generate_api_key(text)','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: anon can execute generate_api_key'; END IF;
END $$;

DO $$
DECLARE v_ok boolean;
BEGIN
  SELECT has_function_privilege('authenticated','public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid)','EXECUTE') INTO v_ok;
  IF NOT v_ok THEN RAISE EXCEPTION 'FAIL: authenticated cannot invoke guarded create_invoice'; END IF;
  SELECT has_function_privilege('anon','public.create_invoice(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid)','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: anon can execute create_invoice'; END IF;
  SELECT has_function_privilege('authenticated','public.create_invoice_for_contact(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid,uuid)','EXECUTE') INTO v_ok;
  IF NOT v_ok THEN RAISE EXCEPTION 'FAIL: authenticated cannot invoke guarded create_invoice_for_contact'; END IF;
  SELECT has_function_privilege('anon','public.create_invoice_for_contact(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid,uuid)','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: anon can execute create_invoice_for_contact'; END IF;
  SELECT has_function_privilege('authenticated','public.record_invoice_payment(uuid,numeric,text,text,uuid)','EXECUTE') INTO v_ok;
  IF NOT v_ok THEN RAISE EXCEPTION 'FAIL: authenticated cannot invoke guarded record_invoice_payment'; END IF;
  SELECT has_function_privilege('anon','public.record_invoice_payment(uuid,numeric,text,text,uuid)','EXECUTE') INTO v_ok;
  IF v_ok THEN RAISE EXCEPTION 'FAIL: anon can execute record_invoice_payment'; END IF;
END $$;


DO $invoice_staff_identity$
DECLARE
  v_definition text;
BEGIN
  v_definition := pg_get_functiondef(
    'public.create_invoice_for_contact(text,jsonb,numeric,boolean,numeric,text,text,text,text,timestamptz,boolean,text,text,uuid,uuid,uuid)'::regprocedure
  );
  IF position('p_currency, v_staff.id' IN v_definition) = 0 THEN
    RAISE EXCEPTION 'FAIL: contact-aware invoice wrapper does not derive staff attribution from authenticated session';
  END IF;
  RAISE NOTICE 'ok - contact-aware invoice attribution uses authenticated staff identity';
END
$invoice_staff_identity$;

ROLLBACK;
