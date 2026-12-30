-- Avenize authoritative multi-currency pricing governance.
-- USD is the commercial catalogue; NGN is derived at the founder-approved
-- fixed policy rate. Values are stored in minor units: USD cents / NGN kobo.
BEGIN;

CREATE TABLE IF NOT EXISTS public.pricing_fx_policy (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton IS TRUE),
  ngn_per_usd numeric(12,4) NOT NULL CHECK (ngn_per_usd > 0),
  effective_at timestamptz NOT NULL,
  approved_by text NOT NULL,
  approval_reference text NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.pricing_fx_policy ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pricing_fx_policy FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE ON public.pricing_fx_policy TO service_role;

INSERT INTO public.pricing_fx_policy
  (singleton, ngn_per_usd, effective_at, approved_by, approval_reference)
VALUES
  (true, 1500, now(), 'founder-approved', 'Avenize pricing governance decision 2026-12-30')
ON CONFLICT (singleton) DO NOTHING;

CREATE TABLE IF NOT EXISTS public.pricing_fx_policy_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  old_ngn_per_usd numeric(12,4),
  new_ngn_per_usd numeric(12,4) NOT NULL,
  effective_at timestamptz NOT NULL,
  approved_by text NOT NULL,
  approval_reference text NOT NULL,
  recorded_at timestamptz NOT NULL DEFAULT now()
);

-- The pricing catalogue is public-read, never client-writable.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON TABLE public.pricing_tiers
  FROM PUBLIC, anon, authenticated;

ALTER TABLE public.pricing_fx_policy_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pricing_fx_policy_events FROM PUBLIC, anon, authenticated, service_role;
-- Only the SECURITY DEFINER audit trigger may append events; service_role is read-only.
GRANT SELECT ON public.pricing_fx_policy_events TO service_role;

INSERT INTO public.pricing_fx_policy_events
  (old_ngn_per_usd, new_ngn_per_usd, effective_at, approved_by, approval_reference)
SELECT NULL, 1500, effective_at, approved_by, approval_reference
FROM public.pricing_fx_policy
WHERE singleton
  AND NOT EXISTS (SELECT 1 FROM public.pricing_fx_policy_events);

CREATE OR REPLACE FUNCTION public.audit_pricing_fx_policy_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.pricing_fx_policy_events
    (old_ngn_per_usd, new_ngn_per_usd, effective_at, approved_by, approval_reference)
  VALUES
    (OLD.ngn_per_usd, NEW.ngn_per_usd, NEW.effective_at, NEW.approved_by, NEW.approval_reference);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS pricing_fx_policy_audit_update ON public.pricing_fx_policy;
CREATE TRIGGER pricing_fx_policy_audit_update
AFTER UPDATE OF ngn_per_usd, effective_at, approved_by, approval_reference
ON public.pricing_fx_policy
FOR EACH ROW
WHEN (
  OLD.ngn_per_usd IS DISTINCT FROM NEW.ngn_per_usd
  OR OLD.effective_at IS DISTINCT FROM NEW.effective_at
  OR OLD.approved_by IS DISTINCT FROM NEW.approved_by
  OR OLD.approval_reference IS DISTINCT FROM NEW.approval_reference
)
EXECUTE FUNCTION public.audit_pricing_fx_policy_change();

-- Trigger-only functions must not become callable Data API endpoints.
REVOKE ALL ON FUNCTION public.audit_pricing_fx_policy_change() FROM PUBLIC, anon, authenticated, service_role;

CREATE OR REPLACE FUNCTION public.reject_pricing_fx_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_temp
AS $$
BEGIN
  RAISE EXCEPTION 'Pricing FX policy events are append-only';
END;
$$;

DROP TRIGGER IF EXISTS pricing_fx_events_no_update ON public.pricing_fx_policy_events;
CREATE TRIGGER pricing_fx_events_no_update
BEFORE UPDATE OR DELETE ON public.pricing_fx_policy_events
FOR EACH ROW EXECUTE FUNCTION public.reject_pricing_fx_event_mutation();
REVOKE ALL ON FUNCTION public.reject_pricing_fx_event_mutation() FROM PUBLIC, anon, authenticated, service_role;

