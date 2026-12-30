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
  v_founding bigint;
BEGIN
  SELECT new_ngn_per_usd INTO v_rate
  FROM public.pricing_fx_policy_events
  WHERE effective_at <= now()
  ORDER BY effective_at DESC, recorded_at DESC, id DESC
  LIMIT 1;

  IF v_rate IS DISTINCT FROM 1500::numeric THEN
    RAISE EXCEPTION 'Expected effective approved NGN/USD rate 1500, got %', v_rate;
  END IF;

  -- A newly approved future-dated rate must be audited immediately but must
  -- not replace the currently effective conversion before its effective_at.
  UPDATE public.pricing_fx_policy
  SET ngn_per_usd = 1600,
      effective_at = now() + interval '1 day',
      approved_by = 'pricing-regression-test',
      approval_reference = 'future-rate-does-not-apply-early'
  WHERE singleton IS TRUE;

  IF public.avenize_plan_price_minor_units('starter', 'monthly', 'NGN')
     IS DISTINCT FROM round(
       public.avenize_plan_price_minor_units('starter', 'monthly', 'USD')::numeric * v_rate
     )::bigint THEN
    RAISE EXCEPTION 'Future-dated FX policy became effective before its effective_at';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(public.get_pricing_tiers()) AS tier
    WHERE (tier ->> 'currency_policy_rate')::numeric = v_rate
  ) THEN
    RAISE EXCEPTION 'Public pricing catalogue exposed a future rather than effective FX rate';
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

  IF NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = 'audit_pricing_fx_policy_change'
      AND p.proconfig @> ARRAY['search_path=""']
  ) THEN
    RAISE EXCEPTION 'FX audit SECURITY DEFINER function must use an empty search_path';
  END IF;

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

  -- When a future price is not configured, an ended founding period must
  -- retain the last valid founding amount rather than breaking all checkout.
  SELECT usd_founding_monthly_cents INTO v_founding
  FROM public.pricing_tiers WHERE plan_code = 'starter';
  UPDATE public.pricing_tiers
  SET founding_period_ends_at = now() - interval '1 day',
      usd_future_monthly_cents = NULL
  WHERE plan_code = 'starter';
  IF public.avenize_plan_price_minor_units('starter', 'monthly', 'USD') IS DISTINCT FROM v_founding THEN
    RAISE EXCEPTION 'Missing future price must fall back to the founding USD amount';
  END IF;

  IF has_table_privilege('anon', 'public.pricing_tiers', 'INSERT')
     OR has_table_privilege('authenticated', 'public.pricing_tiers', 'INSERT')
     OR has_table_privilege('anon', 'public.pricing_tiers', 'UPDATE')
     OR has_table_privilege('authenticated', 'public.pricing_tiers', 'UPDATE')
     OR has_table_privilege('anon', 'public.pricing_tiers', 'DELETE')
     OR has_table_privilege('authenticated', 'public.pricing_tiers', 'DELETE')
     OR has_table_privilege('anon', 'public.pricing_tiers', 'TRUNCATE')
     OR has_table_privilege('authenticated', 'public.pricing_tiers', 'TRUNCATE') THEN
    RAISE EXCEPTION 'Pricing catalogue must not be writable by API roles';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.pricing_tiers', 'SELECT') THEN
    RAISE EXCEPTION 'Authenticated users must retain read access to the public pricing catalogue';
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
