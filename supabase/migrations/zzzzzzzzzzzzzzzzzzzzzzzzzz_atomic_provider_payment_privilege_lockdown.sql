-- Final privilege closure for the atomic provider settlement RPC.
--
-- 998_create_all_missing_tables.sql grants EXECUTE on all public functions to
-- authenticated. The existing z-prefixed reconciliation migration predates
-- this RPC, so this later forward-only migration restores its service-role-only
-- boundary after the full migration chain has completed.
DO $$
DECLARE
  v_signature constant text := 'public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb)';
  v_oid oid;
BEGIN
  v_oid := to_regprocedure(v_signature);
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Atomic provider settlement RPC is missing at final privilege closure';
  END IF;

  EXECUTE format('REVOKE ALL ON FUNCTION %s FROM PUBLIC, anon, authenticated', v_signature);
  EXECUTE format('GRANT EXECUTE ON FUNCTION %s TO service_role', v_signature);

  IF has_function_privilege('anon', v_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Final privilege closure failed: anon/authenticated can execute provider settlement';
  END IF;
  IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Final privilege closure failed: service_role cannot execute provider settlement';
  END IF;
END $$;
