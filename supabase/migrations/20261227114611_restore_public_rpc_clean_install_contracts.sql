-- Forward reconciliation of applied regional/localization contracts.
-- Generated filename by Supabase CLI migration new; content is a new forward
-- migration, not a replay of archive-only historical payloads.
--
-- Scope: restore country context, regional pricing and portal bearer contracts
-- that exist in the applied production ledger but were absent/stale in the
-- runnable clean-install migration chain.
--
-- Safety: preserve existing pricing rows (seed only missing keys), use
-- idempotent DDL/policy replacement, and keep archive payloads immutable.

-- ---------------------------------------------------------------------------
-- 1. Restore localization columns and country capability/pricing tables.
-- ---------------------------------------------------------------------------

ALTER TABLE public.avenize_country_localizations
  ADD COLUMN IF NOT EXISTS region_code text,
  ADD COLUMN IF NOT EXISTS pricing_region text,
  ADD COLUMN IF NOT EXISTS policy_region text,
  ADD COLUMN IF NOT EXISTS feature_region text,
  ADD COLUMN IF NOT EXISTS default_locale text,
  ADD COLUMN IF NOT EXISTS default_timezone text,
  ADD COLUMN IF NOT EXISTS fiscal_year_start_month smallint,
  ADD COLUMN IF NOT EXISTS workweek_days smallint[],
  ADD COLUMN IF NOT EXISTS holiday_calendar_key text,
  ADD COLUMN IF NOT EXISTS measurement_system text DEFAULT 'metric';

ALTER TABLE public.businesses
  ADD COLUMN IF NOT EXISTS operating_country_code text,
  ADD COLUMN IF NOT EXISTS legal_country_code text,
  ADD COLUMN IF NOT EXISTS billing_country_code text,
  ADD COLUMN IF NOT EXISTS locale text,
  ADD COLUMN IF NOT EXISTS timezone text,
  ADD COLUMN IF NOT EXISTS country_source text,
  ADD COLUMN IF NOT EXISTS country_confirmed_at timestamptz;

ALTER TABLE public.business_subscriptions
  ADD COLUMN IF NOT EXISTS billing_country_code text;

ALTER TABLE public.user_locale
  ADD COLUMN IF NOT EXISTS country_code text,
  ADD COLUMN IF NOT EXISTS detected_country_code text,
  ADD COLUMN IF NOT EXISTS country_source text,
  ADD COLUMN IF NOT EXISTS country_confirmed boolean NOT NULL DEFAULT false,
  ADD COLUMN IF NOT EXISTS locale_source text;

CREATE TABLE IF NOT EXISTS public.platform_country_features (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_code text NOT NULL REFERENCES public.avenize_country_localizations(country_code) ON DELETE CASCADE,
  feature_key text NOT NULL,
  availability text NOT NULL CHECK (availability IN ('enabled','restricted','unavailable')),
  reason text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(country_code, feature_key)
);

CREATE TABLE IF NOT EXISTS public.platform_country_policies (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_code text NOT NULL REFERENCES public.avenize_country_localizations(country_code) ON DELETE CASCADE,
  policy_key text NOT NULL,
  policy_version text NOT NULL,
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('draft','active','retired')),
  required boolean NOT NULL DEFAULT false,
  content_reference text,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  effective_at timestamptz,
  retired_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(country_code, policy_key, policy_version)
);

CREATE TABLE IF NOT EXISTS public.platform_country_pricing (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  country_code text NOT NULL REFERENCES public.avenize_country_localizations(country_code) ON DELETE CASCADE,
  plan_code text NOT NULL,
  billing_cycle text NOT NULL CHECK (billing_cycle IN ('monthly','yearly')),
  currency_code text NOT NULL,
  amount_minor bigint NOT NULL CHECK (amount_minor >= 0),
  tax_inclusive boolean NOT NULL DEFAULT false,
  active boolean NOT NULL DEFAULT true,
  metadata jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(country_code, plan_code, billing_cycle)
);

ALTER TABLE public.platform_country_features ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_country_policies ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.platform_country_pricing ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "platform country features readable by authenticated users"
  ON public.platform_country_features;
