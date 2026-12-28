-- Reconciled public country/pricing catalog must work on a fresh migration chain.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_pricing jsonb;
  v_fallback jsonb;
  v_has_ng boolean;
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'platform_country_pricing'
      AND c.relrowsecurity
  ) THEN
    RAISE EXCEPTION 'platform_country_pricing must have RLS enabled';
  END IF;

  IF has_table_privilege('anon', 'public.platform_country_pricing', 'SELECT') THEN
    RAISE EXCEPTION 'anonymous callers must not read the pricing table directly';
  END IF;

  IF NOT has_table_privilege('authenticated', 'public.platform_country_pricing', 'SELECT') THEN
    RAISE EXCEPTION 'authenticated pricing catalog read privilege is missing';
  END IF;

  IF NOT has_function_privilege('anon', 'public.get_public_country_options()', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.get_public_regional_pricing(text,text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'reviewed public pricing RPC grants are missing';
  END IF;

  SELECT public.get_public_regional_pricing('NG', 'yearly') INTO v_pricing;
  IF v_pricing->>'country_code' <> 'NG'
     OR v_pricing->>'currency_code' <> 'NGN'
     OR v_pricing->>'pricing_region' <> 'NG'
     OR jsonb_array_length(v_pricing->'plans') <> 5 THEN
    RAISE EXCEPTION 'Nigeria yearly public pricing catalog is incomplete: %', v_pricing;
  END IF;

  SELECT public.get_public_regional_pricing('XX', 'yearly') INTO v_fallback;
  IF v_fallback->>'country_code' <> 'NG' THEN
    RAISE EXCEPTION 'unknown country must use the documented NG fallback';
  END IF;

  SELECT EXISTS (
    SELECT 1
    FROM jsonb_array_elements(public.get_public_country_options()) AS item
    WHERE item->>'country_code' = 'NG'
  ) INTO v_has_ng;

  IF NOT v_has_ng THEN
    RAISE EXCEPTION 'public country options must include active Nigeria';
  END IF;
END;
$$;

SELECT 'public regional pricing catalog assertions passed' AS result;
