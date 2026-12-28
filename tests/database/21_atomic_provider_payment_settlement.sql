-- Atomic provider settlement contract: schema/privilege assertions only.
-- No customer/payment fixtures are created and no external provider is called.
DO $$
DECLARE
  v_oid oid := to_regprocedure('public.settle_provider_payment(text,text,text,timestamp with time zone,integer,integer,text,jsonb)');
  v_def text;
  v_secure boolean;
  v_config text[];
  v_provider_check text;
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'settle_provider_payment RPC is missing';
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
  FOREACH v_def IN ARRAY ARRAY['FOR UPDATE','payment_transactions','business_subscriptions','subscription_payments','public.payments','public.invoices','payment_webhook_events','Provider settlement is below the expected ledger amount','Invoice payment is missing its invoice identifier','provider_expected_amount_cents','provider_settled_amount_cents','income','receive','online'] LOOP
    IF position(upper(v_def) in upper(pg_get_functiondef(v_oid))) = 0 THEN
      RAISE EXCEPTION 'Atomic settlement contract missing required operation: %', v_def;
    END IF;
  END LOOP;
  IF has_function_privilege('anon', v_oid, 'EXECUTE')
     OR has_function_privilege('authenticated', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'Untrusted roles must not execute provider settlement';
  END IF;
  IF NOT has_function_privilege('service_role', v_oid, 'EXECUTE') THEN
    RAISE EXCEPTION 'service_role must execute provider settlement';
  END IF;

  SELECT pg_get_constraintdef(oid) INTO v_provider_check
  FROM pg_constraint
  WHERE conrelid = 'public.business_subscriptions'::regclass
    AND conname = 'business_subscriptions_provider_check';
  IF v_provider_check IS NULL OR position('paddle' in lower(v_provider_check)) = 0 THEN
    RAISE EXCEPTION 'business_subscriptions provider constraint must include Paddle';
  END IF;
END $$;

SELECT 'PASS: atomic provider settlement contract and service-role boundary' AS result;
