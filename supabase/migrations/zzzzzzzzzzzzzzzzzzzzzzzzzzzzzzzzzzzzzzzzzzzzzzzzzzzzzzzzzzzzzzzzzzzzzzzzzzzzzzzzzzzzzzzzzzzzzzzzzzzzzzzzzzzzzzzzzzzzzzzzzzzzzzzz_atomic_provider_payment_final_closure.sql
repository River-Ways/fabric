-- Final payment entitlement, provider-constraint and RPC privilege closure.
--
-- This migration uses a 128-character z-prefix to sort after the current
-- integration branch's existing z-prefixed migrations. Re-check ordering if a
-- longer prefix is added.

DO $$
DECLARE
  v_signature constant text := 'public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb)';
  v_oid oid;
  v_prosecdef boolean;
  v_proconfig text[];
  v_constraint text;
BEGIN
  IF to_regclass('public.business_entitlements') IS NULL THEN
    RAISE EXCEPTION 'business_entitlements table is missing';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public'
      AND tablename = 'business_entitlements'
      AND indexdef ILIKE '%UNIQUE% (business_id)%'
  ) THEN
    RAISE EXCEPTION 'business_entitlements requires a unique business_id arbiter for subscription entitlement projection';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.business_subscriptions'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%provider%';
  IF v_constraint IS NULL OR v_constraint NOT ILIKE '%paddle%' THEN
    RAISE EXCEPTION 'business_subscriptions provider constraint does not admit Paddle';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.payments'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%provider%';
  IF v_constraint IS NULL OR v_constraint NOT ILIKE '%paddle%' THEN
    RAISE EXCEPTION 'payments provider constraint does not admit Paddle';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_constraint
  FROM pg_constraint
  WHERE conrelid = 'public.payments'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%status%';
  IF v_constraint IS NULL OR v_constraint NOT ILIKE '%successful%' THEN
    RAISE EXCEPTION 'payments status constraint does not admit the canonical successful status';
  END IF;

  v_oid := to_regprocedure(v_signature);
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'Atomic provider settlement RPC is missing at final privilege closure';
  END IF;

  SELECT prosecdef, proconfig INTO v_prosecdef, v_proconfig
  FROM pg_proc WHERE oid = v_oid;
  IF NOT coalesce(v_prosecdef, false) THEN
    RAISE EXCEPTION 'Provider settlement RPC must remain SECURITY DEFINER';
  END IF;
  IF NOT (coalesce(v_proconfig, ARRAY[]::text[]) @> ARRAY['search_path=pg_catalog, public']) THEN
    RAISE EXCEPTION 'Provider settlement RPC search_path is not pinned to pg_catalog, public';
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

COMMENT ON FUNCTION public.settle_provider_payment(text,text,text,timestamptz,integer,integer,text,jsonb) IS
  'Atomic, idempotent provider settlement. Provider gross/fees remain auditable in ledger metadata; invoice, subscription and business accounting use the canonical expected amount. Service-role only.';
