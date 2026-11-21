BEGIN;

DO $test$
DECLARE
  v_def text := pg_get_functiondef('public.register_for_event(uuid,text,text,text,text,jsonb)'::regprocedure);
BEGIN
  IF has_function_privilege('anon','public.register_for_event(uuid,text,text,text,text,jsonb)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.register_for_event(uuid,text,text,text,text,jsonb)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: event registration role boundary changed';
  END IF;

  IF v_def NOT LIKE '%auth.uid() IS NULL%'
     OR v_def NOT LIKE '%check_edge_rate_limit%'
     OR v_def NOT LIKE '%event-registration-user:%'
     OR v_def NOT LIKE '%business_id = v_staff.business_id%'
     OR v_def NOT LIKE '%FOR UPDATE%'
     OR v_def NOT LIKE '%v_staff.id%'
     OR v_def NOT LIKE '%Already registered for this event%'
     OR v_def NOT LIKE '%waitlist_count = COALESCE(waitlist_count, 0) + 1%'
     OR v_def NOT LIKE '%octet_length(v_answers::text) > 16384%' THEN
    RAISE EXCEPTION 'TEST FAIL: event registration tenant, identity, rate-limit or capacity guard missing';
  END IF;
END
$test$;

ROLLBACK;