CREATE POLICY "platform country features readable by authenticated users"
  ON public.platform_country_features FOR SELECT TO authenticated USING (active = true);

DROP POLICY IF EXISTS "platform country policies readable by authenticated users"
  ON public.platform_country_policies;
CREATE POLICY "platform country policies readable by authenticated users"
  ON public.platform_country_policies FOR SELECT TO authenticated USING (status = 'active');

DROP POLICY IF EXISTS "platform country pricing readable by authenticated users"
  ON public.platform_country_pricing;
CREATE POLICY "platform country pricing readable by authenticated users"
  ON public.platform_country_pricing FOR SELECT TO authenticated USING (active = true);

REVOKE ALL ON public.platform_country_features FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.platform_country_policies FROM PUBLIC, anon, authenticated;
REVOKE ALL ON public.platform_country_pricing FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.platform_country_features TO authenticated;
GRANT SELECT ON public.platform_country_policies TO authenticated;
GRANT SELECT ON public.platform_country_pricing TO authenticated;

CREATE INDEX IF NOT EXISTS idx_platform_country_features_country
  ON public.platform_country_features(country_code);
CREATE INDEX IF NOT EXISTS idx_platform_country_policies_country
  ON public.platform_country_policies(country_code);
CREATE INDEX IF NOT EXISTS idx_platform_country_pricing_country_plan
  ON public.platform_country_pricing(country_code, plan_code, billing_cycle);

-- Fill missing regional defaults without overwriting an explicitly configured
-- country profile.
UPDATE public.avenize_country_localizations SET
  region_code = COALESCE(region_code, CASE country_code
    WHEN 'NG' THEN 'AF' WHEN 'GH' THEN 'AF' WHEN 'KE' THEN 'AF'
    WHEN 'RW' THEN 'AF' WHEN 'TZ' THEN 'AF' WHEN 'UG' THEN 'AF'
    WHEN 'ZA' THEN 'AF' WHEN 'EG' THEN 'AF' END),
  pricing_region = COALESCE(pricing_region, CASE country_code WHEN 'NG' THEN 'NG' ELSE 'INTL' END),
  policy_region = COALESCE(policy_region, country_code),
  feature_region = COALESCE(feature_region, country_code),
  default_locale = COALESCE(default_locale, CASE country_code
    WHEN 'NG' THEN 'en-NG' WHEN 'GH' THEN 'en-GH' WHEN 'KE' THEN 'en-KE'
    WHEN 'RW' THEN 'en-RW' WHEN 'TZ' THEN 'en-TZ' WHEN 'UG' THEN 'en-UG'
    WHEN 'ZA' THEN 'en-ZA' WHEN 'EG' THEN 'en-EG' ELSE 'en' END),
  default_timezone = COALESCE(default_timezone, CASE country_code
    WHEN 'NG' THEN 'Africa/Lagos' WHEN 'GH' THEN 'Africa/Accra'
    WHEN 'KE' THEN 'Africa/Nairobi' WHEN 'RW' THEN 'Africa/Kigali'
    WHEN 'TZ' THEN 'Africa/Dar_es_Salaam' WHEN 'UG' THEN 'Africa/Kampala'
    WHEN 'ZA' THEN 'Africa/Johannesburg' WHEN 'EG' THEN 'Africa/Cairo' ELSE 'UTC' END),
  fiscal_year_start_month = COALESCE(fiscal_year_start_month, 1),
  workweek_days = COALESCE(workweek_days, ARRAY[1,2,3,4,5]),
  holiday_calendar_key = COALESCE(holiday_calendar_key, lower(country_code) || '_public_holidays'),
  measurement_system = COALESCE(measurement_system, 'metric');

UPDATE public.businesses
SET operating_country_code = 'NG',
    country_source = COALESCE(country_source, 'global_default'),
    locale = COALESCE(locale, 'en-NG'),
    timezone = COALESCE(timezone, 'Africa/Lagos')
WHERE operating_country_code IS NULL
  AND upper(COALESCE(base_currency,'')) = 'NGN';

