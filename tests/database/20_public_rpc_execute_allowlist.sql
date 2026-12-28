-- Only reviewed, deliberately public RPCs may be executed by anon.
\set ON_ERROR_STOP on

DO $$
DECLARE
  v_unexpected text[];
  v_missing text[];
  v_expected text[] := ARRAY[
    'accept_portal_invitation',
    'convert_currency',
    'decline_signature',
    'get_enabled_sso_providers',
    'get_exchange_rate',
    'get_pricing_tiers',
    'get_public_country_options',
    'get_public_regional_pricing',
    'get_quote_by_token',
    'get_signature_request_by_token',
    'mark_signature_viewed',
    'record_signature',
    'respond_to_quote',
    'verify_portal_session',
    'get_public_booking_page',
    'get_public_booking_availability',
    'book_appointment_by_slug'
  ];
BEGIN
  SELECT array_agg(DISTINCT p.proname ORDER BY p.proname)
    INTO v_unexpected
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND has_function_privilege('anon', p.oid, 'EXECUTE')
    AND NOT (p.proname::text = ANY(v_expected));

  IF COALESCE(cardinality(v_unexpected), 0) > 0 THEN
    RAISE EXCEPTION 'unapproved anonymous RPC execution remains: %', array_to_string(v_unexpected, ', ');
  END IF;

  SELECT array_agg(expected_name ORDER BY expected_name)
    INTO v_missing
  FROM unnest(v_expected) AS expected_name
  WHERE NOT EXISTS (
    SELECT 1
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = expected_name
      AND has_function_privilege('anon', p.oid, 'EXECUTE')
  );

  IF COALESCE(cardinality(v_missing), 0) > 0 THEN
    RAISE EXCEPTION 'reviewed public RPCs lost anonymous execution: %', array_to_string(v_missing, ', ');
  END IF;
END;
$$;

SELECT 'anonymous RPC allowlist assertions passed' AS result;
