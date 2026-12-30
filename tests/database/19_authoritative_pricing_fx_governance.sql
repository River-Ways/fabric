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

  IF public.plan_price_cents('starter', 'monthly') <> 2850000
     OR public.plan_price_cents('starter', 'yearly') <> 28500000 THEN
    RAISE EXCEPTION 'Starter NGN founding prices do not match the approved USD conversion';
  END IF;

  -- NULL must not fall through SQL three-valued logic into monthly pricing.
  BEGIN
    PERFORM public.avenize_plan_price_minor_units('starter', NULL, 'NGN');
    RAISE EXCEPTION 'Expected NULL billing cycle to be rejected';
  EXCEPTION WHEN invalid_parameter_value THEN
    NULL;
  END;

  IF has_function_privilege('anon', 'public.audit_pricing_fx_policy_change()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.audit_pricing_fx_policy_change()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.reject_pricing_fx_event_mutation()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.reject_pricing_fx_event_mutation()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Trigger-only pricing functions must not be executable by API roles';
  END IF;

  IF has_table_privilege('anon', 'public.pricing_fx_policy', 'SELECT')
     OR has_table_privilege('authenticated', 'public.pricing_fx_policy', 'UPDATE')
     OR has_table_privilege('anon', 'public.pricing_fx_policy_events', 'SELECT')
     OR has_table_privilege('authenticated', 'public.pricing_fx_policy_events', 'SELECT')
     OR has_table_privilege('service_role', 'public.pricing_fx_policy_events', 'INSERT')
     OR has_table_privilege('service_role', 'public.pricing_fx_policy_events', 'UPDATE')
     OR has_table_privilege('service_role', 'public.pricing_fx_policy_events', 'DELETE') THEN
    RAISE EXCEPTION 'Pricing FX policy or audit log table grants are too broad';
  END IF;

  IF NOT has_table_privilege('service_role', 'public.pricing_fx_policy_events', 'SELECT') THEN
    RAISE EXCEPTION 'service_role must retain read-only access to FX audit events';
  END IF;

  IF NOT has_function_privilege('anon', 'public.get_pricing_tiers()', 'EXECUTE') THEN
    RAISE EXCEPTION 'Anonymous public pricing catalogue access must remain available';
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
