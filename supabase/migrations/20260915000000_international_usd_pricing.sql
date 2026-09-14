-- International USD pricing for Nigeria-based Avenize merchant accounts.
-- Paystack supports USD transactions for eligible Nigerian businesses when USD
-- is enabled on the merchant account. The browser never supplies an amount.

ALTER TABLE public.pricing_tiers
  ADD COLUMN IF NOT EXISTS usd_monthly_cents BIGINT,
  ADD COLUMN IF NOT EXISTS usd_yearly_cents BIGINT;

UPDATE public.pricing_tiers SET
  usd_monthly_cents = CASE plan_code
    WHEN 'starter' THEN 1900
    WHEN 'team' THEN 5900
    WHEN 'business' THEN 14900
    WHEN 'pro' THEN 29900
    WHEN 'scale' THEN 69900
  END,
  usd_yearly_cents = CASE plan_code
    WHEN 'starter' THEN 19000
    WHEN 'team' THEN 59000
    WHEN 'business' THEN 149000
    WHEN 'pro' THEN 299000
    WHEN 'scale' THEN 699000
  END
WHERE plan_code IN ('starter','team','business','pro','scale');

CREATE OR REPLACE FUNCTION public.plan_price_usd_cents(
  p_plan_code TEXT,
  p_billing_cycle TEXT
)
RETURNS BIGINT
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_price BIGINT;
BEGIN
  IF p_billing_cycle NOT IN ('monthly','yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle';
  END IF;

  SELECT CASE WHEN p_billing_cycle = 'yearly' THEN usd_yearly_cents ELSE usd_monthly_cents END
    INTO v_price
  FROM public.pricing_tiers
  WHERE plan_code = p_plan_code
    AND is_sellable = true;

  IF v_price IS NULL OR v_price <= 0 THEN
    RAISE EXCEPTION 'USD pricing is not configured for this plan';
  END IF;

  RETURN v_price;
END;
$$;

REVOKE ALL ON FUNCTION public.plan_price_usd_cents(TEXT,TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.plan_price_usd_cents(TEXT,TEXT) TO authenticated;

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
    'monthly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_monthly_cents IS NOT NULL
      THEN future_monthly_cents ELSE founding_monthly_cents END,
    'yearly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_yearly_cents IS NOT NULL
      THEN future_yearly_cents ELSE founding_yearly_cents END,
    'usd_monthly_cents', usd_monthly_cents,
    'usd_yearly_cents', usd_yearly_cents,
    'is_founding_price', NOT (founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at AND future_monthly_cents IS NOT NULL),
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
