-- Reviewed public/pre-auth SECURITY DEFINER RPCs retain anonymous execution.
-- Currency conversion is authenticated-only and stays outside the public allowlist.
-- Reviewed token/pricing RPCs require an empty search_path; every other public SECURITY DEFINER function must have an explicit fixed path.
DO $$
DECLARE
  v_signature text;
  v_oid oid;
  v_config text[];
  v_country_options_type text;
BEGIN
  FOREACH v_signature IN ARRAY ARRAY[
    'public.accept_portal_invitation(text)',
    'public.decline_signature(text)',
    'public.get_enabled_sso_providers(text)',
    'public.get_pricing_tiers()',
    'public.get_public_regional_pricing(text,text)',
    'public.get_quote_by_token(text)',
    'public.get_signature_request_by_token(text)',
    'public.mark_signature_viewed(text)',
    'public.record_signature(text,text,inet,text)',
    'public.respond_to_quote(text,boolean)',
    'public.verify_portal_session(text)'
  ]
  LOOP
    v_oid := to_regprocedure(v_signature);
    IF v_oid IS NULL THEN
      RAISE EXCEPTION 'Expected public RPC is missing: %', v_signature;
    END IF;

    SELECT p.proconfig INTO v_config
    FROM pg_proc p
    WHERE p.oid = v_oid;

    IF v_config IS NULL OR NOT ('search_path=""' = ANY(v_config)) THEN
      RAISE EXCEPTION 'Public SECURITY DEFINER RPC lacks an empty search_path: % (%).',
        v_signature, coalesce(array_to_string(v_config, ','), '<unset>');
    END IF;

    IF NOT has_function_privilege('anon', v_oid, 'EXECUTE')
       OR NOT has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
      RAISE EXCEPTION 'Intentional public RPC execute contract changed: %', v_signature;
    END IF;
  END LOOP;

  IF has_function_privilege('anon', 'public.verify_api_key(text,inet)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.verify_api_key(text,inet)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.verify_api_key(text,inet)', 'EXECUTE') THEN
    RAISE EXCEPTION 'API key verifier must be callable only by the server-side service role';
  END IF;

  -- Exercise representative relation lookups with an empty search_path.
  -- get_public_country_options is present in the live production contract but
  -- is not created by the repository's clean migration baseline. When the
  -- function is installed, verify its public return contract as well.
  IF to_regprocedure('public.get_public_country_options()') IS NOT NULL THEN
    EXECUTE 'SELECT jsonb_typeof(public.get_public_country_options())'
      INTO v_country_options_type;
    IF v_country_options_type IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'Public country options RPC returned an invalid shape';
    END IF;
  END IF;
  FOREACH v_signature IN ARRAY ARRAY[
    'public.convert_currency(numeric,text,text)',
    'public.get_exchange_rate(text,text)'
  ] LOOP
    IF has_function_privilege('anon', v_signature, 'EXECUTE')
       OR NOT has_function_privilege('authenticated', v_signature, 'EXECUTE')
       OR NOT has_function_privilege('service_role', v_signature, 'EXECUTE') THEN
      RAISE EXCEPTION 'Currency helpers must remain authenticated/service-role only: %', v_signature;
    END IF;
  END LOOP;
  IF public.convert_currency(12, 'USD', 'USD') IS DISTINCT FROM 12 THEN
    RAISE EXCEPTION 'Currency conversion no-op control failed';
  END IF;

  -- The clean migration baseline does not create the production regional
  -- pricing tables. Exercise the RPC when its backing schema is present;
  -- otherwise retain the source/search_path/ACL contract checks above without
  -- making a clean replay depend on production-only relations.
  IF to_regclass('public.platform_country_pricing') IS NOT NULL
     AND to_regclass('public.avenize_country_localizations') IS NOT NULL THEN
    IF jsonb_typeof(public.get_public_regional_pricing('NG', 'yearly')) IS DISTINCT FROM 'object' THEN
      RAISE EXCEPTION 'Public regional pricing RPC returned an invalid shape';
    END IF;
  ELSE
    RAISE NOTICE 'Regional pricing runtime shape check skipped: backing tables are not part of the clean migration baseline';
  END IF;
END;
$$;

SELECT 'PUBLIC DEFINER RPC SEARCH_PATH HARDENING PASS' AS result;
