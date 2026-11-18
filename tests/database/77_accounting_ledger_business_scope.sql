-- Accounting ledger RPCs must resolve a strictly active actor in p_business_id.
BEGIN;
DO $ledger_business_scope$
DECLARE
  v_def text;
  v_signature text;
  v_signatures text[] := ARRAY[
    'public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text)',
    'public.avenize_post_inventory_movement(uuid,uuid,uuid,text,numeric,numeric,text,uuid)',
    'public.avenize_reserve_stock(uuid,uuid,uuid,numeric,text,uuid,timestamptz)',
    'public.avenize_release_stock_reservation(uuid,uuid)',
    'public.avenize_allocate_payment(uuid,text,uuid,numeric,text)',
    'public.avenize_close_fiscal_period(uuid,uuid)',
    'public.avenize_reconcile_bank_account(uuid,uuid)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_signatures LOOP
    EXECUTE format('SELECT pg_get_functiondef(%L::regprocedure)',v_signature) INTO v_def;
    IF position('s.user_id=auth.uid()' IN v_def)=0
       OR position('s.business_id=p_business_id' IN v_def)=0
       OR position('s.is_active IS TRUE' IN v_def)=0
       OR position('s.active IS TRUE' IN v_def)=0
       OR position('get_current_staff()' IN v_def)>0 THEN
      RAISE EXCEPTION 'TEST FAIL: % does not enforce explicit active business membership',v_signature;
    END IF;
  END LOOP;
  IF position('v_actor.user_id' IN pg_get_functiondef(
       'public.avenize_post_journal_entry(uuid,date,text,jsonb,text,text,uuid,text,text)'::regprocedure
     ))=0
     OR position('v_actor.user_id' IN pg_get_functiondef(
       'public.avenize_close_fiscal_period(uuid,uuid)'::regprocedure
     ))=0
     OR position('v_actor.user_id' IN pg_get_functiondef(
       'public.avenize_reconcile_bank_account(uuid,uuid)'::regprocedure
     ))=0 THEN
    RAISE EXCEPTION 'TEST FAIL: ledger audit actor is not derived from the authorized membership';
  END IF;
  RAISE NOTICE 'PASS: all seven accounting ledger RPCs require active target-business membership';
END;
$ledger_business_scope$;
ROLLBACK;
