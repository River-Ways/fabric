-- 66 - entitlement gate truth + entitlement write boundary (#985)
-- Verifies the two claims in #985 against the REAL migration chain, not the
-- issue text: unknown modules fail closed, readiness gates an entitled plan,
-- and business_entitlements is not client-writable.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/66_entitlement_gate_truth.sql
\set ON_ERROR_STOP on
BEGIN;

-- Fixture: a real business so tier/readiness are meaningful.
DO $setup$
DECLARE
  v_user uuid := 'd1000000-0000-4000-8000-000000000001';
  v_biz  uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, 'e985@example.test') ON CONFLICT (id) DO NOTHING;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Entitlement 985 Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;
  IF v_biz IS NULL THEN RAISE EXCEPTION 'SETUP FAIL: no business created'; END IF;
  RAISE NOTICE 'fixture business=%', v_biz;
END $setup$;

-- 1. Table privileges: authenticated must be read-only.
DO $priv$
BEGIN
  IF has_table_privilege('authenticated', 'public.business_entitlements', 'INSERT')
     OR has_table_privilege('authenticated', 'public.business_entitlements', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.business_entitlements', 'DELETE') THEN
    RAISE EXCEPTION 'FAIL: authenticated still holds DML on business_entitlements';
  END IF;
  IF NOT has_table_privilege('authenticated', 'public.business_entitlements', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: authenticated lost read access';
  END IF;
  IF has_table_privilege('anon', 'public.business_entitlements', 'SELECT') THEN
    RAISE EXCEPTION 'FAIL: anon can read business_entitlements';
  END IF;
  RAISE NOTICE 'ok: entitlements are read-only for authenticated, invisible to anon';
END $priv$;

-- 2. Unknown module must fail closed.
DO $unknown$
DECLARE v record;
BEGIN
  SELECT * INTO v FROM public.can_access_module(gen_random_uuid(), 'definitely_not_a_module');
  IF v.can_access OR v.entitled OR v.ready THEN
    RAISE EXCEPTION 'FAIL: unknown module reported access (can_access=%, entitled=%, ready=%)', v.can_access, v.entitled, v.ready;
  END IF;
  RAISE NOTICE 'ok: unknown module denied (fail closed)';
END $unknown$;

-- 3. Readiness gates a module even when the plan entitles it.
--    A free plan only entitles tier-0 modules, and every tier-0 module happens
--    to be ready, so readiness is unobservable at free tier. Elevate the plan
--    (as the DB owner, the only legitimate writer) to reach an entitled-but-
--    not-ready state - the exact state the two-flag gate exists for.
DO $ready$
DECLARE
  v_biz uuid; v_mod text; v record;
BEGIN
  SELECT business_id INTO v_biz FROM public.staff LIMIT 1;
  -- A new business has no entitlement row at all (plan state originates from
  -- subscriptions), so an UPDATE here would silently affect zero rows and the
  -- readiness case would look 'unreachable' for the wrong reason.
  INSERT INTO public.business_entitlements (business_id, plan, feature)
  VALUES (v_biz, 'scale', 'plan');
  SELECT t.module_key INTO v_mod
    FROM public.module_plan_tiers t
    LEFT JOIN public.module_status s ON s.module_key = t.module_key
   WHERE t.min_plan_tier <= 3 AND COALESCE(s.ready, false) = false
   LIMIT 1;
  IF v_mod IS NULL THEN RAISE EXCEPTION 'FAIL: no not-ready module in the catalogue; readiness cannot be asserted'; END IF;
  SELECT * INTO v FROM public.can_access_module(v_biz, v_mod);
  IF NOT v.entitled THEN RAISE EXCEPTION 'FAIL: % not entitled even at scale; readiness case unreachable', v_mod; END IF;
  IF v.ready THEN RAISE EXCEPTION 'FAIL: % is marked ready; fixture picked the wrong module', v_mod; END IF;
  IF v.can_access THEN RAISE EXCEPTION 'FAIL: entitled-but-not-ready module % is accessible', v_mod; END IF;
  RAISE NOTICE 'ok: readiness gates % (entitled=%, ready=%, can_access=%)', v_mod, v.entitled, v.ready, v.can_access;
  DELETE FROM public.business_entitlements WHERE business_id = v_biz;
END $ready$;

-- 4. Paid tier must be denied on a free plan.
DO $paid$
DECLARE v_biz uuid; v_mod text; v record;
BEGIN
  SELECT business_id INTO v_biz FROM public.staff LIMIT 1;
  SELECT module_key INTO v_mod FROM public.module_plan_tiers WHERE min_plan_tier >= 2 LIMIT 1;
  IF v_mod IS NULL THEN RAISE NOTICE 'note: no tier>=2 module to test'; RETURN; END IF;
  SELECT * INTO v FROM public.can_access_module(v_biz, v_mod);
  IF v.entitled THEN RAISE EXCEPTION 'FAIL: free plan entitled to paid module %', v_mod; END IF;
  RAISE NOTICE 'ok: free plan denied paid module %', v_mod;
END $paid$;

-- 5. Latent trap: the FOR ALL policy survives the lockdown.
DO $policy$
DECLARE n int;
BEGIN
  SELECT count(*) INTO n FROM pg_policies
   WHERE schemaname='public' AND tablename='business_entitlements'
     AND policyname='business_entitlements_member_manage';
  IF n > 0 THEN
    RAISE NOTICE 'risk: business_entitlements_member_manage (FOR ALL) still present - inert only while DML is revoked';
  ELSE
    RAISE NOTICE 'ok: no FOR ALL write policy remains on business_entitlements';
  END IF;
END $policy$;

ROLLBACK;

-- 6. Direct write as the authenticated role must be refused by privilege, not by RLS.
SET ROLE authenticated;
DO $write$
DECLARE v_biz uuid;
BEGIN
  SELECT business_id INTO v_biz FROM public.staff LIMIT 1;
  BEGIN
    INSERT INTO public.business_entitlements (business_id, plan) VALUES (v_biz, 'scale');
    RAISE EXCEPTION 'FAIL: authenticated inserted an entitlement row';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: direct entitlement insert denied (insufficient_privilege)';
  END;
  BEGIN
    UPDATE public.business_entitlements SET plan = 'scale' WHERE business_id = v_biz;
    RAISE EXCEPTION 'FAIL: authenticated updated an entitlement row';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: direct entitlement update denied (insufficient_privilege)';
  END;
END $write$;
RESET ROLE;
