-- Harden the reviewed public/pre-auth RPC surface against search_path shadowing.
-- Currency conversion and exchange-rate helpers remain authenticated-only. The separate API-key verifier is restricted
-- to service_role because its only application caller is the API gateway Edge Function.
-- Regional pricing had two unqualified table references. Qualify both before
-- clearing search_path so the public pricing endpoint remains functional.
CREATE OR REPLACE FUNCTION public.get_public_regional_pricing(
  p_country_code text DEFAULT 'NG',
  p_billing_cycle text DEFAULT 'yearly'
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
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
    WHERE country_code = v_country AND is_active = true
  ) THEN
    v_country := 'NG';
  END IF;

  SELECT coalesce(max(p.currency_code), 'USD'),
         coalesce(max(c.pricing_region), 'INTL')
    INTO v_currency, v_pricing_region
  FROM public.platform_country_pricing AS p
  LEFT JOIN public.avenize_country_localizations AS c
    ON c.country_code = p.country_code
  WHERE p.country_code = v_country
    AND p.billing_cycle = v_cycle
    AND p.active = true;

  SELECT coalesce(jsonb_agg(jsonb_build_object(
    'plan_code', p.plan_code,
    'currency_code', p.currency_code,
    'amount_minor', p.amount_minor,
    'tax_inclusive', p.tax_inclusive
  ) ORDER BY p.plan_code), '[]'::jsonb)
    INTO v_plans
  FROM public.platform_country_pricing AS p
  WHERE p.country_code = v_country
    AND p.billing_cycle = v_cycle
    AND p.active = true;

  RETURN jsonb_build_object(
    'country_code', v_country,
    'pricing_region', v_pricing_region,
    'currency_code', v_currency,
    'billing_cycle', v_cycle,
    'plans', v_plans
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.get_public_regional_pricing(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_regional_pricing(text, text) TO anon, authenticated, service_role;

-- Harden the original customer-portal token entrypoints. The initial
-- migration did not reject null/short bearer tokens and accepted expired
-- invitations. Preserve the public token flow while bounding cheap invalid
-- requests and enforcing invitation expiry before acceptance.
CREATE OR REPLACE FUNCTION public.accept_portal_invitation(p_token text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  v_id uuid;
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN NULL;
  END IF;

  UPDATE public.portal_invitations
  SET status = 'accepted',
      accepted_at = now()
  WHERE token = p_token
    AND status = 'pending'
    AND expires_at > now()
  RETURNING id INTO v_id;

  RETURN v_id;
END;
$function$;

CREATE OR REPLACE FUNCTION public.verify_portal_session(p_token text)
RETURNS TABLE (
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
SET search_path = ''
AS $function$
BEGIN
  IF p_token IS NULL OR length(btrim(p_token)) < 32 THEN
    RETURN;
  END IF;

  UPDATE public.portal_sessions
  SET last_active_at = now()
  WHERE token = p_token
    AND expires_at > now();

  RETURN QUERY
  SELECT
    pi.id,
    pi.business_id,
    pi.email,
    pi.can_view_invoices,
    pi.can_view_quotes,
    pi.can_view_projects,
    pi.can_submit_tickets
  FROM public.portal_sessions AS ps
  JOIN public.portal_invitations AS pi
    ON pi.id = ps.invitation_id
  WHERE ps.token = p_token
    AND ps.expires_at > now()
    AND pi.status = 'accepted'
  LIMIT 1;
END;
$function$;

ALTER FUNCTION public.accept_portal_invitation(text) SET search_path = '';
ALTER FUNCTION public.convert_currency(numeric, text, text) SET search_path = '';
ALTER FUNCTION public.decline_signature(text) SET search_path = '';
ALTER FUNCTION public.get_enabled_sso_providers(text) SET search_path = '';
ALTER FUNCTION public.get_exchange_rate(text, text) SET search_path = '';
ALTER FUNCTION public.get_pricing_tiers() SET search_path = '';
-- This RPC exists in the live production contract but is absent from the
-- repository's clean migration baseline. Harden it when present without
-- making a clean replay depend on an out-of-band production object.
DO $optional_country_options$
BEGIN
  IF to_regprocedure('public.get_public_country_options()') IS NOT NULL THEN
    EXECUTE format(
      'ALTER FUNCTION %s SET search_path = %L',
      to_regprocedure('public.get_public_country_options()'),
      ''
    );
  END IF;
END;
$optional_country_options$;
ALTER FUNCTION public.get_quote_by_token(text) SET search_path = '';
ALTER FUNCTION public.get_signature_request_by_token(text) SET search_path = '';
ALTER FUNCTION public.mark_signature_viewed(text) SET search_path = '';
ALTER FUNCTION public.record_signature(text, text, inet, text) SET search_path = '';
ALTER FUNCTION public.respond_to_quote(text, boolean) SET search_path = '';
ALTER FUNCTION public.verify_portal_session(text) SET search_path = '';

-- This SQL function previously relied on the public schema being on search_path.
-- Qualify its only relation before enforcing an empty path.
CREATE OR REPLACE FUNCTION public.get_pricing_tiers()
RETURNS jsonb
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT jsonb_agg(jsonb_build_object(
    'plan_code', plan_code,
    'display_name', display_name,
    'tagline', tagline,
    'features', features,
    'monthly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND future_monthly_cents IS NOT NULL THEN future_monthly_cents
      ELSE founding_monthly_cents END,
    'yearly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND future_yearly_cents IS NOT NULL THEN future_yearly_cents
      ELSE founding_yearly_cents END,
    'usd_monthly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND usd_future_monthly_cents IS NOT NULL THEN usd_future_monthly_cents
      ELSE usd_founding_monthly_cents END,
    'usd_yearly_cents', CASE
      WHEN founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
        AND usd_future_yearly_cents IS NOT NULL THEN usd_future_yearly_cents
      ELSE usd_founding_yearly_cents END,
    'is_founding_price', NOT (
      founding_period_ends_at IS NOT NULL AND NOW() > founding_period_ends_at
      AND future_monthly_cents IS NOT NULL
    ),
    'founding_label', founding_label,
    'founding_period_ends_at', founding_period_ends_at,
    'seats_included', seats_included,
    'is_popular', is_popular,
    'display_order', display_order
  ) ORDER BY display_order)
  FROM public.pricing_tiers
  WHERE is_sellable = true;
$function$;

-- Keep the legacy UUID-argument overload from bypassing the AAL2 check.
-- Several platform RPCs call this overload with auth.uid(); it must delegate
-- to the zero-argument canonical authority helper and reject other subjects.
CREATE OR REPLACE FUNCTION public.is_riverways_admin(
  p_user_id uuid
)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE(
    p_user_id = auth.uid() AND public.is_riverways_admin(),
    false
  );
$function$;

REVOKE EXECUTE ON FUNCTION public.is_riverways_admin(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_riverways_admin(uuid) TO authenticated, service_role;

COMMENT ON FUNCTION public.is_riverways_admin(uuid) IS
  'Compatibility overload restricted to the current caller; delegates to the canonical protected-roster and MFA/AAL2 authority check.';



-- The only application caller is the api-gateway Edge Function, which uses
-- SUPABASE_SERVICE_ROLE_KEY. Do not expose the raw-key verifier as a client
-- RPC; give execute only to the server-side gateway role.
REVOKE ALL ON FUNCTION public.verify_api_key(text, inet)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_api_key(text, inet)
  TO service_role;


-- Remove inherited PUBLIC execution from every other SECURITY DEFINER RPC.
-- Preserve authenticated and service-role callers explicitly; only the reviewed
-- public/pre-auth allowlist below remains callable by anon.
DO $public_definer_acl$
DECLARE
  v_function record;
  v_public_allowlist text[] := ARRAY[
    'accept_portal_invitation(p_token text)',
    'book_appointment_by_slug(p_business_slug text, p_service_id uuid, p_name text, p_email text, p_start_time timestamp with time zone, p_phone text, p_notes text, p_staff_id uuid)',
    'decline_signature(p_token text)',
    'get_enabled_sso_providers(p_business_slug text)',
    'get_pricing_tiers()',
    'get_public_booking_availability(p_business_slug text, p_service_id uuid, p_day_start timestamp with time zone, p_day_end timestamp with time zone, p_staff_id uuid)',
    'get_public_booking_page(p_business_slug text)',
    'get_public_country_options()',
    'get_public_regional_pricing(p_country_code text, p_billing_cycle text)',
    'get_quote_by_token(p_token text)',
    'get_signature_request_by_token(p_token text)',
    'mark_signature_viewed(p_token text)',
    'record_signature(p_token text, p_signature_image_url text, p_ip_address inet, p_user_agent text)',
    'respond_to_quote(p_token text, p_accept boolean)',
    'verify_portal_session(p_token text)'
  ];
BEGIN
  FOR v_function IN
    SELECT p.oid,
           p.proname,
           pg_get_function_identity_arguments(p.oid) AS identity_args,
           has_function_privilege('anon', p.oid, 'EXECUTE') AS had_anon,
           has_function_privilege('authenticated', p.oid, 'EXECUTE') AS had_authenticated,
           has_function_privilege('service_role', p.oid, 'EXECUTE') AS had_service_role
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
  LOOP
    IF (v_function.proname || '(' || v_function.identity_args || ')') = ANY(v_public_allowlist) THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO anon, authenticated, service_role', v_function.oid::regprocedure);
    ELSIF v_function.oid = to_regprocedure('public.verify_api_key(text,inet)') THEN
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_function.oid::regprocedure);
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_function.oid::regprocedure);
    ELSIF v_function.had_anon THEN
      -- Preserve only the effective authenticated/service-role grants that
      -- existed before removing PUBLIC/anon. Do not broaden private RPC ACLs.
      EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon', v_function.oid::regprocedure);
      IF v_function.had_authenticated THEN
        EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', v_function.oid::regprocedure);
      END IF;
      IF v_function.had_service_role THEN
        EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_function.oid::regprocedure);
      END IF;
    END IF;
  END LOOP;
END;
$public_definer_acl$;

-- Give every remaining public SECURITY DEFINER function an explicit, fixed
-- search_path. The reviewed token/pricing RPCs above retain their stricter
-- empty path; legacy functions use only trusted schemas. Public CREATE is
-- denied to anon/authenticated, so untrusted roles cannot shadow these names.
DO $public_definer_search_path$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT p.oid::regprocedure AS signature
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef
      AND NOT EXISTS (
        SELECT 1
        FROM unnest(COALESCE(p.proconfig, ARRAY[]::text[])) AS setting
        WHERE setting LIKE 'search_path=%'
      )
    ORDER BY p.oid::regprocedure::text
  LOOP
    EXECUTE format(
      'ALTER FUNCTION %s SET search_path TO %L',
      v_function.signature,
      'public, extensions, auth, storage, pg_temp'
    );
  END LOOP;
END
$public_definer_search_path$;

