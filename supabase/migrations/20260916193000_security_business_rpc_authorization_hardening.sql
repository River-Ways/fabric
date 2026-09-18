-- Red-team closure: SECURITY DEFINER RPCs accepting p_business_id must bind to tenant membership.
DO $$ DECLARE r record; d text; pos integer; needle text; revpos integer; BEGIN
  FOR r IN SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prosecdef AND has_function_privilege('authenticated',p.oid,'EXECUTE') AND p.proargnames @> ARRAY['p_business_id']::text[] AND p.prosrc NOT ILIKE '%auth.uid()%' AND p.prosrc NOT ILIKE '%assert_business_access%' AND p.proname NOT IN ('get_public_profile','get_invite_info') AND p.prolang=(SELECT oid FROM pg_language WHERE lanname='plpgsql') LOOP
    SELECT pg_get_functiondef(r.oid) INTO d; pos:=strpos(lower(d),'begin');
    IF pos>0 THEN d:=overlay(d placing 'BEGIN'||E'\n  PERFORM public.assert_business_access(p_business_id);' from pos for 5); EXECUTE d; END IF;
  END LOOP;
  needle:='EXCEPTION WHEN OTHERS THEN';
  FOR r IN SELECT p.oid FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prosecdef AND has_function_privilege('authenticated',p.oid,'EXECUTE') AND p.proargnames @> ARRAY['p_business_id']::text[] AND p.prosrc ILIKE '%authorized%' AND p.prosrc ILIKE '%EXCEPTION WHEN OTHERS%' LOOP
    SELECT pg_get_functiondef(r.oid) INTO d; revpos:=strpos(reverse(d),reverse(needle));
    IF revpos>0 THEN pos:=length(d)-revpos-length(needle)+2; d:=overlay(d placing 'EXCEPTION WHEN SQLSTATE ''42501'' THEN RAISE;'||E'\n  WHEN OTHERS THEN' from pos for length(needle)); EXECUTE d; END IF;
  END LOOP;
END $$;

DO $$ DECLARE fn text; BEGIN
  FOREACH fn IN ARRAY ARRAY['onboarding_funnel(uuid)','copilot_daily_usage(uuid)','ignored_automations(uuid)','said_vs_used(uuid)','feature_activation(uuid)','quick_turnoff(uuid)','workflow_funnel(uuid)'] LOOP
    IF to_regprocedure('public.'||fn) IS NOT NULL THEN EXECUTE 'ALTER FUNCTION public.'||fn||' SECURITY INVOKER'; END IF;
  END LOOP;
END $$;

DO $$ DECLARE oid_ oid; d text; pos integer; BEGIN
  oid_:=to_regprocedure('public.get_context_pricing(uuid,text)');
  IF oid_ IS NULL THEN RETURN; END IF;
  SELECT pg_get_functiondef(oid_) INTO d; pos:=strpos(lower(d),'begin');
  IF pos>0 AND d NOT ILIKE '%assert_business_access%' THEN d:=overlay(d placing 'BEGIN'||E'\n  PERFORM public.assert_business_access(p_business_id);' from pos for 5); EXECUTE d; END IF;
END $$;