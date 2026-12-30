-- Regression coverage for the authoritative USD catalogue and NGN FX policy.
-- Run after migrations in an isolated test database.
BEGIN;

DO $test$
DECLARE
  v_rate numeric;
  v_plan record;
  v_usd bigint;
  v_ngn bigint;
  v_expected bigint;
BEGIN
  SELECT ngn_per_usd INTO v_rate
  FROM public.pricing_fx_policy
  WHERE singleton IS TRUE;

  IF v_rate IS DISTINCT FROM 1500::numeric THEN
    RAISE EXCEPTION 'Expected approved NGN/USD rate 1500, got %', v_rate;
  END IF;

  FOR v_plan IN
    SELECT plan_code FROM public.pricing_tiers
    WHERE is_sellable IS TRUE
    ORDER BY display_order
  LOOP
    FOREACH v_plan.plan_code IN ARRAY ARRAY[v_plan.plan_code]
    LOOP
      v_usd := public.avenize_plan_price_minor_units(v_plan.plan_code, 'monthly', 'USD');
      v_ngn := public.avenize_plan_price_minor_units(v_plan.plan_code, 'monthly', 'NGN');
      v_expected := round(v_usd::numeric * v_rate)::bigint;
      IF v_ngn IS DISTINCT FROM v_expected THEN
        RAISE EXCEPTION 'Monthly FX mismatch for %: USD %, NGN %, expected %',
          v_plan.plan_code, v_usd, v_ngn, v_expected;
      END IF;

      v_usd := public.avenize_plan_price_minor_units(v_plan.plan_code, 'yearly', 'USD');
      v_ngn := public.avenize_plan_price_minor_units(v_plan.plan_code, 'yearly', 'NGN');
      v_expected := round(v_usd::numeric * v_rate)::bigint;
      IF v_ngn IS DISTINCT FROM v_expected THEN
        RAISE EXCEPTION 'Annual FX mismatch for %: USD %, NGN %, expected %',
          v_plan.plan_code, v_usd, v_ngn, v_expected;
      END IF;

      IF public.plan_price_cents(v_plan.plan_code, 'monthly') <> v_ngn THEN
        RAISE EXCEPTION 'Legacy NGN RPC differs from canonical resolver for %', v_plan.plan_code;
      END IF;
    END LOOP;
  END LOOP;

  IF public.plan_price_cents('starter', 'monthly') <> 2850000
     OR public.plan_price_cents('starter', 'yearly') <> 28500000 THEN
    RAISE EXCEPTION 'Starter NGN founding prices do not match the approved USD conversion';
  END IF;

  IF NOT has_function_privilege(
    'service_role',
    'public.avenize_plan_price_minor_units(text,text,text)',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'service_role cannot execute canonical price resolver';
  END IF;
END;
$test$;

ROLLBACK;
