-- Module gate behaviour matrix — authorization, not just migration success.
--
-- A migration that applies proves nothing about access. These five cases are
-- the approved policy:
--   configured + ready      -> allowed subject to entitlement
--   configured + not ready  -> denied
--   not configured          -> allowed (permissive default, reported as unconfigured)
--   not entitled            -> denied
--   other business          -> denied
\set ON_ERROR_STOP on

DO $m$
DECLARE
  v_user uuid := gen_random_uuid();
  v_biz  uuid;
  v_other uuid := gen_random_uuid();
  v_org  uuid := gen_random_uuid();
  v_flag boolean;
  v_conf boolean;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, 'gate-matrix@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user::text, 'role', 'authenticated')::text, true);
  PERFORM public.create_business_and_owner('Gate Co', 'professional_services', 'Owner', 'Founder');
  SELECT s.business_id INTO v_biz FROM public.staff s WHERE s.user_id = v_user;

  -- probe modules
  INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name)
  VALUES ('zz_ready', 0, 'Ready probe') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name)
  VALUES ('zz_notready', 0, 'Not-ready probe') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_status (module_key, ready) VALUES ('zz_ready', true)
  ON CONFLICT (module_key) DO UPDATE SET ready = true;
  INSERT INTO public.module_status (module_key, ready) VALUES ('zz_notready', false)
  ON CONFLICT (module_key) DO UPDATE SET ready = false;

  -- 1. configured + ready -> allowed
  SELECT (public.can_access_module(v_biz,'zz_ready')->>'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT TRUE THEN RAISE EXCEPTION 'FAIL: configured+ready was denied'; END IF;
  RAISE NOTICE 'PASS: configured and ready is allowed';

  -- 2. configured + not ready -> denied
  SELECT (public.can_access_module(v_biz,'zz_notready')->>'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT FALSE THEN RAISE EXCEPTION 'FAIL: configured+not-ready was allowed'; END IF;
  RAISE NOTICE 'PASS: configured but not ready is denied';

  -- 3. not configured -> permissive, and reported as unconfigured
  SELECT (public.can_access_module(v_biz,'zz_unconfigured')->>'can_access')::boolean INTO v_flag;
  SELECT (public.can_access_module(v_biz,'zz_unconfigured')->>'configured')::boolean INTO v_conf;
  IF v_flag IS NOT TRUE THEN RAISE EXCEPTION 'FAIL: unconfigured module became inaccessible'; END IF;
  IF v_conf IS NOT FALSE THEN RAISE EXCEPTION 'FAIL: unconfigured module not reported as unconfigured'; END IF;
  RAISE NOTICE 'PASS: unconfigured module is allowed and reported as unconfigured';

  -- 4. not entitled -> denied
  -- create_business_and_owner already provisions the entitlements row; update it.
  UPDATE public.business_entitlements SET features = jsonb_build_object('zz_ready', false)
   WHERE business_id = v_biz;
  SELECT (public.can_access_module(v_biz,'zz_ready')->>'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT FALSE THEN RAISE EXCEPTION 'FAIL: an unentitled module was allowed'; END IF;
  RAISE NOTICE 'PASS: an unentitled module is denied';

  -- 5. another business -> denied
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Gate Other Org');
  INSERT INTO public.businesses (id, name, organization_id) VALUES (v_other, 'Gate Other', v_org);
  BEGIN
    PERFORM public.can_access_module(v_other,'zz_ready');
    RAISE EXCEPTION 'FAIL: cross-business module access was allowed';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'PASS: cross-business module access is denied';
  END;

  -- teardown
  DELETE FROM public.business_entitlements WHERE business_id = v_biz;
  DELETE FROM public.module_status WHERE module_key IN ('zz_ready','zz_notready');
  DELETE FROM public.module_plan_tiers WHERE module_key IN ('zz_ready','zz_notready');
  DELETE FROM public.staff WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id IN (v_biz, v_other);
  DELETE FROM public.organizations WHERE id = v_org;
  DELETE FROM auth.users WHERE id = v_user;
  RAISE NOTICE 'MODULE GATE MATRIX: ALL CASES PASSED';
END;
$m$;
