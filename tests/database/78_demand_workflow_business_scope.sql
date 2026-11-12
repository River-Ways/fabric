-- Demand-chain RPCs must resolve a target tenant and require active membership there.
BEGIN;
DO $demand_scope$
DECLARE v_def text; v_signature text;
  v_signatures text[]:=ARRAY[
    'public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb)',
    'public.create_quote(uuid,text,jsonb,uuid,numeric,numeric,timestamptz,uuid)',
    'public.create_sales_order(uuid,uuid,uuid,uuid,jsonb,numeric,text,uuid)',
    'public.transition_demand(text,uuid,text,text)',
    'public.transition_demand(uuid,text,text)',
    'public.demand_pipeline(uuid)',
    'public.demand_revenue(uuid,timestamptz,timestamptz)'
  ];
BEGIN
  FOREACH v_signature IN ARRAY v_signatures LOOP
    EXECUTE format('SELECT pg_get_functiondef(%L::regprocedure)',v_signature) INTO v_def;
    IF position('s.user_id=auth.uid()' IN v_def)=0
       OR (CASE WHEN v_signature IN ('public.demand_pipeline(uuid)','public.demand_revenue(uuid,timestamptz,timestamptz)')
                THEN position('s.business_id=p_business' IN v_def)=0
                ELSE position('s.business_id=v_business' IN v_def)=0 END)
       OR position('s.is_active IS TRUE' IN v_def)=0
       OR position('s.active IS TRUE' IN v_def)=0
       OR position('get_current_staff()' IN v_def)>0 THEN
      RAISE EXCEPTION 'TEST FAIL: % lacks strict target-business membership',v_signature;
    END IF;
  END LOOP;
  IF position('actor_staff_id' IN pg_get_functiondef(
       'public.create_lead_request(uuid,text,text,text,uuid,numeric,text,numeric,text,jsonb)'::regprocedure
     ))=0
     OR position('v_actor.id' IN pg_get_functiondef(
       'public.transition_demand(text,uuid,text,text)'::regprocedure
     ))=0
     OR position('FOR UPDATE' IN pg_get_functiondef(
       'public.create_sales_order(uuid,uuid,uuid,uuid,jsonb,numeric,text,uuid)'::regprocedure
     ))=0 THEN
    RAISE EXCEPTION 'TEST FAIL: demand workflow actor/audit or order-lock contract missing';
  END IF;
  RAISE NOTICE 'PASS: demand chain and intelligence RPCs require active target-business membership';
END;
$demand_scope$;
ROLLBACK;
