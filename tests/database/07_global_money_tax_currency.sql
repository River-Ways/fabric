-- Global money/tax/currency production contract smoke test.
DO $$
DECLARE
  v_currencies integer;
  v_tax_rules integer;
  v_bad_dimensions integer;
  v_bad_rates integer;
  v_anon_tax_acl boolean;
  v_anon_fx_acl boolean;
  v_public_tiers jsonb;
  v_public_countries jsonb;
  v_public_region jsonb;
  v_public_country_count integer;
  v_public_price_count integer;
BEGIN
  SELECT count(*) INTO v_currencies FROM public.currency_catalog WHERE is_active;
  IF v_currencies < 40 THEN RAISE EXCEPTION 'Expected >=40 active currencies, got %', v_currencies; END IF;

  SELECT count(*) INTO v_tax_rules FROM public.tax_rules;
  IF v_tax_rules < 38 THEN RAISE EXCEPTION 'Expected migrated tax rules for the current legal entities, got %', v_tax_rules; END IF;

  SELECT count(*) INTO v_bad_dimensions
  FROM public.accounts a
  JOIN public.legal_entities le ON le.id=a.legal_entity_id
  WHERE le.business_id IS NOT NULL AND le.business_id<>a.business_id;
  IF v_bad_dimensions<>0 THEN RAISE EXCEPTION 'Accounts contain cross-business legal-entity links: %', v_bad_dimensions; END IF;

  SELECT count(*) INTO v_bad_rates
  FROM public.exchange_rates
  WHERE base_currency IS NULL OR target_currency IS NULL OR rate IS NULL OR effective_from IS NULL;
  IF v_bad_rates<>0 THEN RAISE EXCEPTION 'Exchange-rate rows have incomplete canonical fields: %', v_bad_rates; END IF;

  SELECT has_function_privilege('anon','public.resolve_tax_rule(uuid,text,date)','EXECUTE') INTO v_anon_tax_acl;
  SELECT has_function_privilege('anon','public.get_exchange_rate_strict(text,text,date)','EXECUTE') INTO v_anon_fx_acl;
  IF v_anon_tax_acl OR v_anon_fx_acl THEN RAISE EXCEPTION 'Anonymous execution remains exposed on protected money/tax RPCs'; END IF;

  -- These five SECURITY DEFINER functions are intentionally public reference
  -- data / bearer-free calculations. Keep their fixed search_path and narrow
  -- output contracts explicit so the generic Supabase advisor warning is
  -- reviewed rather than "fixed" by breaking public pricing and onboarding.
  IF NOT has_function_privilege('anon','public.convert_currency(numeric,text,text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.get_exchange_rate(text,text)','EXECUTE')
     OR NOT has_function_privilege('anon','public.get_pricing_tiers()','EXECUTE')
     OR NOT has_function_privilege('anon','public.get_public_country_options()','EXECUTE')
     OR NOT has_function_privilege('anon','public.get_public_regional_pricing(text,text)','EXECUTE') THEN
    RAISE EXCEPTION 'Expected public reference-data RPC grants are missing';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_proc p
    WHERE p.oid = ANY(ARRAY[
      'public.convert_currency(numeric,text,text)'::regprocedure,
      'public.get_exchange_rate(text,text)'::regprocedure,
      'public.get_pricing_tiers()'::regprocedure,
      'public.get_public_country_options()'::regprocedure,
      'public.get_public_regional_pricing(text,text)'::regprocedure
    ])
    AND (NOT p.prosecdef OR array_to_string(p.proconfig, ',') NOT LIKE '%search_path=%')
  ) THEN
    RAISE EXCEPTION 'Public reference RPC lost SECURITY DEFINER or fixed search_path';
  END IF;

  IF public.get_exchange_rate('NGN','NGN') IS DISTINCT FROM 1::numeric
     OR public.convert_currency(100,'NGN','NGN') IS DISTINCT FROM 100::numeric
     OR public.convert_currency(100,'ZZZ','USD') IS NOT NULL THEN
    RAISE EXCEPTION 'Public currency functions returned an invalid same-currency or missing-rate result';
  END IF;

  v_public_tiers := public.get_pricing_tiers();
  IF jsonb_typeof(v_public_tiers) IS DISTINCT FROM 'array'
     OR coalesce(jsonb_array_length(v_public_tiers), -1) <> (SELECT count(*) FROM public.pricing_tiers WHERE is_sellable = true) THEN
    RAISE EXCEPTION 'Public pricing tiers must expose exactly the sellable tier set';
  END IF;

  v_public_countries := public.get_public_country_options();
  SELECT count(*) INTO v_public_country_count
  FROM public.avenize_country_localizations WHERE is_active = true;
  IF jsonb_typeof(v_public_countries) IS DISTINCT FROM 'array'
     OR coalesce(jsonb_array_length(v_public_countries), -1) <> v_public_country_count
     OR EXISTS (
       SELECT 1 FROM jsonb_array_elements(v_public_countries) AS country(item)
       WHERE (SELECT count(*) FROM jsonb_object_keys(country.item)) <> 3
          OR NOT (country.item ? 'country_code' AND country.item ? 'country_name' AND country.item ? 'currency_code')
     ) THEN
    RAISE EXCEPTION 'Public country options must return only active country, name, and currency fields';
  END IF;

  v_public_region := public.get_public_regional_pricing('NG','yearly');
  SELECT count(*) INTO v_public_price_count
  FROM public.platform_country_pricing
  WHERE country_code = 'NG' AND billing_cycle = 'yearly' AND active = true;
  IF v_public_region->>'country_code' IS DISTINCT FROM 'NG'
     OR v_public_region->>'billing_cycle' IS DISTINCT FROM 'yearly'
     OR jsonb_typeof(v_public_region->'plans') IS DISTINCT FROM 'array'
     OR coalesce(jsonb_array_length(v_public_region->'plans'), -1) <> v_public_price_count THEN
    RAISE EXCEPTION 'Public regional pricing did not return the active NG yearly price set';
  END IF;

  v_public_region := public.get_public_regional_pricing('ZZ','yearly');
  IF v_public_region->>'country_code' IS DISTINCT FROM 'NG' THEN
    RAISE EXCEPTION 'Unknown public pricing country must fall back to NG';
  END IF;

  BEGIN
    PERFORM public.get_public_regional_pricing('NG','weekly');
    RAISE EXCEPTION 'Invalid public pricing billing cycle was accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'Invalid public pricing billing cycle was accepted' THEN RAISE; END IF;
  END;
END $$;

SELECT
  (SELECT count(*) FROM public.currency_catalog WHERE is_active) AS active_currency_count,
  (SELECT count(*) FROM public.tax_rules) AS tax_rule_count,
  (SELECT count(*) FROM public.businesses) AS business_count,
  (SELECT count(*) FROM public.accounts WHERE legal_entity_id IS NOT NULL) AS accounts_with_legal_entity,
  (SELECT count(*) FROM public.exchange_rates) AS exchange_rate_rows;