-- ---------------------------------------------------------------------------
-- 2. Restore the canonical business-country and localization resolvers.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.set_business_country(
  p_business_id uuid,
  p_country_code text,
  p_source text DEFAULT 'user_selected'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_country text := upper(trim(p_country_code));
  v_source text := lower(coalesce(p_source, 'user_selected'));
  v_user uuid := auth.uid();
  v_row public.avenize_country_localizations%ROWTYPE;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF v_source NOT IN ('user_selected','business_profile','billing','global_default') THEN
    RAISE EXCEPTION 'Invalid country source';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.businesses b
    WHERE b.id = p_business_id
      AND EXISTS (
        SELECT 1 FROM public.staff s
        WHERE s.business_id=b.id AND s.user_id=v_user
          AND coalesce(s.is_active,s.active,true)
      )
  ) THEN
    RAISE EXCEPTION 'Business access denied';
  END IF;

  SELECT * INTO v_row FROM public.avenize_country_localizations
  WHERE upper(country_code)=v_country AND is_active=true LIMIT 1;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Country is not currently supported by Avenize: %', v_country;
  END IF;

  UPDATE public.businesses
  SET operating_country_code=v_country,
      country_source=v_source,
      country_confirmed_at=CASE WHEN v_source='user_selected' THEN now() ELSE country_confirmed_at END,
      base_currency=coalesce(v_row.currency_code, base_currency),
      locale=coalesce(v_row.default_locale, locale),
      timezone=coalesce(v_row.default_timezone, timezone),
      updated_at=now()
  WHERE id=p_business_id;

  RETURN jsonb_build_object(
    'business_id', p_business_id,
    'country_code', v_row.country_code,
    'country_name', v_row.country_name,
    'currency_code', v_row.currency_code,
    'locale', v_row.default_locale,
    'timezone', v_row.default_timezone,
    'pricing_region', v_row.pricing_region,
    'policy_region', v_row.policy_region,
    'feature_region', v_row.feature_region,
    'source', v_source,
    'confirmed', v_source='user_selected'
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.resolve_business_context(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user uuid := auth.uid();
  v_country text;
  v_source text;
  v_row public.avenize_country_localizations%ROWTYPE;
  v_business public.businesses%ROWTYPE;
  v_locale public.user_locale%ROWTYPE;
  v_billing_country text;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;

  SELECT b.* INTO v_business FROM public.businesses b
  WHERE b.id=p_business_id
    AND EXISTS (
      SELECT 1 FROM public.staff s
      WHERE s.business_id=b.id AND s.user_id=v_user
        AND coalesce(s.is_active,s.active,true)
    );
  IF NOT FOUND THEN RAISE EXCEPTION 'Business access denied'; END IF;

  -- Business operating country is authoritative; IP movement never overwrites it.
  v_country := upper(nullif(trim(v_business.operating_country_code),''));
  v_source := coalesce(nullif(v_business.country_source,''), 'business_profile');

  IF v_country IS NULL THEN
    SELECT ul.* INTO v_locale FROM public.user_locale ul WHERE ul.user_id=v_user LIMIT 1;
    IF v_locale.country_confirmed AND v_locale.country_code IS NOT NULL THEN
      v_country := upper(v_locale.country_code);
      v_source := 'user_selected';
    END IF;
  END IF;

  IF v_country IS NULL THEN
    SELECT bs.billing_country_code INTO v_billing_country
    FROM public.business_subscriptions bs
    WHERE bs.business_id=p_business_id AND bs.billing_country_code IS NOT NULL
    ORDER BY bs.updated_at DESC NULLS LAST LIMIT 1;
    IF v_billing_country IS NOT NULL THEN
      v_country := upper(v_billing_country);
      v_source := 'billing';
    END IF;
  END IF;

  IF v_country IS NULL AND v_locale.detected_country_code IS NOT NULL THEN
    v_country := upper(v_locale.detected_country_code);
    v_source := 'ip';
  END IF;

  IF v_country IS NULL THEN
    v_country := 'NG';
    v_source := 'global_default';
  END IF;

  SELECT * INTO v_row FROM public.avenize_country_localizations
  WHERE upper(country_code)=v_country AND is_active=true LIMIT 1;
  IF NOT FOUND THEN
    SELECT * INTO v_row FROM public.avenize_country_localizations
    WHERE upper(country_code)='NG' AND is_active=true LIMIT 1;
    v_country := v_row.country_code;
    v_source := 'global_default';
  END IF;

  RETURN jsonb_build_object(
    'business_id', p_business_id,
    'country_code', v_country,
    'country_name', v_row.country_name,
    'country_source', v_source,
    'currency_code', coalesce(v_business.base_currency,v_row.currency_code),
    'locale', coalesce(v_business.locale,v_row.default_locale,'en'),
    'timezone', coalesce(v_business.timezone,v_row.default_timezone,'UTC'),
    'pricing_region', coalesce(v_row.pricing_region,'INTL'),
    'policy_region', coalesce(v_row.policy_region,v_country),
    'feature_region', coalesce(v_row.feature_region,v_country),
    'tax_engine_key', v_row.tax_engine_key,
    'payroll_engine_key', v_row.payroll_engine_key,
    'payment_engine_key', v_row.payment_engine_key,
    'banking_engine_key', v_row.banking_engine_key,
    'fiscal_year_start_month', coalesce(v_row.fiscal_year_start_month,1),
    'workweek_days', coalesce(v_row.workweek_days,ARRAY[1,2,3,4,5]),
    'holiday_calendar_key', coalesce(v_row.holiday_calendar_key, lower(v_country)||'_public_holidays'),
    'measurement_system', coalesce(v_row.measurement_system,'metric')
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_context_pricing(
  p_business_id uuid,
  p_billing_cycle text DEFAULT 'monthly'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_context jsonb;
  v_country text;
  v_cycle text := lower(coalesce(p_billing_cycle,'monthly'));
  v_result jsonb;
BEGIN
  PERFORM public.assert_business_access(p_business_id);
  IF v_cycle NOT IN ('monthly','yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle';
  END IF;

  v_context := public.resolve_business_context(p_business_id);
  v_country := v_context->>'country_code';

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'plan_code',plan_code,
    'currency_code',currency_code,
    'amount_minor',amount_minor,
    'tax_inclusive',tax_inclusive
  ) ORDER BY plan_code),'[]'::jsonb)
  INTO v_result
  FROM public.platform_country_pricing
  WHERE country_code=v_country AND billing_cycle=v_cycle AND active=true;

  RETURN jsonb_build_object(
    'country_code',v_country,
    'pricing_region',v_context->>'pricing_region',
    'currency_code',coalesce(
      v_context->>'currency_code',
      (SELECT currency_code FROM public.platform_country_pricing
       WHERE country_code=v_country AND billing_cycle=v_cycle AND active=true LIMIT 1)
    ),
    'billing_cycle',v_cycle,
    'plans',v_result
  );
END;
$$;

-- Only the intended authenticated business members may use business context/pricing.
REVOKE ALL ON FUNCTION public.set_business_country(uuid,text,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.set_business_country(uuid,text,text) TO authenticated;
REVOKE ALL ON FUNCTION public.resolve_business_context(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.resolve_business_context(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.get_context_pricing(uuid,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_context_pricing(uuid,text) TO authenticated;

-- ---------------------------------------------------------------------------
-- 3. Restore the business regional context and user localization APIs.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.get_business_regional_context(p_business_id uuid)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_context jsonb;
  v_user uuid := auth.uid();
  v_language text;
  v_user_timezone text;
  v_features jsonb;
  v_policies jsonb;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.staff s
    WHERE s.business_id=p_business_id AND s.user_id=v_user
      AND coalesce(s.is_active,s.active,true)
  ) THEN
    RAISE EXCEPTION 'Business access denied';
  END IF;

  v_context := public.resolve_business_context(p_business_id);

  SELECT coalesce(nullif(up.language,''), nullif(ul.language,''), v_context->>'locale'),
         coalesce(nullif(up.timezone,''), nullif(ul.timezone,''), v_context->>'timezone')
  INTO v_language, v_user_timezone
  FROM (SELECT 1) x
  LEFT JOIN public.user_preferences up ON up.user_id=v_user
  LEFT JOIN public.user_locale ul ON ul.user_id=v_user;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'feature_key',feature_key,
    'availability',availability,
    'reason',reason,
    'metadata',metadata
  ) ORDER BY feature_key),'[]'::jsonb)
  INTO v_features
  FROM public.platform_country_features
  WHERE country_code=(v_context->>'country_code') AND active=true;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'policy_key',policy_key,
    'policy_version',policy_version,
    'status',status,
    'required',required,
    'content_reference',content_reference,
    'effective_at',effective_at
  ) ORDER BY policy_key),'[]'::jsonb)
  INTO v_policies
  FROM public.platform_country_policies
  WHERE country_code=(v_context->>'country_code')
    AND status='active'
    AND (retired_at IS NULL OR retired_at > now());

  RETURN v_context || jsonb_build_object(
    'user_language',coalesce(v_language,'en'),
    'user_timezone',coalesce(v_user_timezone,v_context->>'timezone','UTC'),
    'features',v_features,
    'policies',v_policies
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.set_user_localization(
  p_language text DEFAULT NULL,
  p_timezone text DEFAULT NULL,
  p_locale text DEFAULT NULL,
  p_country_code text DEFAULT NULL,
  p_country_confirmed boolean DEFAULT false,
  p_country_source text DEFAULT 'user_selected'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_user uuid := auth.uid();
  v_country text := upper(nullif(trim(p_country_code),''));
  v_locale text := nullif(trim(p_locale),'');
  v_language text := nullif(trim(p_language),'');
  v_timezone text := nullif(trim(p_timezone),'');
  v_source text := lower(coalesce(p_country_source,'user_selected'));
  v_business uuid;
BEGIN
  IF v_user IS NULL THEN RAISE EXCEPTION 'Authentication required'; END IF;
  IF p_country_confirmed AND v_country IS NULL THEN
    RAISE EXCEPTION 'Confirmed country is required';
  END IF;
  IF p_country_confirmed AND NOT EXISTS (
    SELECT 1 FROM public.avenize_country_localizations
    WHERE country_code=v_country AND is_active=true
  ) THEN
    RAISE EXCEPTION 'Country is not currently supported by Avenize: %',v_country;
  END IF;
  IF v_source NOT IN ('user_selected','ip','browser','system') THEN
    RAISE EXCEPTION 'Invalid country source';
  END IF;

  SELECT s.business_id INTO v_business
  FROM public.staff s
  WHERE s.user_id=v_user AND coalesce(s.is_active,s.active,true)
  ORDER BY s.created_at
  LIMIT 1;

  INSERT INTO public.user_locale(
    user_id,language,locale,timezone,country_code,detected_country_code,
    country_confirmed,country_source,locale_source,updated_at
  )
  VALUES(
    v_user,v_language,v_locale,v_timezone,
    CASE WHEN p_country_confirmed THEN v_country ELSE NULL END,
    CASE WHEN NOT p_country_confirmed THEN v_country ELSE NULL END,
    p_country_confirmed,v_source,'user',now()
  )
  ON CONFLICT (user_id) DO UPDATE SET
    language=coalesce(EXCLUDED.language,user_locale.language),
    locale=coalesce(EXCLUDED.locale,user_locale.locale),
    timezone=coalesce(EXCLUDED.timezone,user_locale.timezone),
    country_code=CASE WHEN p_country_confirmed THEN v_country ELSE user_locale.country_code END,
    detected_country_code=CASE WHEN NOT p_country_confirmed THEN v_country ELSE user_locale.detected_country_code END,
    country_confirmed=CASE WHEN p_country_confirmed THEN true ELSE user_locale.country_confirmed END,
    country_source=CASE WHEN p_country_confirmed THEN v_source ELSE user_locale.country_source END,
    locale_source='user',
    updated_at=now();

  INSERT INTO public.user_preferences(user_id,language,timezone,updated_at)
  VALUES(v_user,v_language,v_timezone,now())
  ON CONFLICT (user_id) DO UPDATE SET
    language=coalesce(EXCLUDED.language,user_preferences.language),
    timezone=coalesce(EXCLUDED.timezone,user_preferences.timezone),
    updated_at=now();

  RETURN public.get_business_regional_context(v_business);
END;
$$;

REVOKE ALL ON FUNCTION public.get_business_regional_context(uuid) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_business_regional_context(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.set_user_localization(text,text,text,text,boolean,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.set_user_localization(text,text,text,text,boolean,text) TO authenticated;

COMMENT ON FUNCTION public.resolve_business_context(uuid) IS
  'Canonical Avenize business localization resolver. Business country is authoritative; confirmed user/billing/detected country is fallback context only.';
COMMENT ON FUNCTION public.get_business_regional_context(uuid) IS
  'Canonical regional context for UI, pricing, policies, feature availability and AI; combines business jurisdiction with user language/timezone.';
COMMENT ON FUNCTION public.set_user_localization(text,text,text,text,boolean,text) IS
  'Updates user language/timezone and optional confirmed country without changing business jurisdiction.';

-- ---------------------------------------------------------------------------
-- 4. Seed only missing country/plan/cycle prices; preserve existing price books.
-- ---------------------------------------------------------------------------

INSERT INTO public.platform_country_pricing(
  country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata
)
SELECT 'NG',p.plan_code,'monthly','NGN',p.founding_monthly_cents,false,p.is_sellable,
       jsonb_build_object('source','pricing_tiers','price_book','ng_founding')
FROM public.pricing_tiers p
WHERE p.founding_monthly_cents IS NOT NULL
ON CONFLICT (country_code,plan_code,billing_cycle) DO NOTHING;

INSERT INTO public.platform_country_pricing(
  country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata
)
SELECT 'NG',p.plan_code,'yearly','NGN',p.founding_yearly_cents,false,p.is_sellable,
       jsonb_build_object('source','pricing_tiers','price_book','ng_founding')
FROM public.pricing_tiers p
WHERE p.founding_yearly_cents IS NOT NULL
ON CONFLICT (country_code,plan_code,billing_cycle) DO NOTHING;

INSERT INTO public.platform_country_pricing(
  country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata
)
SELECT c.country_code,p.plan_code,'monthly','USD',p.usd_monthly_cents,false,p.is_sellable,
       jsonb_build_object('source','pricing_tiers','price_book','international_usd')
FROM public.avenize_country_localizations c
CROSS JOIN public.pricing_tiers p
WHERE c.is_active=true AND c.country_code <> 'NG' AND p.usd_monthly_cents IS NOT NULL
ON CONFLICT (country_code,plan_code,billing_cycle) DO NOTHING;

INSERT INTO public.platform_country_pricing(
  country_code,plan_code,billing_cycle,currency_code,amount_minor,tax_inclusive,active,metadata
)
SELECT c.country_code,p.plan_code,'yearly','USD',p.usd_yearly_cents,false,p.is_sellable,
       jsonb_build_object('source','pricing_tiers','price_book','international_usd')
FROM public.avenize_country_localizations c
CROSS JOIN public.pricing_tiers p
WHERE c.is_active=true AND c.country_code <> 'NG' AND p.usd_yearly_cents IS NOT NULL
ON CONFLICT (country_code,plan_code,billing_cycle) DO NOTHING;

-- ---------------------------------------------------------------------------
-- 5. Restore public pricing and hardened portal-session bearer contracts.
-- ---------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.get_public_regional_pricing(
  p_country_code text DEFAULT 'NG',
  p_billing_cycle text DEFAULT 'yearly'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
DECLARE
  v_country text := upper(nullif(trim(p_country_code),''));
  v_cycle text := lower(coalesce(p_billing_cycle,'yearly'));
  v_currency text;
  v_pricing_region text;
  v_plans jsonb;
BEGIN
  IF v_cycle NOT IN ('monthly','yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle';
  END IF;
  IF v_country IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.avenize_country_localizations
    WHERE country_code=v_country AND is_active=true
  ) THEN
    v_country := 'NG';
  END IF;

  SELECT coalesce(max(currency_code),'USD'),coalesce(max(pricing_region),'INTL')
  INTO v_currency,v_pricing_region
  FROM public.platform_country_pricing p
  LEFT JOIN public.avenize_country_localizations c ON c.country_code=p.country_code
  WHERE p.country_code=v_country AND p.billing_cycle=v_cycle AND p.active=true;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'plan_code',plan_code,
    'currency_code',currency_code,
    'amount_minor',amount_minor,
    'tax_inclusive',tax_inclusive
  ) ORDER BY plan_code),'[]'::jsonb)
  INTO v_plans
  FROM public.platform_country_pricing
  WHERE country_code=v_country AND billing_cycle=v_cycle AND active=true;

  RETURN jsonb_build_object(
    'country_code',v_country,
    'pricing_region',v_pricing_region,
    'currency_code',v_currency,
    'billing_cycle',v_cycle,
    'plans',v_plans
  );
END;
$$;

CREATE OR REPLACE FUNCTION public.get_public_country_options()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, extensions, pg_temp
AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'country_code',country_code,
    'country_name',country_name,
    'currency_code',currency_code
  ) ORDER BY country_name),'[]'::jsonb)
  FROM public.avenize_country_localizations
  WHERE is_active=true;