-- Canonical price resolver. Returns minor units (NGN kobo or USD cents).
CREATE OR REPLACE FUNCTION public.avenize_plan_price_minor_units(
  p_plan_code text,
  p_billing_cycle text,
  p_currency text
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_usd_price bigint;
  v_rate numeric(12,4);
  v_currency text := upper(coalesce(p_currency, ''));
BEGIN
  IF p_billing_cycle IS NULL OR p_billing_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle' USING ERRCODE = '22023';
  END IF;
  IF v_currency NOT IN ('NGN', 'USD') THEN
    RAISE EXCEPTION 'Unsupported pricing currency' USING ERRCODE = '22023';
  END IF;

  SELECT CASE
    WHEN t.founding_period_ends_at IS NOT NULL
      AND now() > t.founding_period_ends_at
      AND CASE WHEN p_billing_cycle = 'yearly'
        THEN t.usd_future_yearly_cents ELSE t.usd_future_monthly_cents END IS NOT NULL
      THEN CASE WHEN p_billing_cycle = 'yearly'
        THEN t.usd_future_yearly_cents ELSE t.usd_future_monthly_cents END
    ELSE CASE WHEN p_billing_cycle = 'yearly'
      THEN t.usd_founding_yearly_cents ELSE t.usd_founding_monthly_cents END
  END
  INTO v_usd_price
  FROM public.pricing_tiers AS t
  WHERE t.plan_code = p_plan_code
    AND t.is_sellable IS TRUE;

  IF v_usd_price IS NULL OR v_usd_price <= 0 THEN
    RAISE EXCEPTION 'No active USD price configured for plan %', p_plan_code
      USING ERRCODE = 'P0002';
  END IF;

  IF v_currency = 'USD' THEN
    RETURN v_usd_price;
  END IF;

  -- Resolve the latest effective policy event, not merely the singleton
  -- configuration row. This preserves the currently active rate when an
  -- approved future-dated rate has already been recorded.
  SELECT e.new_ngn_per_usd INTO v_rate
  FROM public.pricing_fx_policy_events AS e
  WHERE e.effective_at <= now()
  ORDER BY e.effective_at DESC, e.recorded_at DESC, e.id DESC
  LIMIT 1;

  IF v_rate IS NULL OR v_rate <= 0 THEN
    RAISE EXCEPTION 'No effective NGN/USD pricing policy is configured'
      USING ERRCODE = 'P0002';
  END IF;

  -- USD cents × NGN per USD = NGN kobo. Round only at the minor-unit boundary.
  RETURN round(v_usd_price::numeric * v_rate)::bigint;
END;
$$;

REVOKE ALL ON FUNCTION public.avenize_plan_price_minor_units(text,text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.avenize_plan_price_minor_units(text,text,text)
  TO authenticated, service_role;

-- Preserve established RPC signatures while routing both through one resolver.
CREATE OR REPLACE FUNCTION public.plan_price_cents(p_plan_code text, p_billing_cycle text)
RETURNS integer
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_price bigint;
BEGIN
  v_price := public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'NGN');
  IF v_price > 2147483647 THEN
    RAISE EXCEPTION 'NGN plan price exceeds supported integer range';
  END IF;
  RETURN v_price::integer;
END;
$$;

CREATE OR REPLACE FUNCTION public.plan_price_usd_cents(p_plan_code text, p_billing_cycle text)
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'USD');
$$;

REVOKE ALL ON FUNCTION public.plan_price_cents(text,text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.plan_price_usd_cents(text,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.plan_price_cents(text,text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.plan_price_usd_cents(text,text) TO authenticated, service_role;

-- The public catalogue and all checkout paths now expose the same effective
-- price selection. VAT remains separately calculated by the checkout layer.
CREATE OR REPLACE FUNCTION public.get_pricing_tiers()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'plan_code', t.plan_code,
    'display_name', t.display_name,
    'tagline', t.tagline,
    'features', t.features,
    'monthly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'NGN'),
    'yearly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'yearly', 'NGN'),
    'usd_monthly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'USD'),
    'usd_yearly_cents', public.avenize_plan_price_minor_units(t.plan_code, 'yearly', 'USD'),
    'is_founding_price', NOT (
      t.founding_period_ends_at IS NOT NULL
      AND now() > t.founding_period_ends_at
      AND t.usd_future_monthly_cents IS NOT NULL
    ),
    'founding_label', t.founding_label,
    'founding_period_ends_at', t.founding_period_ends_at,
    'seats_included', t.seats_included,
    'is_popular', t.is_popular,
    'display_order', t.display_order,
    'currency_policy_rate', (
      SELECT e.new_ngn_per_usd
      FROM public.pricing_fx_policy_events AS e
      WHERE e.effective_at <= now()
      ORDER BY e.effective_at DESC, e.recorded_at DESC, e.id DESC
      LIMIT 1
    )
  ) ORDER BY t.display_order), '[]'::jsonb)
  FROM public.pricing_tiers AS t
  WHERE t.is_sellable IS TRUE;
$$;

REVOKE ALL ON FUNCTION public.get_pricing_tiers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_pricing_tiers() TO anon, authenticated, service_role;

-- Keep legacy NGN columns consistent as mirrors for older read-only consumers.
UPDATE public.pricing_tiers AS t
SET founding_monthly_cents = public.avenize_plan_price_minor_units(t.plan_code, 'monthly', 'NGN'),
    founding_yearly_cents = public.avenize_plan_price_minor_units(t.plan_code, 'yearly', 'NGN'),
    future_monthly_cents = round(t.usd_future_monthly_cents::numeric *
      (SELECT ngn_per_usd FROM public.pricing_fx_policy WHERE singleton IS TRUE))::bigint,
    future_yearly_cents = round(t.usd_future_yearly_cents::numeric *
      (SELECT ngn_per_usd FROM public.pricing_fx_policy WHERE singleton IS TRUE))::bigint
WHERE t.plan_code IN ('starter','team','business','pro','scale');

COMMENT ON TABLE public.pricing_fx_policy IS
  'Founder-approved NGN conversion policy for Avenize SaaS pricing. USD catalogue remains authoritative; NGN minor units are derived from USD minor units.';
COMMENT ON TABLE public.pricing_fx_policy_events IS
  'Append-only audit history of approved Avenize NGN/USD pricing policy changes.';
COMMENT ON FUNCTION public.avenize_plan_price_minor_units(text,text,text) IS
  'Canonical effective plan price in minor units: USD cents directly from the approved USD catalogue, NGN kobo derived using the effective founder-approved FX policy.';

COMMIT;
