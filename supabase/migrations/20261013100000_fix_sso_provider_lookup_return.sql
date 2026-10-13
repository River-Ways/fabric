-- Repair the public SSO provider lookup's missing RETURN.
-- The previous PL/pgSQL body executed a SELECT without INTO/PERFORM/RETURN,
-- which raises "query has no destination for result data" when a business slug
-- exists. Keep the documented public contract limited to enabled provider and
-- display label; never return client secrets or IdP configuration.
CREATE OR REPLACE FUNCTION public.get_enabled_sso_providers(p_business_slug text)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_business_id uuid;
  v_providers jsonb;
BEGIN
  IF p_business_slug IS NULL OR length(btrim(p_business_slug)) = 0 THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT b.id
    INTO v_business_id
  FROM public.businesses AS b
  WHERE b.slug = btrim(p_business_slug)
  LIMIT 1;

  IF v_business_id IS NULL THEN
    RETURN '[]'::jsonb;
  END IF;

  SELECT COALESCE(
    jsonb_agg(
      jsonb_build_object(
        'provider', sp.provider,
        'label', COALESCE(NULLIF(sp.label, ''), sp.provider)
      )
      ORDER BY sp.provider
    ),
    '[]'::jsonb
  )
    INTO v_providers
  FROM public.sso_providers AS sp
  WHERE sp.business_id = v_business_id
    AND sp.enabled = TRUE;

  RETURN v_providers;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_enabled_sso_providers(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_enabled_sso_providers(text) TO anon, authenticated, service_role;
