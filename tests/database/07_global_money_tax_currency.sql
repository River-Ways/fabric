-- Global money/tax/currency production contract smoke test.
DO $$
DECLARE
  v_currencies integer;
  v_tax_rules integer;
  v_expected_rules integer;
  v_bad_dimensions integer;
  v_bad_rates integer;
  v_anon_tax_acl boolean;
  v_anon_fx_acl boolean;
BEGIN
  SELECT count(*) INTO v_currencies FROM public.currency_catalog WHERE is_active;
  IF v_currencies < 40 THEN RAISE EXCEPTION 'Expected >=40 active currencies, got %', v_currencies; END IF;

  -- tax_rules is migrated from tax_configurations JOIN legal_entities. The
  -- original assertion hard-coded the production volume (>= 38), which can never
  -- hold on a fresh database: a clean rehearsal has no source rows to migrate, so
  -- the correct result is zero rules, not 38. Assert the migration invariant
  -- instead, which is meaningful on any database:
  --   no source rows  -> no rules (a rule with no configuration is an orphan)
  --   source rows     -> the migration must have produced rules
  SELECT count(*) INTO v_tax_rules FROM public.tax_rules;
  SELECT count(*) INTO v_expected_rules
  FROM public.tax_configurations tc
  JOIN public.legal_entities le ON le.business_id = tc.business_id
  WHERE tc.is_active;
  IF v_expected_rules = 0 AND v_tax_rules <> 0 THEN
    RAISE EXCEPTION 'Orphan tax rules: % rules with no active configuration', v_tax_rules;
  END IF;
  IF v_expected_rules > 0 AND v_tax_rules = 0 THEN
    RAISE EXCEPTION 'Tax-rule migration produced nothing for % active configurations', v_expected_rules;
  END IF;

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
END $$;

SELECT
  (SELECT count(*) FROM public.currency_catalog WHERE is_active) AS active_currency_count,
  (SELECT count(*) FROM public.tax_rules) AS tax_rule_count,
  (SELECT count(*) FROM public.businesses) AS business_count,
  (SELECT count(*) FROM public.accounts WHERE legal_entity_id IS NOT NULL) AS accounts_with_legal_entity,
  (SELECT count(*) FROM public.exchange_rates) AS exchange_rate_rows;
