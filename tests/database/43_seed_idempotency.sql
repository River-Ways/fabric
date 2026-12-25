-- Regression: nullable seed keys must remain unique and replay as upserts.
-- Run only after the complete migration chain has been applied to disposable PG15.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_before integer;
  v_after integer;
BEGIN
  SELECT count(*) INTO v_before
  FROM public.commercial_prices
  WHERE product_code = 'marketplace_access'
    AND currency = 'USD'
    AND billing_cycle = 'monthly'
    AND region_code IS NULL;

  IF v_before <> 1 THEN
    RAISE EXCEPTION 'expected exactly one global marketplace_access monthly USD price, found %', v_before;
  END IF;

  INSERT INTO public.commercial_prices
    (product_code,currency,billing_cycle,amount_minor,future_amount_minor,effective_at,region_code,is_sellable,price_locked)
  VALUES
    ('marketplace_access','USD','monthly',14900,19900,NULL,NULL,true,true)
  ON CONFLICT (product_code,currency,billing_cycle,region_code) DO UPDATE SET
    amount_minor=EXCLUDED.amount_minor,
    future_amount_minor=EXCLUDED.future_amount_minor,
    is_sellable=EXCLUDED.is_sellable,
    updated_at=now();

  SELECT count(*) INTO v_after
  FROM public.commercial_prices
  WHERE product_code = 'marketplace_access'
    AND currency = 'USD'
    AND billing_cycle = 'monthly'
    AND region_code IS NULL;

  IF v_after <> v_before THEN
    RAISE EXCEPTION 'commercial_prices seed replay changed row count from % to %', v_before, v_after;
  END IF;

  SELECT count(*) INTO v_before
  FROM public.email_templates
  WHERE template_type = 'welcome_owner'
    AND business_id IS NULL
    AND is_default IS TRUE;

  IF v_before <> 1 THEN
    RAISE EXCEPTION 'expected exactly one default welcome_owner template, found %', v_before;
  END IF;

  INSERT INTO public.email_templates
    (template_type,subject,heading,body,cta_text,is_default)
  VALUES
    ('welcome_owner','Replay probe','Replay probe','Replay probe','Replay probe',TRUE)
  ON CONFLICT (template_type) WHERE business_id IS NULL AND is_default IS TRUE
  DO UPDATE SET
    subject=EXCLUDED.subject,
    heading=EXCLUDED.heading,
    body=EXCLUDED.body,
    cta_text=EXCLUDED.cta_text,
    is_default=TRUE,
    updated_at=now();

  SELECT count(*) INTO v_after
  FROM public.email_templates
  WHERE template_type = 'welcome_owner'
    AND business_id IS NULL
    AND is_default IS TRUE;

  IF v_after <> v_before THEN
    RAISE EXCEPTION 'email_templates seed replay changed row count from % to %', v_before, v_after;
  END IF;
END;
$$;
