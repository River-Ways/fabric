-- Module gate authorization matrix (approved policy, measured against production).
\set ON_ERROR_STOP on
DO $m$
DECLARE
  v_user  uuid := gen_random_uuid();
  v_a     uuid;
  v_b     uuid := gen_random_uuid();
  v_c     uuid := gen_random_uuid();
  v_org_b uuid := gen_random_uuid();
  v_org_c uuid := gen_random_uuid();
  v_r     jsonb;
  v_raised boolean;
BEGIN
  INSERT INTO auth.users (id,email) VALUES (v_user,'gate-matrix@example.com');
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub',v_user::text,'role','authenticated')::text, true);
  PERFORM public.create_business_and_owner('Gate A','professional_services','Owner','Founder');
  SELECT s.business_id INTO v_a FROM public.staff s WHERE s.user_id=v_user;

  INSERT INTO public.organizations (id,name) VALUES (v_org_b,'Org B');
  INSERT INTO public.businesses (id,name,organization_id) VALUES (v_b,'Gate B',v_org_b);
  INSERT INTO public.organizations (id,name) VALUES (v_org_c,'Org C');
  INSERT INTO public.businesses (id,name,organization_id) VALUES (v_c,'Gate C',v_org_c);
  -- same user is a member of B as well (multi-business / subsidiary case)
  INSERT INTO public.staff (business_id,user_id,name,full_name,email,role,member_kind)
  VALUES (v_b,v_user,'Owner','Owner','gate-matrix@example.com','owner','owner');

  INSERT INTO public.module_plan_tiers (module_key,min_plan_tier,display_name)
  VALUES ('zz_ready',0,'R') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_plan_tiers (module_key,min_plan_tier,display_name)
  VALUES ('zz_notready',0,'N') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_status (module_key,ready) VALUES ('zz_ready',true)
    ON CONFLICT (module_key) DO UPDATE SET ready=true;
  INSERT INTO public.module_status (module_key,ready) VALUES ('zz_notready',false)
    ON CONFLICT (module_key) DO UPDATE SET ready=false;

  -- 1. configured + ready, entitlement key absent -> allowed
  v_r := public.can_access_module(v_a,'zz_ready');
  IF (v_r->>'can_access')::boolean IS NOT TRUE THEN RAISE EXCEPTION 'FAIL 1: %',v_r; END IF;
  RAISE NOTICE 'PASS 1: configured and ready is allowed';

  -- 2. configured + not ready -> denied
  v_r := public.can_access_module(v_a,'zz_notready');
  IF (v_r->>'can_access')::boolean IS NOT FALSE THEN RAISE EXCEPTION 'FAIL 2: %',v_r; END IF;
  RAISE NOTICE 'PASS 2: configured but not ready is denied (%)',v_r->>'reason';

  -- 3. module not configured -> allowed, reported unconfigured
  v_r := public.can_access_module(v_a,'zz_absent');
  IF (v_r->>'can_access')::boolean IS NOT TRUE OR (v_r->>'configured')::boolean IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL 3: %',v_r; END IF;
  RAISE NOTICE 'PASS 3: unconfigured module allowed and reported configured=false';

  -- 4c. empty features {} -> allowed, entitlement_configured=false
  UPDATE public.business_entitlements SET features='{}'::jsonb WHERE business_id=v_a;
  v_r := public.can_access_module(v_a,'zz_ready');
  IF (v_r->>'can_access')::boolean IS NOT TRUE
     OR (v_r->>'entitlement_configured')::boolean IS NOT FALSE THEN RAISE EXCEPTION 'FAIL 4c: %',v_r; END IF;
  RAISE NOTICE 'PASS 4c: empty features is permissive and reported entitlement_configured=false';

  -- 4a. key present and false -> denied
  UPDATE public.business_entitlements SET features='{"zz_ready": false}'::jsonb WHERE business_id=v_a;
  v_r := public.can_access_module(v_a,'zz_ready');
  IF (v_r->>'can_access')::boolean IS NOT FALSE OR v_r->>'reason' <> 'not_entitled' THEN
    RAISE EXCEPTION 'FAIL 4a: %',v_r; END IF;
  RAISE NOTICE 'PASS 4a: an explicitly excluded module is denied';

  -- 4b. entitlements row missing -> denied (absence is not permission)
  DELETE FROM public.business_entitlements WHERE business_id=v_a;
  v_r := public.can_access_module(v_a,'zz_ready');
  IF (v_r->>'can_access')::boolean IS NOT FALSE OR v_r->>'reason' <> 'no_entitlement_record' THEN
    RAISE EXCEPTION 'FAIL 4b: %',v_r; END IF;
  RAISE NOTICE 'PASS 4b: a missing entitlements row is denied';

  -- 5a. business the user does not belong to -> denied
  v_raised := false;
  BEGIN PERFORM public.can_access_module(v_c,'zz_ready');
  EXCEPTION WHEN insufficient_privilege THEN v_raised := true; END;
  IF NOT v_raised THEN RAISE EXCEPTION 'FAIL 5a: cross-business access allowed'; END IF;
  RAISE NOTICE 'PASS 5a: a business the user does not belong to is denied';

  -- 5b. user belongs to A and B; asking about B must evaluate B, not whichever
  --     membership is returned first (the old LIMIT 1 would raise 42501 here)
  v_r := public.can_access_module(v_b,'zz_ready');
  IF v_r->>'reason' IS DISTINCT FROM 'no_entitlement_record' THEN
    RAISE EXCEPTION 'FAIL 5b: expected B to be evaluated on its own data, got %',v_r; END IF;
  RAISE NOTICE 'PASS 5b: the requested business is evaluated, not the first membership';

  -- 5c. a third business with no membership -> denied
  v_raised := false;
  BEGIN PERFORM public.can_access_module(v_c,'zz_notready');
  EXCEPTION WHEN insufficient_privilege THEN v_raised := true; END;
  IF NOT v_raised THEN RAISE EXCEPTION 'FAIL 5c: third-business access allowed'; END IF;
  RAISE NOTICE 'PASS 5c: a third business with no membership is denied';

  DELETE FROM public.module_status WHERE module_key IN ('zz_ready','zz_notready');
  DELETE FROM public.module_plan_tiers WHERE module_key IN ('zz_ready','zz_notready');
  DELETE FROM public.business_entitlements WHERE business_id IN (v_a,v_b);
  DELETE FROM public.staff WHERE business_id IN (v_a,v_b);
  DELETE FROM public.businesses WHERE id IN (v_a,v_b,v_c);
  DELETE FROM public.organizations WHERE id IN (v_org_b,v_org_c);
  DELETE FROM auth.users WHERE id=v_user;
  RAISE NOTICE 'MODULE GATE MATRIX: ALL CASES PASSED';
END;
$m$;
