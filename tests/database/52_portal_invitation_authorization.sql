BEGIN;

DO $test$
DECLARE
  v_gen text := pg_get_functiondef('public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)'::regprocedure);
  v_get text := pg_get_functiondef('public.get_portal_invitation(text)'::regprocedure);
BEGIN
  IF has_function_privilege('anon','public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.generate_portal_invitation(text,text,boolean,boolean,boolean,boolean)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: portal invitation creation role boundary changed';
  END IF;

  IF v_gen NOT LIKE '%check_edge_rate_limit%'
     OR v_gen NOT LIKE '%portal_invitation_create%'
     OR v_gen NOT LIKE '%owner%admin%manager%'
     OR v_gen NOT LIKE '%length(btrim(p_email))>254%'
     OR v_gen NOT LIKE '%A pending portal invitation already exists%'
     OR v_gen NOT LIKE '%/portal/invite/%'
     OR v_gen LIKE '%public.app_config%' THEN
    RAISE EXCEPTION 'TEST FAIL: portal invitation creator is not rate-limited or still depends on missing app_config';
  END IF;

  IF v_get NOT LIKE '%^[0-9a-f]{64}$%'
     OR has_function_privilege('anon','public.get_portal_invitation(text)','EXECUTE')
     OR has_function_privilege('authenticated','public.get_portal_invitation(text)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.get_portal_invitation(text)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: portal invitation lookup is not strict-token/service-role-only';
  END IF;

  IF to_regprocedure('public.queue_portal_invitation_email(uuid,text)') IS NOT NULL
     AND (has_function_privilege('anon','public.queue_portal_invitation_email(uuid,text)','EXECUTE')
       OR has_function_privilege('authenticated','public.queue_portal_invitation_email(uuid,text)','EXECUTE')
       OR NOT has_function_privilege('service_role','public.queue_portal_invitation_email(uuid,text)','EXECUTE')) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy portal email RPC remains client-callable';
  END IF;
END
$test$;

ROLLBACK;
