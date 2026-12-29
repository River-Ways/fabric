-- Final payment entitlement and RPC privilege closure.
--
-- This 52-character z-prefix sorts after the current 51-character longest
-- migration prefix, so both repairs run after all legacy schema/grant
-- reconciliation migrations.
--
-- The canonical entitlement projection stores one aggregate plan row per
-- business (business_id is unique). feature is an optional per-feature
-- override; NULL denotes the aggregate plan row written by
-- sync_entitlement_from_subscription().
DO $$
DECLARE
  v_signature constant text := 'public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb)';
  v_oid oid;
BEGIN
  IF to_regclass('public.business_entitlements') IS NULL THEN
    RAISE EXCEPTION 'business_entitlements table is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'business_entitlements'
      AND column_name = 'feature'
  ) THEN
    RAISE EXCEPTION 'business_entitlements.feature column is missing';
  END IF;

  ALTER TABLE public.business_entitlements
    ALTER COLUMN feature DROP NOT NULL;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'business_entitlements'
      AND indexdef ILIKE '%UNIQUE% (business_id)%'
  ) THEN
    RAISE EXCEPTION 'business_entitlements requires a unique business_id arbiter for subscription entitlement projection';
  END IF;

  COMMENT ON COLUMN public.business_entitlements.feature IS
    'Optional feature-level override. NULL denotes the canonical per-business plan entitlement row.';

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
