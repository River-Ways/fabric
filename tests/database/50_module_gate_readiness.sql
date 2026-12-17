-- The two-flag module gate must honour module_status.ready.
--
-- can_access_module previously returned a literal ready=true, so a module
-- deliberately marked ready=false was still reported accessible - the flag
-- whose purpose is to keep unshipped modules away from customers.
\set ON_ERROR_STOP on

DO $gate$
DECLARE
  v_biz   uuid;
  v_user  uuid;
  v_flag  boolean;
BEGIN
  SELECT s.business_id, s.user_id INTO v_biz, v_user
    FROM public.staff s WHERE s.user_id IS NOT NULL LIMIT 1;
  IF v_biz IS NULL THEN
    RAISE EXCEPTION 'FAIL: no staff fixture available';
  END IF;
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', v_user::text, 'role', 'authenticated')::text, true);

  INSERT INTO public.module_plan_tiers (module_key, min_plan_tier, display_name)
  VALUES ('zz_gate_probe', 0, 'Gate probe') ON CONFLICT (module_key) DO NOTHING;
  INSERT INTO public.module_status (module_key, ready) VALUES ('zz_gate_probe', false)
  ON CONFLICT (module_key) DO UPDATE SET ready = false;

  SELECT (public.can_access_module(v_biz, 'zz_gate_probe') ->> 'ready')::boolean INTO v_flag;
  IF v_flag IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: a module marked ready=false still reports ready';
  END IF;
  SELECT (public.can_access_module(v_biz, 'zz_gate_probe') ->> 'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT FALSE THEN
    RAISE EXCEPTION 'FAIL: a module marked ready=false is still accessible';
  END IF;
  SELECT (public.can_access_module(v_biz, 'zz_gate_probe') ->> 'configured')::boolean INTO v_flag;
  IF v_flag IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL: a configured module is not reported as configured';
  END IF;
  RAISE NOTICE 'PASS: a module marked ready=false is denied and reported as configured';

  -- a module with no configuration keeps today's permissive default, so the
  -- fix cannot hide modules on a workspace whose gate is unconfigured
  SELECT (public.can_access_module(v_biz, 'crm') ->> 'can_access')::boolean INTO v_flag;
  IF v_flag IS NOT TRUE THEN
    RAISE EXCEPTION 'FAIL: an unconfigured module became inaccessible (regression)';
  END IF;
  RAISE NOTICE 'PASS: an unconfigured module remains accessible (no regression)';

  DELETE FROM public.module_status WHERE module_key = 'zz_gate_probe';
  DELETE FROM public.module_plan_tiers WHERE module_key = 'zz_gate_probe';
  RAISE NOTICE 'MODULE GATE READINESS: ALL CHECKS PASSED';
END;
$gate$;
