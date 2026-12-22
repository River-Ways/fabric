-- 69 - canonical subscription -> entitlement provisioning.
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/69_subscription_provisioning_lifecycle.sql
--
-- Covers: active provisioning, one-row invariant on re-activation, downgrade
-- on cancellation, retirement, plan_payments absence, anon read denial.
-- NOT covered here (separate workstream, acceptance unmet): provisioning
-- failure observability and payment/provisioning decoupling.
\set ON_ERROR_STOP on
BEGIN;

DO $life$
DECLARE
  -- Random identity: the suite must be re-runnable even if a previous run
  -- left residue (the class of defect that makes a test pass for the wrong reason).
  v_user uuid := gen_random_uuid();
  v_biz uuid; v_plan text; v_tier int; n int;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, v_user::text || '@example.test') ON CONFLICT (id) DO NOTHING;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Lifecycle 69 Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;

  -- 1. active subscription provisions an entitlement
  INSERT INTO public.business_subscriptions (business_id, plan_code, plan_name, status, billing_cycle, amount_cents)
  VALUES (v_biz, 'team', 'team', 'active', 'monthly', 4800000);
  SELECT count(*) INTO n FROM public.business_entitlements WHERE business_id = v_biz;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: expected 1 entitlement row, got %', n; END IF;
  SELECT plan INTO v_plan FROM public.business_entitlements WHERE business_id = v_biz;
  v_tier := public.resolve_plan_tier(v_biz);
  IF v_plan <> 'team' OR v_tier <> 2 THEN
    RAISE EXCEPTION 'FAIL: active subscription provisioned plan=%, tier=%', v_plan, v_tier;
  END IF;
  RAISE NOTICE 'ok: active subscription provisioned (plan=%, tier=%)', v_plan, v_tier;

  -- 2. one-row invariant: re-activation must not duplicate
  UPDATE public.business_subscriptions SET status = 'active' WHERE business_id = v_biz;
  SELECT count(*) INTO n FROM public.business_entitlements WHERE business_id = v_biz;
  IF n <> 1 THEN RAISE EXCEPTION 'FAIL: re-activation produced % entitlement rows', n; END IF;
  RAISE NOTICE 'ok: one-row invariant holds after re-activation';

  -- 3. cancellation downgrades
  UPDATE public.business_subscriptions SET status = 'cancelled' WHERE business_id = v_biz;
  SELECT plan INTO v_plan FROM public.business_entitlements WHERE business_id = v_biz;
  v_tier := public.resolve_plan_tier(v_biz);
  IF v_plan <> 'free' OR v_tier <> 0 THEN
    RAISE EXCEPTION 'FAIL: cancellation left plan=%, tier=%', v_plan, v_tier;
  END IF;
  RAISE NOTICE 'ok: cancellation downgraded to free';

  -- 4. retirement and absent legacy ledger
  IF EXISTS (SELECT 1 FROM pg_proc p JOIN pg_namespace ns ON ns.oid=p.pronamespace
              WHERE ns.nspname='public' AND p.proname='grant_business_plan') THEN
    RAISE EXCEPTION 'FAIL: grant_business_plan reappeared';
  END IF;
  IF to_regclass('public.plan_payments') IS NOT NULL THEN
    RAISE EXCEPTION 'FAIL: plan_payments exists';
  END IF;
  RAISE NOTICE 'ok: grant_business_plan absent; plan_payments absent';
END $life$;

-- 5. anon must not read entitlements (privilege, independent of policy scope)
SET LOCAL ROLE anon;
DO $anon$
BEGIN
  BEGIN
    PERFORM 1 FROM public.business_entitlements LIMIT 1;
    RAISE EXCEPTION 'FAIL: anon can read business_entitlements';
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: anon read denied (insufficient_privilege)';
  END;
END $anon$;
RESET ROLE;

-- Self-isolating: the fixture is discarded, so the suite is re-runnable.
ROLLBACK;
