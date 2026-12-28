-- Public RPCs are an explicit allowlist. PostgreSQL grants EXECUTE to PUBLIC
-- by default for new functions; remove anonymous access from every currently
-- exposed helper and restore authenticated/service-role access explicitly.

DO $$
DECLARE
  v_fn record;
  v_public_allowlist text[] := ARRAY[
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
  FOR v_fn IN
    SELECT p.oid::regprocedure AS signature, p.proname,
           has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_exec,
           has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_exec
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND (
        has_function_privilege('anon', p.oid, 'EXECUTE')
        OR p.proname::text = ANY(v_public_allowlist)
      )
  LOOP
    EXECUTE format('REVOKE EXECUTE ON FUNCTION %s FROM PUBLIC, anon', v_fn.signature);
    -- Preserve only the effective grants each role had before narrowing
    -- the anonymous API surface; do not broaden service-role access.
    IF v_fn.authenticated_exec THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO authenticated', v_fn.signature);
    END IF;
    IF v_fn.service_exec THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_fn.signature);
    END IF;

    IF v_fn.proname::text = ANY(v_public_allowlist) THEN
      EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO anon', v_fn.signature);
    END IF;
  END LOOP;
END;
$$;

NOTIFY pgrst, 'reload schema';
