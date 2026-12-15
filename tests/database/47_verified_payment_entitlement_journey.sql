-- Regression: the complete verified-payment journey must reach entitlement.
--
-- WHY THIS EXISTS
-- Three separate defects each broke a different stage of this one journey, and
-- each was invisible until the stage ran:
--
--   1. settle_verified_paystack_payment inserted public.payments.idempotency_key,
--      which no migration created        -> 42703, settlement aborted.
--   2. reconcile_invoice_payment called public.record_financial_audit, which no
--      migration created                 -> 42883, reconciliation aborted.
--   3. business_entitlements.feature was NOT NULL with no default (998's shadow
--      definition)                      -> 23502, the activation trigger aborted.
--
-- Individually each looks like a missing column. Together they mean a customer
-- could be charged by Paystack and receive nothing: no ledger row, no
-- entitlement, no access. That is the revenue-affecting outcome this asserts.
--
-- The test drives the real service-role path (settlement -> sync trigger ->
-- entitlement) rather than calling the pieces separately, because the defects
-- lived in the seams between them.
--
-- Re-runnable: creates its own org/business and removes them at the end.

\set ON_ERROR_STOP on

DO $test$
DECLARE
  v_org uuid := gen_random_uuid();
  v_biz uuid := gen_random_uuid();
  v_ref text := 'money-chain-' || gen_random_uuid()::text;
  v_first jsonb;
  v_replay jsonb;
  v_plan text;
  v_features jsonb;
  v_payments int;
  v_tx_status text;
BEGIN
  INSERT INTO public.organizations(id, name) VALUES (v_org, 'money-chain-regression');
  INSERT INTO public.businesses(id, name, organization_id)
  VALUES (v_biz, 'money-chain-regression', v_org);

  -- Stage 1: the pending ledger row the checkout edge function writes.
  INSERT INTO public.payment_transactions(
    business_id, provider, provider_reference, kind, amount_cents, currency,
    status, plan_code, billing_cycle, created_at
  ) VALUES (
    v_biz, 'paystack', v_ref, 'subscription', 1500000, 'NGN',
    'pending', 'starter', 'monthly', now()
  );

  -- Stage 2: settle. This is the step that wrote payments.idempotency_key.
  v_first := public.settle_verified_paystack_payment(
    v_ref, 1500000, 1500000, 'NGN', now(), '{}'::jsonb);

  IF (v_first->>'status') IS DISTINCT FROM 'settled' THEN
    RAISE EXCEPTION 'FAIL: first settlement returned status=%', v_first->>'status';
  END IF;

  -- Stage 3: the ledger row must exist exactly once.
  SELECT count(*) INTO v_payments FROM public.payments WHERE business_id = v_biz;
  IF v_payments <> 1 THEN
    RAISE EXCEPTION 'FAIL: expected exactly 1 payments row after settlement, found %', v_payments;
  END IF;

  -- Stage 4: the sync trigger must have activated the entitlement. This is the
  -- step that aborted on feature NOT NULL.
  SELECT plan, features INTO v_plan, v_features
    FROM public.business_entitlements WHERE business_id = v_biz;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'FAIL: settlement did not activate an entitlement (the customer paid and received nothing)';
  END IF;

  IF v_plan IS DISTINCT FROM 'starter' THEN
    RAISE EXCEPTION 'FAIL: entitlement plan=% (expected starter)', v_plan;
  END IF;

  IF v_features IS NULL THEN
    RAISE EXCEPTION 'FAIL: entitlement features were not populated from the plan';
  END IF;

  -- Stage 5: the transaction is recorded as settled, not left pending.
  SELECT status INTO v_tx_status
    FROM public.payment_transactions
   WHERE business_id = v_biz AND provider_reference = v_ref;

  IF v_tx_status IS DISTINCT FROM 'success' THEN
    RAISE EXCEPTION 'FAIL: ledger transaction status=% (expected success)', v_tx_status;
  END IF;

  -- Stage 6: a replayed provider callback must not double-record or double-grant.
  v_replay := public.settle_verified_paystack_payment(
    v_ref, 1500000, 1500000, 'NGN', now(), '{}'::jsonb);

  IF (v_replay->>'status') IS DISTINCT FROM 'already_settled' THEN
    RAISE EXCEPTION
      'FAIL: replayed settlement returned status=% (expected already_settled)',
      v_replay->>'status';
  END IF;

  SELECT count(*) INTO v_payments FROM public.payments WHERE business_id = v_biz;
  IF v_payments <> 1 THEN
    RAISE EXCEPTION
      'FAIL: replay produced % payments rows (idempotency broken - a customer could be charged twice)',
      v_payments;
  END IF;

  DELETE FROM public.payments WHERE business_id = v_biz;
  DELETE FROM public.payment_transactions WHERE business_id = v_biz;
  DELETE FROM public.business_entitlements WHERE business_id = v_biz;
  DELETE FROM public.business_subscriptions WHERE business_id = v_biz;
  DELETE FROM public.businesses WHERE id = v_biz;
  DELETE FROM public.organizations WHERE id = v_org;

  RAISE NOTICE 'PASS: verified payment settles, activates entitlement, and replays idempotently';
END $test$;
