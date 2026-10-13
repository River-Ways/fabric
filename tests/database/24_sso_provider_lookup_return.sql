\set ON_ERROR_STOP on

-- Regression for get_enabled_sso_providers: a public slug lookup must return
-- only enabled, public-facing provider metadata and an empty array for misses.
DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_business uuid := gen_random_uuid();
  v_google uuid := gen_random_uuid();
  v_azure uuid := gen_random_uuid();
  v_slug text := 'sso-lookup-' || replace(gen_random_uuid()::text, '-', '');
  v_result jsonb;
BEGIN
  IF NOT has_function_privilege('anon', 'public.get_enabled_sso_providers(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'public SSO lookup must remain callable before authentication';
  END IF;

  INSERT INTO public.organizations (id, name)
  VALUES (v_org, 'SSO lookup regression');

  INSERT INTO public.businesses (id, name, organization_id, slug)
  VALUES (v_business, 'SSO lookup regression', v_org, v_slug);

  INSERT INTO public.sso_providers
    (id, business_id, provider, label, enabled, client_id, issuer, metadata_url, entity_id)
  VALUES
    (v_google, v_business, 'google', 'Google Workspace', true, 'private-client-id', 'https://issuer.example.invalid', 'https://metadata.example.invalid', 'private-entity'),
    (v_azure, v_business, 'azure', 'Microsoft Entra', false, 'disabled-client-id', 'https://disabled.example.invalid', null, null);

  v_result := public.get_enabled_sso_providers(v_slug);
  IF v_result IS NULL
     OR jsonb_typeof(v_result) <> 'array'
     OR jsonb_array_length(v_result) <> 1
     OR v_result -> 0 IS DISTINCT FROM jsonb_build_object('provider', 'google', 'label', 'Google Workspace') THEN
    RAISE EXCEPTION 'lookup must return exactly the enabled public provider label: %', v_result;
  END IF;

  v_result := public.get_enabled_sso_providers('missing-' || v_slug);
  IF v_result IS DISTINCT FROM '[]'::jsonb THEN
    RAISE EXCEPTION 'unknown business slug must return an empty array, got %', v_result;
  END IF;

  v_result := public.get_enabled_sso_providers('   ');
  IF v_result <> '[]'::jsonb THEN
    RAISE EXCEPTION 'blank business slug must return an empty array, got %', v_result;
  END IF;

  DELETE FROM public.sso_providers WHERE id IN (v_google, v_azure);
  DELETE FROM public.businesses WHERE id = v_business;
  DELETE FROM public.organizations WHERE id = v_org;

  RAISE NOTICE 'SSO provider lookup regression PASS';
END
$test$;

SELECT 'SSO PROVIDER LOOKUP RETURN PASS' AS result;
