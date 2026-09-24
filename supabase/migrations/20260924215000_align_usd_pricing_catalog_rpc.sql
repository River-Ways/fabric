-- Align the runtime pricing RPC with the first-class USD commercial catalog.
CREATE OR REPLACE FUNCTION public.get_pricing_tiers()
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT jsonb_agg(jsonb_build_object(
    'plan_code', plan_code,
    'display_name', display_name,
    'tagline', tagline,
    'features', features,
    'monthly_cents', CASE WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_monthly_cents IS NOT NULL THEN future_monthly_cents ELSE founding_monthly_cents END,
    'yearly_cents', CASE WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_yearly_cents IS NOT NULL THEN future_yearly_cents ELSE founding_yearly_cents END,
    'usd_monthly_cents', CASE WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND usd_future_monthly_cents IS NOT NULL THEN usd_future_monthly_cents ELSE usd_founding_monthly_cents END,
    'usd_yearly_cents', CASE WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND usd_future_yearly_cents IS NOT NULL THEN usd_future_yearly_cents ELSE usd_founding_yearly_cents END,
    'is_founding_price', NOT (founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_monthly_cents IS NOT NULL),
    'founding_label', founding_label,
    'founding_period_ends_at', founding_period_ends_at,
    'seats_included', seats_included,
    'is_popular', is_popular,
    'display_order', display_order
  ) ORDER BY display_order)
  FROM pricing_tiers WHERE is_sellable = true;
$$;
GRANT EXECUTE ON FUNCTION public.get_pricing_tiers() TO authenticated, anon;
