BEGIN;

DO $test$
DECLARE
  v_def text := pg_get_functiondef('public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)'::regprocedure);
BEGIN
  IF has_function_privilege('anon','public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.book_appointment_by_slug(text,uuid,text,text,timestamptz,text,text,uuid)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: public booking RPC role boundary changed';
  END IF;

  IF v_def NOT LIKE '%auth.uid()%'
     OR v_def NOT LIKE '%check_edge_rate_limit%'
     OR v_def NOT LIKE '%appointment_booking%'
     OR v_def NOT LIKE '%s.business_id = v_business_id%'
     OR v_def NOT LIKE '%COALESCE(s.is_active, s.active, true)%'
     OR v_def NOT LIKE '%DO NOTHING%'
     OR v_def NOT LIKE '%length(btrim(p_name)) > 120%'
     OR v_def NOT LIKE '%length(btrim(p_email)) > 254%'
     OR v_def NOT LIKE '%p_start_time <= now()%' THEN
    RAISE EXCEPTION 'TEST FAIL: booking rate limit, tenant validation or input bounds missing';
  END IF;

  IF v_def LIKE '%DO UPDATE SET business_name = EXCLUDED.business_name%' THEN
    RAISE EXCEPTION 'TEST FAIL: public booking can overwrite existing client identity';
  END IF;
END
$test$;

ROLLBACK;
