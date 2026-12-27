-- Anonymous bearer-RPC negative tests.
-- These checks use deliberately short, invalid tokens and run as anon in a
-- disposable CI database. The transaction is rolled back after assertions.

BEGIN;

-- Deterministic, transaction-scoped bearer fixtures. The test rolls back all
-- fixture rows; no production data or persistent CI state is changed.
INSERT INTO public.organizations (id, name)
VALUES ('00000000-0000-4000-8000-000000000001', 'CI portal security fixture');
INSERT INTO public.businesses (id, name, organization_id)
VALUES (
  '00000000-0000-4000-8000-000000000002',
  'CI portal security fixture',
  '00000000-0000-4000-8000-000000000001'
);
INSERT INTO public.portal_invitations (
  id, business_id, email, token, status, can_view_invoices, can_view_quotes,
  can_view_projects, can_submit_tickets, expires_at
) VALUES
  ('00000000-0000-4000-8000-000000000003',
   '00000000-0000-4000-8000-000000000002',
   'portal-valid@example.invalid',
   'ci-portal-invite-valid-token-000000000000000000000000000000',
   'accepted', true, false, true, false, now() + interval '1 day'),
  ('00000000-0000-4000-8000-000000000004',
   '00000000-0000-4000-8000-000000000002',
   'portal-pending@example.invalid',
   'ci-portal-invite-pending-token-0000000000000000000000000000',
   'pending', true, true, false, true, now() + interval '1 day');
INSERT INTO public.portal_sessions (invitation_id, token, expires_at)
VALUES
  ('00000000-0000-4000-8000-000000000003',
   'ci-portal-session-valid-token-000000000000000000000000000000',
   now() + interval '1 day'),
  ('00000000-0000-4000-8000-000000000003',
   'ci-portal-session-expired-token-0000000000000000000000000000',
   now() - interval '1 day'),
  ('00000000-0000-4000-8000-000000000004',
   'ci-portal-session-pending-token-0000000000000000000000000000',
   now() + interval '1 day');

SET LOCAL ROLE anon;

DO $test$
DECLARE
  v_id uuid;
  v_payload jsonb;
  v_accepted boolean;
  v_amount numeric;
  v_definition text;
  v_portal record;
