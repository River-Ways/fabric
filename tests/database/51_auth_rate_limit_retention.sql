BEGIN;

DO $test$
DECLARE
  v_deleted integer;
BEGIN
  IF has_function_privilege('anon','public.cleanup_auth_rate_limits(integer)','EXECUTE')
     OR has_function_privilege('authenticated','public.cleanup_auth_rate_limits(integer)','EXECUTE')
     OR NOT has_function_privilege('service_role','public.cleanup_auth_rate_limits(integer)','EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: rate-limit cleanup is not service-role-only';
  END IF;

  INSERT INTO public.auth_rate_limits(identifier,action,attempts,last_attempted_at,locked_until)
  VALUES ('__cleanup_test_old__','cleanup_test',4,now()-interval '10 days',now()-interval '9 days')
  ON CONFLICT (identifier,action) DO UPDATE
    SET attempts=EXCLUDED.attempts,last_attempted_at=EXCLUDED.last_attempted_at,locked_until=EXCLUDED.locked_until;

  INSERT INTO public.auth_rate_limits(identifier,action,attempts,last_attempted_at,locked_until)
  VALUES ('__cleanup_test_recent__','cleanup_test',1,now(),NULL)
  ON CONFLICT (identifier,action) DO UPDATE
    SET attempts=EXCLUDED.attempts,last_attempted_at=EXCLUDED.last_attempted_at,locked_until=EXCLUDED.locked_until;

  v_deleted := public.cleanup_auth_rate_limits(7);
  IF v_deleted < 1 THEN
    RAISE EXCEPTION 'TEST FAIL: expired rate-limit row was not removed';
  END IF;
  IF EXISTS (SELECT 1 FROM public.auth_rate_limits WHERE identifier='__cleanup_test_old__' AND action='cleanup_test') THEN
    RAISE EXCEPTION 'TEST FAIL: expired rate-limit row remains';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM public.auth_rate_limits WHERE identifier='__cleanup_test_recent__' AND action='cleanup_test') THEN
    RAISE EXCEPTION 'TEST FAIL: recent rate-limit state was removed';
  END IF;

  IF to_regclass('cron.job') IS NOT NULL
     AND NOT EXISTS (SELECT 1 FROM cron.job WHERE jobname='avenize-auth-rate-limit-cleanup') THEN
    RAISE EXCEPTION 'TEST FAIL: rate-limit cleanup cron job is missing';
  END IF;
END
$test$;

ROLLBACK;
