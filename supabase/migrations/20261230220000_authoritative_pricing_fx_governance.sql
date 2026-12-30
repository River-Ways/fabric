-- Avenize pricing governance: USD catalogue is authoritative; NGN is derived
-- using the centrally governed 1,500 NGN per USD policy. Existing customer
-- subscription/payment/invoice/quote snapshots are deliberately untouched.
BEGIN;

CREATE TABLE IF NOT EXISTS public.pricing_fx_policy (
  policy_key text PRIMARY KEY CHECK (policy_key = 'catalogue'),
  ngn_per_usd numeric(12,4) NOT NULL CHECK (ngn_per_usd > 0),
  effective_from timestamptz NOT NULL,
  reason text NOT NULL CHECK (length(btrim(reason)) > 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  updated_by uuid
);

CREATE TABLE IF NOT EXISTS public.pricing_fx_policy_events (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  policy_key text NOT NULL,
  old_ngn_per_usd numeric(12,4),
  new_ngn_per_usd numeric(12,4) NOT NULL,
  effective_from timestamptz NOT NULL,
  reason text NOT NULL,
  changed_at timestamptz NOT NULL DEFAULT now(),
  changed_by uuid
);

ALTER TABLE public.pricing_fx_policy ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pricing_fx_policy_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.pricing_fx_policy, public.pricing_fx_policy_events FROM PUBLIC, anon, authenticated, service_role;
GRANT SELECT, INSERT, UPDATE ON public.pricing_fx_policy TO service_role;
GRANT SELECT ON public.pricing_fx_policy_events TO service_role;

CREATE POLICY pricing_fx_policy_service_role ON public.pricing_fx_policy
  FOR ALL TO service_role USING (true) WITH CHECK (true);
CREATE POLICY pricing_fx_events_service_role ON public.pricing_fx_policy_events
  FOR SELECT TO service_role USING (true);

CREATE OR REPLACE FUNCTION public.audit_pricing_fx_policy_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  INSERT INTO public.pricing_fx_policy_events (
    policy_key, old_ngn_per_usd, new_ngn_per_usd,
    effective_from, reason, changed_by
  ) VALUES (
    NEW.policy_key,
    CASE WHEN TG_OP = 'UPDATE' THEN OLD.ngn_per_usd ELSE NULL END,
    NEW.ngn_per_usd,
    NEW.effective_from,
    NEW.reason,
    NEW.updated_by
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS pricing_fx_policy_audit ON public.pricing_fx_policy;
CREATE TRIGGER pricing_fx_policy_audit
AFTER INSERT OR UPDATE ON public.pricing_fx_policy
FOR EACH ROW EXECUTE FUNCTION public.audit_pricing_fx_policy_change();

CREATE OR REPLACE FUNCTION public.reject_pricing_fx_event_mutation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RAISE EXCEPTION 'pricing FX policy events are append-only';
END;
$$;

DROP TRIGGER IF EXISTS pricing_fx_events_no_update ON public.pricing_fx_policy_events;
CREATE TRIGGER pricing_fx_events_no_update
BEFORE UPDATE OR DELETE ON public.pricing_fx_policy_events
FOR EACH ROW EXECUTE FUNCTION public.reject_pricing_fx_event_mutation();

INSERT INTO public.pricing_fx_policy (
  policy_key, ngn_per_usd, effective_from, reason, updated_by
) VALUES (
  'catalogue', 1500, now(),
  'Founder-approved Avenize catalogue conversion: NGN 1,500 per USD 1',
  NULL
)
ON CONFLICT (policy_key) DO NOTHING;

CREATE OR REPLACE FUNCTION public.avenize_plan_price_minor_units(
  p_plan_code text,
  p_billing_cycle text,
  p_currency text
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_usd_cents bigint;
  v_rate numeric(12,4);
  v_price bigint;
  v_currency text := upper(coalesce(p_currency, ''));
BEGIN
  IF p_billing_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle' USING ERRCODE = '22023';
  END IF;
  IF v_currency NOT IN ('USD', 'NGN') THEN
    RAISE EXCEPTION 'Unsupported pricing currency' USING ERRCODE = '22023';
  END IF;

  SELECT
    CASE
      WHEN p_billing_cycle = 'yearly' THEN
        CASE WHEN t.founding_period_ends_at IS NOT NULL
                   AND now() > t.founding_period_ends_at
                   AND t.usd_future_yearly_cents IS NOT NULL
             THEN t.usd_future_yearly_cents
             ELSE t.usd_founding_yearly_cents END
      ELSE
        CASE WHEN t.founding_period_ends_at IS NOT NULL
                   AND now() > t.founding_period_ends_at
                   AND t.usd_future_monthly_cents IS NOT NULL
             THEN t.usd_future_monthly_cents
             ELSE t.usd_founding_monthly_cents END
    END
  INTO v_usd_cents
  FROM public.pricing_tiers AS t
  WHERE t.plan_code = p_plan_code
    AND t.is_sellable = true;

  IF v_usd_cents IS NULL OR v_usd_cents <= 0 THEN
    RAISE EXCEPTION 'USD catalogue price is not configured for plan %', p_plan_code
      USING ERRCODE = '22023';
  END IF;

  IF v_currency = 'USD' THEN
    RETURN v_usd_cents;
  END IF;

  SELECT p.ngn_per_usd INTO v_rate
  FROM public.pricing_fx_policy AS p
  WHERE p.policy_key = 'catalogue'
    AND p.effective_from <= now();

  IF v_rate IS NULL OR v_rate <= 0 THEN
    RAISE EXCEPTION 'NGN pricing FX policy is not configured';
  END IF;

  -- USD cents × NGN/USD = NGN kobo. The approved rate is integral,
  -- but ROUND protects the contract if a future reviewed rate has decimals.
  v_price := round(v_usd_cents * v_rate)::bigint;
  IF v_price <= 0 THEN
    RAISE EXCEPTION 'Resolved price is invalid';
  END IF;
  RETURN v_price;
END;
$$;

CREATE OR REPLACE FUNCTION public.plan_price_cents(
  p_plan_code text,
  p_billing_cycle text
)
RETURNS integer
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'NGN')::integer;
END;
$$;

CREATE OR REPLACE FUNCTION public.plan_price_usd_cents(
  p_plan_code text,
  p_billing_cycle text
)
RETURNS bigint
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
  RETURN public.avenize_plan_price_minor_units(p_plan_code, p_billing_cycle, 'USD');
END;
$$;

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

REVOKE ALL ON FUNCTION public.audit_pricing_fx_policy_change() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.reject_pricing_fx_event_mutation() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.avenize_plan_price_minor_units(text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.plan_price_cents(text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.plan_price_usd_cents(text, text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.get_pricing_tiers() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.avenize_plan_price_minor_units(text, text, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.plan_price_cents(text, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.plan_price_usd_cents(text, text) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_pricing_tiers() TO anon, authenticated, service_role;

COMMENT ON TABLE public.pricing_fx_policy IS
  'Centrally governed conversion used to derive NGN catalogue amounts from authoritative USD cents. Policy changes are audited.';
COMMENT ON TABLE public.pricing_fx_policy_events IS
  'Append-only audit log for Avenize pricing FX policy changes.';
COMMENT ON FUNCTION public.avenize_plan_price_minor_units(text, text, text) IS
  'Single effective-price resolver. USD catalogue cents are authoritative; NGN kobo are USD cents multiplied by the active approved NGN/USD policy. VAT is excluded.';

COMMIT;