$$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
RETURNS TABLE(
  invitation_id uuid,
  business_id uuid,
  email text,
  can_view_invoices boolean,
  can_view_quotes boolean,
  can_view_projects boolean,
  can_submit_tickets boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'auth', 'storage', 'pg_temp'
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN;
  END IF;

  -- Only accepted, unexpired sessions refresh their activity timestamp.
  UPDATE public.portal_sessions ps
  SET last_active_at = now()
  FROM public.portal_invitations pi
  WHERE ps.token = p_token
    AND ps.expires_at > now()
    AND pi.id = ps.invitation_id
    AND pi.status = 'accepted';

  RETURN QUERY
  SELECT
    pi.id,
    pi.business_id,
    pi.email,
    pi.can_view_invoices,
    pi.can_view_quotes,
    pi.can_view_projects,
    pi.can_submit_tickets
  FROM public.portal_sessions ps
  JOIN public.portal_invitations pi
    ON pi.id = ps.invitation_id
  WHERE ps.token = p_token
    AND ps.expires_at > now()
    AND pi.status = 'accepted'
  LIMIT 1;
END;
$function$;

REVOKE ALL ON FUNCTION public.verify_portal_session(text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.verify_portal_session(text) TO anon, authenticated, service_role;

-- ---------------------------------------------------------------------------
-- 6. Restore lifecycle write lockdown and invoker-mode business RPCs.
-- ---------------------------------------------------------------------------

REVOKE INSERT, UPDATE, DELETE ON public.business_activity_lifecycles FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.business_activity_intervals FROM authenticated;
GRANT SELECT ON public.business_activity_lifecycles TO authenticated;
GRANT SELECT ON public.business_activity_intervals TO authenticated;

CREATE UNIQUE INDEX IF NOT EXISTS uq_business_activity_open_actor_type
  ON public.business_activity_lifecycles(business_id, actor_staff_id, lifecycle_type)
  WHERE state IN ('open','active','paused');

DO $$
BEGIN
  IF to_regprocedure('public.onboarding_funnel(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.onboarding_funnel(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.copilot_daily_usage(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.copilot_daily_usage(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.ignored_automations(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.ignored_automations(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.said_vs_used(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.said_vs_used(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.feature_activation(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.feature_activation(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.quick_turnoff(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.quick_turnoff(uuid) SECURITY INVOKER';
  END IF;
  IF to_regprocedure('public.workflow_funnel(uuid)') IS NOT NULL THEN
    EXECUTE 'ALTER FUNCTION public.workflow_funnel(uuid) SECURITY INVOKER';
  END IF;
END
$$;
