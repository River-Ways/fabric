-- Forward repair for public RPC contracts missing or stale in a clean install.
-- Source evidence:
--   20260915234628 / 20260916000400_public_regional_pricing_contract
--   20260913015842 / harden_public_bearer_token_boundaries
-- This is a new forward migration generated with the Supabase CLI.
-- Historical .sql.txt archives remain immutable evidence and are not replayed.

CREATE OR REPLACE FUNCTION public.get_public_regional_pricing(
  p_country_code text DEFAULT 'NG'::text,
  p_billing_cycle text DEFAULT 'yearly'::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
DECLARE
  v_country text := upper(nullif(trim(p_country_code), ''));
  v_cycle text := lower(coalesce(p_billing_cycle, 'yearly'));
  v_currency text;
  v_pricing_region text;
  v_plans jsonb;
BEGIN
  IF v_cycle NOT IN ('monthly', 'yearly') THEN
    RAISE EXCEPTION 'Invalid billing cycle';
  END IF;

  IF v_country IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.avenize_country_localizations
    WHERE country_code = v_country
      AND is_active = true
  ) THEN
    v_country := 'NG';
  END IF;

  SELECT
    coalesce(max(currency_code), 'USD'),
    coalesce(max(pricing_region), 'INTL')
  INTO v_currency, v_pricing_region
  FROM public.platform_country_pricing p
  LEFT JOIN public.avenize_country_localizations c
    ON c.country_code = p.country_code
  WHERE p.country_code = v_country
    AND p.billing_cycle = v_cycle
    AND p.active = true;

  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'plan_code', plan_code,
        'currency_code', currency_code,
        'amount_minor', amount_minor,
        'tax_inclusive', tax_inclusive
      )
      ORDER BY plan_code
    ),
    '[]'::jsonb
  )
  INTO v_plans
  FROM public.platform_country_pricing
  WHERE country_code = v_country
    AND billing_cycle = v_cycle
    AND active = true;

  RETURN jsonb_build_object(
    'country_code', v_country,
    'pricing_region', v_pricing_region,
    'currency_code', v_currency,
    'billing_cycle', v_cycle,
    'plans', v_plans
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_public_regional_pricing(text, text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_regional_pricing(text, text)
  TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_public_country_options()
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path TO 'public', 'extensions', 'pg_temp'
AS $function$
  SELECT coalesce(
    jsonb_agg(
      jsonb_build_object(
        'country_code', country_code,
        'country_name', country_name,
        'currency_code', currency_code
      )
      ORDER BY country_name
    ),
    '[]'::jsonb
  )
  FROM public.avenize_country_localizations
  WHERE is_active = true;
$function$;

REVOKE ALL ON FUNCTION public.get_public_country_options()
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_public_country_options()
  TO anon, authenticated;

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

REVOKE ALL ON FUNCTION public.verify_portal_session(text)
  FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.verify_portal_session(text)
  TO anon, authenticated, service_role;

COMMENT ON FUNCTION public.get_public_country_options()
  IS 'Returns active country display options for public pricing and onboarding.';
COMMENT ON FUNCTION public.get_public_regional_pricing(text, text)
  IS 'Returns the public regional price book for a country and billing cycle.';
COMMENT ON FUNCTION public.verify_portal_session(text)
  IS 'Validates a portal session token and refreshes activity only for accepted, unexpired sessions.';
