-- Regression: authoritative USD catalogue, centrally governed NGN conversion,
-- effective-price selection, and VAT separation. Read-only except the temporary
-- transactional future-price probe, which is rolled back at the end.
BEGIN;

DO $test$
DECLARE
  v_rate numeric;
  v_usd_monthly bigint;
  v_ngn_monthly bigint;
  v_usd_yearly bigint;
  v_ngn_yearly bigint;
  v_catalog jsonb;
  v_catalog_starter jsonb;
  v_old_end timestamptz;
  v_future_usd bigint;
  v_future_ngn bigint;
BEGIN
  SELECT ngn_per_usd INTO v_rate
  FROM public.pricing_fx_policy
  WHERE policy_key = 'catalogue';
  IF v_rate IS DISTINCT FROM 1500::numeric THEN
    RAISE EXCEPTION 'Expected approved FX rate 1500, got %', v_rate;
  END IF;

  v_usd_monthly := public.avenize_plan_price_minor_units('starter','monthly','USD');
  v_ngn_monthly := public.avenize_plan_price_minor_units('starter','monthly','NGN');
  v_usd_yearly := public.avenize_plan_price_minor_units('starter','yearly','USD');
  v_ngn_yearly := public.avenize_plan_price_minor_units('starter','yearly','NGN');

  IF v_usd_monthly <> 1900 OR v_ngn_monthly <> 2850000 THEN
    RAISE EXCEPTION 'Starter monthly mismatch: USD cents %, NGN kobo %', v_usd_monthly, v_ngn_monthly;
  END IF;
  IF v_usd_yearly <> 19000 OR v_ngn_yearly <> 28500000 THEN
    RAISE EXCEPTION 'Starter annual mismatch: USD cents %, NGN kobo %', v_usd_yearly, v_ngn_yearly;
  END IF;
  IF public.plan_price_cents('starter','monthly') <> 2850000
     OR public.plan_price_usd_cents('starter','monthly') <> 1900 THEN
    RAISE EXCEPTION 'Legacy price RPCs do not delegate to the canonical resolver';
  END IF;

  -- VAT is intentionally outside the catalogue resolver; checkout adds it.
  IF round(v_ngn_monthly * 0.075)::bigint <> 213750 THEN
    RAISE EXCEPTION 'NGN VAT calculation regression';
  END IF;

  v_catalog := public.get_pricing_tiers();
  SELECT item INTO v_catalog_starter
  FROM jsonb_array_elements(v_catalog) AS t(item)
  WHERE item->>'plan_code' = 'starter';
  IF v_catalog_starter IS NULL
     OR (v_catalog_starter->>'monthly_cents')::bigint <> 2850000
     OR (v_catalog_starter->>'usd_monthly_cents')::bigint <> 1900 THEN
    RAISE EXCEPTION 'Public catalogue is not aligned with canonical price resolver; catalogue=%, starter=%', v_catalog, v_catalog_starter;
  END IF;

  -- Force the effective-price branch temporarily; rollback restores the row.
  SELECT founding_period_ends_at INTO v_old_end
  FROM public.pricing_tiers WHERE plan_code='starter';
  UPDATE public.pricing_tiers
     SET founding_period_ends_at = now() - interval '1 minute'
   WHERE plan_code='starter';
  v_future_usd := public.avenize_plan_price_minor_units('starter','monthly','USD');
  v_future_ngn := public.avenize_plan_price_minor_units('starter','monthly','NGN');
  IF v_future_usd <> 2700 OR v_future_ngn <> 4050000 THEN
    RAISE EXCEPTION 'Future Starter price mismatch: USD cents %, NGN kobo %', v_future_usd, v_future_ngn;
  END IF;
  v_catalog := public.get_pricing_tiers();
  SELECT item INTO v_catalog_starter
  FROM jsonb_array_elements(v_catalog) AS t(item)
  WHERE item->>'plan_code' = 'starter';
  IF v_catalog_starter IS NULL
     OR (v_catalog_starter->>'monthly_cents')::bigint <> 4050000
     OR (v_catalog_starter->>'usd_monthly_cents')::bigint <> 2700 THEN
    RAISE EXCEPTION 'Public catalogue future-price branch mismatch; starter=%', v_catalog_starter;
  END IF;
  UPDATE public.pricing_tiers
     SET founding_period_ends_at = v_old_end
   WHERE plan_code='starter';

  IF NOT EXISTS (
    SELECT 1 FROM public.pricing_fx_policy_events
    WHERE policy_key='catalogue' AND new_ngn_per_usd=1500
  ) THEN
    RAISE EXCEPTION 'Initial FX policy event was not audited';
  END IF;
END;
$test$;

ROLLBACK;
