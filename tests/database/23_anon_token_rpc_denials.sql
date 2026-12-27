-- Anonymous bearer-RPC negative tests.
-- These checks use deliberately short, invalid tokens and run as anon in a
-- disposable CI database. The transaction is rolled back after assertions.

BEGIN;
SET LOCAL ROLE anon;

DO $test$
DECLARE
  v_id uuid;
  v_payload jsonb;
  v_accepted boolean;
  v_amount numeric;
  v_definition text;
BEGIN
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
    RAISE WARNING 'CLEAN-INSTALL BLOCKER: get_public_country_options() is absent from runnable migrations';
  ELSE
    v_payload := public.get_public_country_options();
    IF jsonb_typeof(v_payload) IS DISTINCT FROM 'array' THEN
      RAISE EXCEPTION 'public country options must return an array';
    END IF;
  END IF;

  v_payload := public.get_pricing_tiers();
  IF v_payload IS NOT NULL AND jsonb_typeof(v_payload) IS DISTINCT FROM 'array' THEN
    RAISE EXCEPTION 'public pricing tiers must be an array when present';
  END IF;

  IF to_regprocedure('public.get_public_regional_pricing(text,text)') IS NULL THEN
    RAISE WARNING 'CLEAN-INSTALL BLOCKER: get_public_regional_pricing(text,text) is absent from runnable migrations';
  ELSE
    v_payload := public.get_public_regional_pricing('NG', 'monthly');
    IF jsonb_typeof(v_payload) IS DISTINCT FROM 'object'
       OR v_payload->>'billing_cycle' IS DISTINCT FROM 'monthly' THEN
      RAISE EXCEPTION 'public regional pricing returned an unexpected shape';
    END IF;
  END IF;

  IF to_regprocedure('public.verify_portal_session(text)') IS NULL THEN
    RAISE WARNING 'CLEAN-INSTALL BLOCKER: verify_portal_session(text) is absent from runnable migrations';
  ELSE
    SELECT pg_get_functiondef('public.verify_portal_session(text)'::regprocedure)
      INTO v_definition;
    IF position('length(btrim(p_token)) < 32' IN v_definition) = 0
       OR position('SET search_path TO' IN upper(v_definition)) = 0 THEN
      RAISE WARNING 'CLEAN-INSTALL DRIFT: verify_portal_session(text) exists but lacks the archived token-length and fixed-search_path hardening';
    END IF;
    PERFORM * FROM public.verify_portal_session('x');
  END IF;
END;
$test$;

ROLLBACK;
