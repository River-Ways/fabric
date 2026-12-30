-- This repository contains z-prefixed migration closures that run after
-- timestamped migrations. Reassert the authoritative pricing catalogue last,
-- so the clean migration replay cannot restore the legacy NGN/USD catalogue.
BEGIN;

CREATE OR REPLACE FUNCTION public.get_pricing_tiers()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
  SELECT jsonb_agg(jsonb_build_object(
    'plan_code', t.plan_code,
    'display_name', t.display_name,
    'tagline', t.tagline,
    'features', t.features,
    'monthly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'NGN'),
    'yearly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'yearly', 'NGN'),
    'usd_monthly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'USD'),
    'usd_yearly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'yearly', 'USD'),
    'is_founding_price', NOT (
      t.founding_period_ends_at IS NOT NULL AND now() > t.founding_period_ends_at
      AND t.future_monthly_cents IS NOT NULL
    ),
    'founding_label', t.founding_label,
    'founding_period_ends_at', t.founding_period_ends_at,
    'seats_included', t.seats_included,
    'is_popular', t.is_popular,
    'display_order', t.display_order
  ) ORDER BY t.display_order)
  FROM public.pricing_tiers AS t
  WHERE t.is_sellable = true;
$$;

REVOKE ALL ON FUNCTION public.get_pricing_tiers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pricing_tiers() TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.get_pricing_tiers() IS
  'Final-order public pricing catalogue. Resolves both currencies through the authoritative USD catalogue and governed NGN FX policy. VAT is excluded from catalogue base prices.';

COMMIT;
