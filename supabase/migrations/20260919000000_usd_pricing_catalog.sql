-- Avenize commercial strategy implementation: make USD catalog first-class.
-- Runtime pricing remains catalog-driven; this migration does not activate repricing.

ALTER TABLE public.pricing_tiers
  ADD COLUMN IF NOT EXISTS usd_founding_monthly_cents BIGINT,
  ADD COLUMN IF NOT EXISTS usd_founding_yearly_cents BIGINT,
  ADD COLUMN IF NOT EXISTS usd_future_monthly_cents BIGINT,
  ADD COLUMN IF NOT EXISTS usd_future_yearly_cents BIGINT;

UPDATE public.pricing_tiers SET
  usd_founding_monthly_cents = CASE plan_code
    WHEN 'starter' THEN 1900
    WHEN 'team' THEN 5900
    WHEN 'business' THEN 14900
    WHEN 'pro' THEN 29900
    WHEN 'scale' THEN 69900
  END,
  usd_founding_yearly_cents = CASE plan_code
    WHEN 'starter' THEN 19000
    WHEN 'team' THEN 59000
    WHEN 'business' THEN 149000
    WHEN 'pro' THEN 299000
    WHEN 'scale' THEN 699000
  END,
  usd_future_monthly_cents = CASE plan_code
    WHEN 'starter' THEN 2700
    WHEN 'team' THEN 8300
    WHEN 'business' THEN 20900
    WHEN 'pro' THEN 41900
    WHEN 'scale' THEN 97900
  END,
  usd_future_yearly_cents = CASE plan_code
    WHEN 'starter' THEN 27000
    WHEN 'team' THEN 83000
    WHEN 'business' THEN 209000
    WHEN 'pro' THEN 419000
    WHEN 'scale' THEN 979000
  END
WHERE plan_code IN ('starter','team','business','pro','scale');

CREATE OR REPLACE FUNCTION public.get_pricing_tiers()
RETURNS JSONB
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, pg_temp AS $$
  SELECT jsonb_agg(jsonb_build_object(
    'plan_code', plan_code,
    'display_name', display_name,
    'tagline', tagline,
    'features', features,
    'monthly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND future_monthly_cents IS NOT NULL THEN future_monthly_cents
      ELSE founding_monthly_cents END,
    'yearly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND future_yearly_cents IS NOT NULL THEN future_yearly_cents
      ELSE founding_yearly_cents END,
    'usd_monthly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND usd_future_monthly_cents IS NOT NULL THEN usd_future_monthly_cents
      ELSE usd_founding_monthly_cents END,
    'usd_yearly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND usd_future_yearly_cents IS NOT NULL THEN usd_future_yearly_cents
      ELSE usd_founding_yearly_cents END,
    'is_founding_price', NOT (
      founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
      AND future_monthly_cents IS NOT NULL
    ),
    'founding_label', founding_label,
    'founding_period_ends_at', founding_period_ends_at,
    'seats_included', seats_included,
    'is_popular', is_popular,
    'display_order', display_order
  ) ORDER BY display_order)
  FROM pricing_tiers
  WHERE is_sellable = true;
$$;

GRANT EXECUTE ON FUNCTION public.get_pricing_tiers() TO authenticated, anon;

COMMENT ON COLUMN public.pricing_tiers.usd_founding_monthly_cents IS
  'International founding list price in USD cents. Strategic market price, not an FX conversion.';
COMMENT ON COLUMN public.pricing_tiers.usd_future_monthly_cents IS
  'Future international USD list price. Inactive until the founding period ends and explicitly approved.';
