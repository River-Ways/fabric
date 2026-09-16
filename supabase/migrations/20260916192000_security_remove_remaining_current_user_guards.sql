-- Remove current_user from privileged verification authorization.
-- Caller identity is represented by JWT claims; current_user is the SECURITY DEFINER owner.
DO $$
DECLARE r record; d text;
BEGIN
  FOR r IN SELECT oid FROM pg_proc WHERE oid IN (
    'public.verify_business_os_journeys(uuid)'::regprocedure,
    'public.verify_business_os_downstream_effects(uuid)'::regprocedure,
    'public.verify_business_os_transaction_chains(uuid)'::regprocedure
  ) LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;
    d := replace(d, 'IF current_user <> ''postgres'' AND v_role <> ''service_role'' AND NOT public.is_platform_admin() THEN RAISE EXCEPTION ''platform admin required'' USING ERRCODE=''42501''; END IF;', 'IF v_role <> ''service_role'' AND NOT public.is_platform_admin() THEN RAISE EXCEPTION ''platform admin required'' USING ERRCODE=''42501''; END IF;');
    d := replace(d, 'IF current_user <> ''postgres'' AND current_setting(''request.jwt.claim.role'',true) <> ''service_role'' AND NOT public.is_platform_admin() THEN RAISE EXCEPTION ''platform admin required'' USING ERRCODE=''42501''; END IF;', 'IF current_setting(''request.jwt.claim.role'',true) <> ''service_role'' AND NOT public.is_platform_admin() THEN RAISE EXCEPTION ''platform admin required'' USING ERRCODE=''42501''; END IF;');
    EXECUTE d;
  END LOOP;
END $$;
