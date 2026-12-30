-- Harden the deliberately public token/pricing RPC surface against search_path shadowing.
-- These functions remain callable by anon/authenticated by design; this migration
-- changes name resolution only and preserves their existing execute privileges.
ALTER FUNCTION public.accept_portal_invitation(text) SET search_path = '';
ALTER FUNCTION public.convert_currency(numeric, text, text) SET search_path = '';
ALTER FUNCTION public.decline_signature(text) SET search_path = '';
ALTER FUNCTION public.get_enabled_sso_providers(text) SET search_path = '';
ALTER FUNCTION public.get_exchange_rate(text, text) SET search_path = '';
ALTER FUNCTION public.get_pricing_tiers() SET search_path = '';
ALTER FUNCTION public.get_public_country_options() SET search_path = '';
ALTER FUNCTION public.get_public_regional_pricing(text, text) SET search_path = '';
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
  p_user_id uuid DEFAULT auth.uid()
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
