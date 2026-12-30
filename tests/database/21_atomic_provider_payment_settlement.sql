-- Atomic provider settlement contract: schema/privilege assertions only.
-- No customer/payment fixtures are created and no external provider is called.
DO $$
DECLARE
  v_oid oid;
  v_signature text;
  v_count integer;
  v_def text;
  v_secure boolean;
  v_config text[];
  v_provider_check text;
  v_payments_provider_check text;
  v_payment_status_check text;
  v_acl aclitem[];
  v_anon_execute boolean;
  v_authenticated_execute boolean;
  v_service_execute boolean;
BEGIN
  SELECT count(*) INTO v_count
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'settle_provider_payment' AND p.pronargs = 8;
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one eight-argument settle_provider_payment RPC; found %', v_count;
  END IF;

  SELECT p.oid INTO v_oid
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public' AND p.proname = 'settle_provider_payment' AND p.pronargs = 8
  LIMIT 1;
  v_signature := pg_get_function_identity_arguments(v_oid);
  IF position('p_expected_amount_cents integer' IN v_signature) = 0
     OR position('p_provider_metadata jsonb' IN v_signature) = 0 THEN
    RAISE EXCEPTION 'Unexpected settle_provider_payment signature: %', v_signature;
  END IF;

  SELECT pg_get_functiondef(v_oid), p.prosecdef, p.proconfig
    INTO v_def, v_secure, v_config
  FROM pg_proc p WHERE p.oid = v_oid;

  IF NOT v_secure THEN
    RAISE EXCEPTION 'settle_provider_payment must be SECURITY DEFINER';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM unnest(coalesce(v_config, ARRAY[]::text[])) c WHERE c LIKE 'search_path=pg_catalog, public%') THEN
    RAISE EXCEPTION 'settle_provider_payment must pin its search_path';
  END IF;
  FOREACH v_def IN ARRAY ARRAY['FOR UPDATE','payment_transactions','business_subscriptions','provider_subscription_id','subscription_payments','public.payments','public.invoices','payment_webhook_events','Provider settlement is below the expected ledger amount','Invoice payment is missing its invoice identifier','provider_expected_amount_cents','provider_settled_amount_cents','income','receive','online'] LOOP
    IF position(upper(v_def) in upper(pg_get_functiondef(v_oid))) = 0 THEN
      RAISE EXCEPTION 'Atomic settlement contract missing required operation: %', v_def;
    END IF;
  END LOOP;
  SELECT p.proacl INTO v_acl FROM pg_proc p WHERE p.oid = v_oid;
  v_anon_execute := has_function_privilege('anon', v_oid, 'EXECUTE');
  v_authenticated_execute := has_function_privilege('authenticated', v_oid, 'EXECUTE');
  v_service_execute := has_function_privilege('service_role', v_oid, 'EXECUTE');
  RAISE NOTICE 'settle_provider_payment ACL=%, anon_execute=%, authenticated_execute=%, service_role_execute=%, anon_member_service_role=%, authenticated_member_service_role=%',
    v_acl, v_anon_execute, v_authenticated_execute, v_service_execute,
    pg_has_role('anon', 'service_role', 'MEMBER'),
    pg_has_role('authenticated', 'service_role', 'MEMBER');
  IF v_anon_execute OR v_authenticated_execute THEN
    RAISE EXCEPTION 'Untrusted roles must not execute provider settlement';
  END IF;
  IF NOT v_service_execute THEN
    RAISE EXCEPTION 'service_role must execute provider settlement';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_provider_check
  FROM pg_constraint
  WHERE conrelid = 'public.business_subscriptions'::regclass
    AND conname = 'business_subscriptions_provider_check';
  IF v_provider_check IS NULL OR position('paddle' in lower(v_provider_check)) = 0 THEN
    RAISE EXCEPTION 'business_subscriptions provider constraint must include Paddle';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_payments_provider_check
  FROM pg_constraint
  WHERE conrelid = 'public.payments'::regclass
    AND conname = 'payments_provider_check';
  IF v_payments_provider_check IS NULL OR position('paddle' in lower(v_payments_provider_check)) = 0 THEN
    RAISE EXCEPTION 'payments provider constraint must include Paddle';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_payment_status_check
  FROM pg_constraint
  WHERE conrelid = 'public.payments'::regclass
    AND contype = 'c'
    AND pg_get_constraintdef(oid) ILIKE '%status%';
  IF v_payment_status_check IS NULL OR position('successful' in lower(v_payment_status_check)) = 0 THEN
    RAISE EXCEPTION 'payments status constraint must admit successful';
  END IF;

  IF position('paddle_transaction_id' in lower(pg_get_functiondef(v_oid))) = 0
     OR position('paddle_subscription_id' in lower(pg_get_functiondef(v_oid))) = 0
     OR position('provider_customer_code' in lower(pg_get_functiondef(v_oid))) = 0 THEN
    RAISE EXCEPTION 'Paddle settlement must require exact transaction, subscription and customer identities';
  END IF;
  IF position('p_provider IS NULL' in pg_get_functiondef(v_oid)) = 0
     OR position('p_provider_metadata IS NULL' in pg_get_functiondef(v_oid)) = 0
     OR strpos(pg_get_functiondef(v_oid), $needle$jsonb_typeof(p_provider_metadata) IS DISTINCT FROM 'object'$needle$) = 0 THEN
    RAISE EXCEPTION 'Provider settlement must reject NULL provider and missing/non-object metadata';
  END IF;

  IF position('Provider metadata business does not match payment ledger' in pg_get_functiondef(v_oid)) = 0 THEN
    RAISE EXCEPTION 'Provider settlement must bind metadata to the ledger business';
  END IF;

  IF position('p_expected_amount_cents::numeric / 100' in lower(pg_get_functiondef(v_oid))) = 0
     OR position('p_expected_amount_cents, v_tx.currency' in lower(pg_get_functiondef(v_oid))) = 0 THEN
    RAISE EXCEPTION 'Accounting, invoice and receipt amounts must use the canonical expected ledger amount';
  END IF;
  IF position('completed' in lower(pg_get_functiondef(v_oid))) > 0 THEN
    RAISE EXCEPTION 'Provider settlement must not write unsupported payments.status=completed';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public' AND tablename = 'business_entitlements'
      AND indexdef ILIKE '%UNIQUE% (business_id)%'
  ) THEN
    RAISE EXCEPTION 'business_entitlements requires a unique business_id arbiter for subscription entitlement projection';
  END IF;
END $$;

SELECT 'PASS: atomic provider settlement contract and service-role boundary' AS result;