BEGIN
  SELECT * INTO v_portal
  FROM public.verify_portal_session('ci-portal-session-valid-token-000000000000000000000000000000');
  IF NOT FOUND
     OR v_portal.invitation_id IS DISTINCT FROM '00000000-0000-4000-8000-000000000003'::uuid
     OR v_portal.business_id IS DISTINCT FROM '00000000-0000-4000-8000-000000000002'::uuid
     OR v_portal.can_view_invoices IS DISTINCT FROM true
     OR v_portal.can_view_quotes IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'valid portal session did not return its bounded invitation scope';
  END IF;

  SELECT * INTO v_portal
  FROM public.verify_portal_session('ci-portal-session-expired-token-0000000000000000000000000000');
  IF FOUND THEN
    RAISE EXCEPTION 'expired portal session unexpectedly authenticated';
  END IF;

  SELECT * INTO v_portal
  FROM public.verify_portal_session('ci-portal-session-pending-token-0000000000000000000000000000');
  IF FOUND THEN
    RAISE EXCEPTION 'pending invitation unexpectedly authenticated as a portal session';
  END IF;
  v_id := public.accept_portal_invitation('x');
  IF v_id IS NOT NULL THEN
    RAISE EXCEPTION 'invalid portal invitation token unexpectedly accepted';
  END IF;

  PERFORM public.decline_signature('x');
  PERFORM public.mark_signature_viewed('x');

  v_payload := public.get_quote_by_token('x');
  IF v_payload IS NOT NULL THEN
    RAISE EXCEPTION 'invalid quote token unexpectedly returned data';
  END IF;

  v_payload := public.get_signature_request_by_token('x');
  IF v_payload->>'error' IS DISTINCT FROM 'not_found' THEN
    RAISE EXCEPTION 'invalid signature token did not return not_found';
  END IF;

  v_payload := public.record_signature(
    'x',
    'https://example.invalid/signature.png',
    NULL,
    NULL
  );
  IF v_payload->>'error' IS DISTINCT FROM 'invalid_or_already_signed' THEN
    RAISE EXCEPTION 'invalid signature token did not fail closed';
  END IF;

  v_accepted := public.respond_to_quote('x', true);
  IF v_accepted IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'invalid quote response token unexpectedly accepted';
  END IF;

  -- Public-by-design lookup and pricing RPCs must return bounded public shapes.
  v_payload := public.get_enabled_sso_providers('avenize-audit-nonexistent-business');
  IF v_payload IS DISTINCT FROM '[]'::jsonb THEN
    RAISE EXCEPTION 'unknown business slug returned SSO provider data';
  END IF;

  v_amount := public.get_exchange_rate('USD', 'USD');
  IF v_amount IS DISTINCT FROM 1::numeric THEN
    RAISE EXCEPTION 'same-currency exchange rate must be 1';
  END IF;

  v_amount := public.convert_currency(10, 'USD', 'USD');
  IF v_amount IS DISTINCT FROM 10::numeric THEN
    RAISE EXCEPTION 'same-currency conversion must preserve the amount';
  END IF;

  IF to_regprocedure('public.get_public_country_options()') IS NULL THEN
    RAISE EXCEPTION 'CLEAN-INSTALL BLOCKER: get_public_country_options() is absent from runnable migrations';
  ELSE
    v_payload := public.get_public_country_options();
    IF jsonb_typeof(v_payload) IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_payload) < 1
       OR NOT EXISTS (
         SELECT 1 FROM jsonb_array_elements(v_payload) country
         WHERE country->>'country_code'='NG'
       ) THEN
      RAISE EXCEPTION 'public country options must return an active Nigeria option';
    END IF;
    IF has_table_privilege('anon','public.platform_country_features','SELECT')
       OR has_table_privilege('anon','public.platform_country_policies','SELECT')
       OR has_table_privilege('anon','public.platform_country_pricing','SELECT') THEN
      RAISE EXCEPTION 'anon must not receive direct table access to regional country catalogs';
    END IF;
    IF NOT has_table_privilege('authenticated','public.platform_country_pricing','SELECT') THEN
      RAISE EXCEPTION 'authenticated users must retain read-only country pricing access';
    END IF;
  END IF;

  v_payload := public.get_pricing_tiers();
  IF v_payload IS NOT NULL AND jsonb_typeof(v_payload) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'public pricing tiers must be an array when present';
  END IF;

  IF to_regprocedure('public.get_public_regional_pricing(text,text)') IS NULL THEN
    RAISE EXCEPTION 'CLEAN-INSTALL BLOCKER: get_public_regional_pricing(text,text) is absent from runnable migrations';
  ELSE
    v_payload := public.get_public_regional_pricing('NG', 'monthly');
    IF jsonb_typeof(v_payload) IS DISTINCT FROM 'object'
       OR v_payload->>'country_code' IS DISTINCT FROM 'NG'
       OR v_payload->>'pricing_region' IS DISTINCT FROM 'NG'
       OR v_payload->>'currency_code' IS DISTINCT FROM 'NGN'
       OR v_payload->>'billing_cycle' IS DISTINCT FROM 'monthly'
       OR jsonb_typeof(v_payload->'plans') IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_payload->'plans') < 1 THEN
      RAISE EXCEPTION 'public Nigeria regional pricing returned an unexpected contract or empty plan set';
    END IF;

    v_payload := public.get_public_regional_pricing('GH', 'yearly');
    IF v_payload->>'country_code' IS DISTINCT FROM 'GH'
       OR v_payload->>'currency_code' IS DISTINCT FROM 'USD'
       OR v_payload->>'billing_cycle' IS DISTINCT FROM 'yearly'
       OR jsonb_typeof(v_payload->'plans') IS DISTINCT FROM 'array'
       OR jsonb_array_length(v_payload->'plans') < 1 THEN
      RAISE EXCEPTION 'public international regional pricing returned an unexpected contract or empty plan set';
    END IF;
  END IF;

  IF to_regprocedure('public.verify_portal_session(text)') IS NULL THEN
    RAISE EXCEPTION 'CLEAN-INSTALL BLOCKER: verify_portal_session(text) is absent from runnable migrations';
  ELSE
    SELECT pg_get_functiondef('public.verify_portal_session(text)'::regprocedure)
      INTO v_definition;
    IF position('length(btrim(p_token)) < 32' IN v_definition) = 0
       OR position('SET search_path TO' IN upper(v_definition)) = 0 THEN
      RAISE EXCEPTION 'CLEAN-INSTALL DRIFT: verify_portal_session(text) exists but lacks the archived token-length and fixed-search_path hardening';
    END IF;
    PERFORM * FROM public.verify_portal_session('x');
  END IF;
END;
$test$;

ROLLBACK;
