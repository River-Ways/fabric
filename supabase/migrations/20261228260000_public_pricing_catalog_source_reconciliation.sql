-- Reconcile the production regional price book into the migration chain.
-- Existing rows are preserved; this seeds only missing public price entries.

CREATE TABLE IF NOT EXISTS public.platform_country_pricing (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_code text NOT NULL REFERENCES public.avenize_country_localizations(country_code) ON DELETE CASCADE,
  plan_code text NOT NULL,
  billing_cycle text NOT NULL CHECK (billing_cycle IN ('monthly', 'yearly')),
  currency_code text NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor >= 0),
  tax_inclusive boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT platform_country_pricing_country_code_plan_code_billing_cyc_key
    UNIQUE (country_code, plan_code, billing_cycle)
);

CREATE INDEX IF NOT EXISTS idx_platform_country_pricing_country_plan
  ON public.platform_country_pricing (country_code, plan_code, billing_cycle);

ALTER TABLE public.platform_country_pricing ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "platform country pricing readable by authenticated users"
  ON public.platform_country_pricing;
CREATE POLICY "platform country pricing readable by authenticated users"
  ON public.platform_country_pricing
  FOR SELECT TO authenticated
  USING (active = true);

REVOKE ALL PRIVILEGES ON TABLE public.platform_country_pricing FROM anon, PUBLIC;
GRANT SELECT ON TABLE public.platform_country_pricing TO authenticated;

INSERT INTO public.platform_country_pricing
  (country_code, plan_code, billing_cycle, currency_code, amount_minor, tax_inclusive, active, metadata)
VALUES
  ('EG', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('EG', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('GH', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('KE', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('NG', 'business', 'monthly', 'NGN', 11200000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'business', 'yearly', 'NGN', 112000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'pro', 'monthly', 'NGN', 18600000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'pro', 'yearly', 'NGN', 186000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'scale', 'monthly', 'NGN', 38000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'scale', 'yearly', 'NGN', 380000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'starter', 'monthly', 'NGN', 1500000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'starter', 'yearly', 'NGN', 15000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'team', 'monthly', 'NGN', 4800000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('NG', 'team', 'yearly', 'NGN', 48000000, false, true, '{"source":"pricing_tiers","price_book":"ng_founding"}'::jsonb),
  ('RW', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('RW', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('TZ', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('UG', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'business', 'monthly', 'USD', 14900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'business', 'yearly', 'USD', 149000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'pro', 'monthly', 'USD', 29900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'pro', 'yearly', 'USD', 299000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'scale', 'monthly', 'USD', 69900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'scale', 'yearly', 'USD', 699000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'starter', 'monthly', 'USD', 1900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'starter', 'yearly', 'USD', 19000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'team', 'monthly', 'USD', 5900, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb),
  ('ZA', 'team', 'yearly', 'USD', 59000, false, true, '{"source":"pricing_tiers","price_book":"international_usd"}'::jsonb)
ON CONFLICT (country_code, plan_code, billing_cycle) DO NOTHING;

CREATE OR REPLACE FUNCTION public.get_public_country_options()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'country_code', country_code,
        'country_name', country_name,
        'currency_code', currency_code
      )
      ORDER BY country_name
    ),
    '[]'::jsonb
  )
  FROM public.avenize_country_localizations
  WHERE is_active = true;
$$;

REVOKE EXECUTE ON FUNCTION public.get_public_country_options() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_country_options() TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_regional_pricing(
  p_country_code text DEFAULT 'NG'::text,
  p_billing_cycle text DEFAULT 'yearly'::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_country text := upper(nullif(trim(p_country_code), ''));
  v_cycle text := lower(coalesce(p_billing_cycle, 'yearly'));
  v_currency text;
  v_pricing_region text;
  v_plans jsonb;
BEGIN
  IF v_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle';
  END IF;

  IF v_country IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.avenize_country_localizations
    WHERE country_code = v_country AND is_active = true
  ) THEN
    v_country := 'NG';
  END IF;

  SELECT coalesce(max(currency_code), 'USD'),
         coalesce(max(pricing_region), 'INTL')
    INTO v_currency, v_pricing_region
  FROM public.platform_country_pricing p
  LEFT JOIN public.avenize_country_localizations c
    ON c.country_code = p.country_code
  WHERE p.country_code = v_country
    AND p.billing_cycle = v_cycle
    AND p.active = true;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'plan_code', plan_code,
        'currency_code', currency_code,
        'amount_minor', amount_minor,
        'tax_inclusive', tax_inclusive
      )
      ORDER BY plan_code
    ),
    '[]'::jsonb
  )
    INTO v_plans
  FROM public.platform_country_pricing
  WHERE country_code = v_country
    AND billing_cycle = v_cycle
    AND active = true;

  RETURN jsonb_build_object(
    'country_code', v_country,
    'pricing_region', v_pricing_region,
    'currency_code', v_currency,
    'billing_cycle', v_cycle,
    'plans', v_plans
  );
END;
$$;

REVOKE EXECUTE ON FUNCTION public.get_public_regional_pricing(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_public_regional_pricing(text, text) TO anon, authenticated;

NOTIFY pgrst, 'reload schema';
